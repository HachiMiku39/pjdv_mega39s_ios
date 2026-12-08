#!/usr/bin/env python3
"""Exercise the release AppKit bridge using isolated Mac apps and a loopback feed.

Pass --archive Sparkle-2.9.6.tar.xz (or set PJDV_SPARKLE_ARCHIVE).
Both the signed delta and the damaged-delta/full-recovery case run by default.
The test drives the fixture's own update windows in a logged-in Mac session.
"""
import argparse
import functools
import http.server
import os
from pathlib import Path
import plistlib
import subprocess
import tempfile
import threading
import time
import uuid
import xml.etree.ElementTree as ET


PROJECT = Path(__file__).resolve().parents[1]
NAMESPACE = "http://www.andymatuschak.org/xml-namespaces/sparkle"


def run(*command, **options):
    return subprocess.run(command, check=True, **options)


def make_test_key(work):
    script = work / "key.swift"
    script.write_text("""import Foundation
import CryptoKit
let key = Curve25519.Signing.PrivateKey()
try key.rawRepresentation.base64EncodedData().write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
print(key.publicKey.rawRepresentation.base64EncodedString())
""")
    seed = work / "key"
    seed.touch(mode=0o600, exist_ok=False)
    result = run("xcrun", "swift", "-module-cache-path", work / "modules", script, seed,
                 capture_output=True, text=True)
    return seed, result.stdout.strip()


def build_old(archive, work, app, port, public_key, scratch):
    contents = app / "Contents"
    (contents / "MacOS").mkdir(parents=True)
    relative = f"{app.name}/Contents"
    build_env = dict(os.environ, PJDV_SPARKLE_ARCHIVE=str(archive), SRCROOT=str(PROJECT),
                     EFFECTIVE_PLATFORM_NAME="-maccatalyst", TARGET_TEMP_DIR=str(work),
                     TARGET_BUILD_DIR=str(app.parent), PLUGINS_FOLDER_PATH=f"{relative}/PlugIns",
                     FRAMEWORKS_FOLDER_PATH=f"{relative}/Frameworks",
                     UNLOCALIZED_RESOURCES_FOLDER_PATH=f"{relative}/Resources",
                     CODE_SIGNING_ALLOWED="YES", EXPANDED_CODE_SIGN_IDENTITY="-")
    # The production build verifies the SDK archive before we use any of its tools.
    run(PROJECT / "Sources/MacLifecycle/build.sh", env=build_env)
    run("xcrun", "--sdk", "macosx", "clang", "-Werror", "-fobjc-arc", "-arch", "arm64",
        "-mmacosx-version-min=11.0", "-framework", "Foundation", "-framework", "AppKit",
        PROJECT / "Tests/ReleaseUpdates/mac-install-fixture.m", "-o", contents / "MacOS/QA")
    info = {k: v for k, v in plistlib.loads((PROJECT / "Info.plist").read_bytes()).items()
            if k.startswith("SU")}
    info.update(CFBundleIdentifier="com.local.pjdv.updateqa." + uuid.uuid4().hex,
                CFBundleVersion="100", CFBundleShortVersionString="1.0", CFBundleName="PJDV Update QA",
                CFBundleExecutable="QA", CFBundlePackageType="APPL", CFBundleDevelopmentRegion="en",
                SUFeedURL=f"http://127.0.0.1:{port}/appcast.xml", SUPublicEDKey=public_key,
                SUEnableAutomaticChecks=False, NSAppTransportSecurity={"NSAllowsLocalNetworking": True},
                FixtureRoot=str(scratch))
    (contents / "Info.plist").write_bytes(plistlib.dumps(info))
    run("codesign", "--force", "--sign", "-", app)
    return info


def make_release(archive, old, info, website, seed, work, corrupt):
    new = work / "release" / old.name
    new.parent.mkdir()
    run("ditto", old, new)
    info.update(CFBundleVersion="200", CFBundleShortVersionString="2.0")
    (new / "Contents/Info.plist").write_bytes(plistlib.dumps(info))
    run("codesign", "--force", "--sign", "-", new)
    run("tar", "-xf", archive, "-C", work, "./bin/sign_update", "./bin/BinaryDelta")
    full, patch = website / "new.zip", website / "100-200.delta"
    run("ditto", "-c", "-k", "--keepParent", new, full)
    run(work / "bin/BinaryDelta", "create", old, new, patch)
    ET.register_namespace("sparkle", NAMESPACE)
    rss = ET.Element("rss", version="2.0")
    channel = ET.SubElement(rss, "channel")
    ET.SubElement(channel, "title").text = "PJDV update integration test"
    item = ET.SubElement(channel, "item")
    def sparkle(tag):
        return f"{{{NAMESPACE}}}{tag}"
    for key, value in (("version", "200"), ("shortVersionString", "2.0"), ("minimumSystemVersion", "11.0")):
        ET.SubElement(item, sparkle(key)).text = value
    sign = work / "bin/sign_update"
    for archive_file, parent in ((full, item), (patch, ET.SubElement(item, sparkle("deltas")))):
        sig = run(sign, "--ed-key-file", seed, "-p", archive_file, capture_output=True, text=True)
        attrs = {"url": info["SUFeedURL"].replace("appcast.xml", archive_file.name),
                 "length": str(archive_file.stat().st_size), "type": "application/octet-stream",
                 sparkle("edSignature"): sig.stdout.strip()}
        if archive_file == patch:
            attrs[sparkle("deltaFrom")] = "100"
        ET.SubElement(parent, "enclosure", attrs)
    feed = website / "appcast.xml"
    ET.ElementTree(rss).write(feed, encoding="utf-8", xml_declaration=True)
    run(sign, "--ed-key-file", seed, feed)
    seed.unlink()
    if corrupt:
        damaged = bytearray(patch.read_bytes())
        damaged[-1] ^= 1
        patch.write_bytes(damaged)


class Requests(http.server.SimpleHTTPRequestHandler):
    def do_GET(self):
        self.server.request_paths.append(self.path)
        super().do_GET()


def check_case(archive, build_root, corrupt):
    # A temp installation outside protected removable volumes avoids macOS TCC
    # prompts for test data. Production data, keys and LaunchServices IDs are untouched.
    with tempfile.TemporaryDirectory(dir=build_root) as work_dir, tempfile.TemporaryDirectory() as scratch_dir:
        work, scratch = Path(work_dir), Path(scratch_dir)
        website = work / "web"
        website.mkdir()
        old = scratch / "PJDV Update QA.app"
        handler = functools.partial(Requests, directory=str(website))
        with http.server.ThreadingHTTPServer(("127.0.0.1", 0), handler) as server:
            server.request_paths = []
            seed, public_key = make_test_key(work)
            info = build_old(archive, work, old, server.server_port, public_key, scratch)
            make_release(archive, old, info, website, seed, work, corrupt)
            threading.Thread(target=server.serve_forever, daemon=True).start()
            try:
                run("open", "-n", "-g", old, "--args", "-AppleLanguages", "(en)")
                state = ""
                life = scratch / "lifecycle.txt"
                end = time.monotonic() + 85
                while time.monotonic() < end:
                    if life.exists():
                        state = life.read_text()
                        if any(event in state for event in ("data preserved", "test timeout", "bridge failed", "missing data")):
                            break
                    time.sleep(0.5)
                print(state, flush=True)
                assert plistlib.loads((old / "Contents/Info.plist").read_bytes())["CFBundleVersion"] == "200"
                run("codesign", "--verify", "--deep", "--strict", old)
                launches = [line.split() for line in state.splitlines() if line.split()[2:] == ["launch"]]
                assert [line[0] for line in launches] == ["100", "200"] and launches[0][1] != launches[1][1]
                assert "data preserved" in state
                expected = ["/appcast.xml", "/100-200.delta"] + (["/new.zip"] if corrupt else [])
                assert server.request_paths == expected, server.request_paths
                print("Signed full fallback passed" if corrupt else "Signed delta installation passed")
            finally:
                server.shutdown()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--archive", type=Path, default=os.getenv("PJDV_SPARKLE_ARCHIVE"))
    parser.add_argument("--work-dir", type=Path, default=os.getenv("PJDV_TEST_BUILD_ROOT"))
    parser.add_argument("--case", choices=("both", "delta", "fallback"), default="both")
    args = parser.parse_args()
    if not args.archive:
        parser.error("--archive or PJDV_SPARKLE_ARCHIVE is required")
    for case in (("delta", "fallback") if args.case == "both" else (args.case,)):
        check_case(args.archive.resolve(), args.work_dir, case == "fallback")
