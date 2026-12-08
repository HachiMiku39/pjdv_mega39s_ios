#!/usr/bin/env python3
"""Build complete iOS/macOS installers, a signed Sparkle feed and tested Mac deltas."""
import argparse
import base64
import hashlib
import os
import plistlib
import re
import stat
import subprocess
import sys
import tempfile
import zipfile
from contextlib import contextmanager
from datetime import datetime, timezone
from email.utils import format_datetime
from pathlib import Path
from xml.etree import ElementTree as ET

REPO = "https://github.com/HachiMiku39/pjdv_mega39s_ios"
FEED = "https://raw.githubusercontent.com/HachiMiku39/pjdv_mega39s_ios/main/Updates/appcast.xml"
SPARKLE = "http://www.andymatuschak.org/xml-namespaces/sparkle"
ACCOUNT = "pjdv-m39-release"
NAME = "PJDVM39.app"
BUNDLE_ID = "com.local.switchioslab"
PUBLIC_KEY = Path(__file__).with_name("sparkle-public-key.txt")
TRACKED_FEED = Path(__file__).resolve().parents[2] / "Updates/appcast.xml"
ET.register_namespace("sparkle", SPARKLE)
FORBIDDEN = {".git", ".ds_store", "gameresources", "importkeys", "guestsave", "prod.keys", "title.keys",
             "provisioningprofile", "mobileprovision", "savegame", ".env"}
FORBIDDEN_EXT = (".xci", ".xc0", ".xcz", ".nsp", ".nsz", ".nca", ".keys", ".p12", ".p8", ".pfx",
                 ".mobileprovision", ".provisionprofile", ".pem", ".key", ".entitlements", ".log", ".raw")


def require(condition, message):
    if not condition:
        raise ValueError(message)


def run(*args):
    return subprocess.run([str(arg) for arg in args], check=True, stdout=subprocess.PIPE,
                          text=True).stdout.strip()


def digest(stream):
    value = hashlib.sha256()
    for block in iter(lambda: stream.read(1 << 20), b""):
        value.update(block)
    return value.hexdigest()


def checksum(path):
    with path.open("rb") as stream:
        return digest(stream)


def tree(app, allow_links):
    root = app.resolve(strict=True)
    result = {}
    for path in app.rglob("*"):
        name = path.name.lower()
        require(name not in FORBIDDEN and not name.startswith("._") and not name.endswith(FORBIDDEN_EXT),
                f"Private or unexpected build content: {path}")
        rel = path.relative_to(app).as_posix()
        mode = path.lstat().st_mode
        if stat.S_ISLNK(mode):
            target = os.readlink(path)
            require(allow_links and not os.path.isabs(target) and path.resolve(strict=True).is_relative_to(root),
                    f"Unsafe link: {rel}")
            result[rel] = ("link", target)
        elif stat.S_ISDIR(mode):
            result[rel] = ("dir", stat.S_IMODE(mode))
        else:
            require(stat.S_ISREG(mode), f"Unsupported file type: {rel}")
            result[rel] = ("file", stat.S_IMODE(mode), checksum(path))
    return result


def app_info(app, mac):
    info_path = app / ("Contents/Info.plist" if mac else "Info.plist")
    info = plistlib.loads(info_path.read_bytes())
    require(info["CFBundleIdentifier"] == BUNDLE_ID, f"Wrong application: {app}")
    require(info["CFBundleSupportedPlatforms"] == (["MacOSX"] if mac else ["iPhoneOS"]), f"Wrong platform: {app}")
    require(re.fullmatch(r"[1-9][0-9]*", info["CFBundleVersion"]), f"Non-integer build: {app}")
    exe = app / ("Contents/MacOS" if mac else "") / info["CFBundleExecutable"]
    require(exe.is_file() and os.access(exe, os.X_OK), f"Missing executable: {exe}")
    return info


def signer(tools, *args):
    return run(tools / "sign_update", "--account", ACCOUNT, *args)


def sign_archive(tools, blob):
    signed = signer(tools, "-p", blob)
    require(len(base64.b64decode(signed, validate=True)) == 64, f"Invalid signature for {blob}")
    signer(tools, "--verify", blob, signed)
    return signed


def write_ipa(app, dest):
    require(not (app / "_CodeSignature").exists(), "Expected an unsigned iOS application")
    inventory = tree(app, False)
    prefix = f"Payload/{NAME}/"
    members = {prefix + rel + ("/" if item[0] == "dir" else ""): item for rel, item in inventory.items()}
    with zipfile.ZipFile(dest, "x", compression=zipfile.ZIP_DEFLATED, compresslevel=6) as archive:
        for entry in sorted(members):
            archive.write(app / entry[len(prefix):], entry)
    with zipfile.ZipFile(dest) as archive:
        require(sorted(archive.namelist()) == sorted(members), "IPA file list mismatch")
        for entry, item in members.items():
            metadata = archive.getinfo(entry)
            require(stat.S_IMODE(metadata.external_attr >> 16) == item[1], f"IPA mode mismatch: {entry}")
            if item[0] == "file":
                with archive.open(metadata) as stream:
                    require(digest(stream) == item[2], f"IPA data mismatch: {entry}")


@contextmanager
def mounted_app(dmg):
    # Disk Arbitration permits temporary mount points on the system volume.
    with tempfile.TemporaryDirectory(prefix="pjdv-update-mount-") as tmp:
        mount = Path(tmp)
        run("hdiutil", "attach", "-readonly", "-nobrowse", "-noautoopen", "-mountpoint", mount, dmg)
        try:
            apps = list(mount.glob("*.app"))
            require(len(apps) == 1 and apps[0].name == NAME and not apps[0].is_symlink(), f"Unexpected app in {dmg}")
            yield apps[0]
        finally:
            run("hdiutil", "detach", mount)


def verify_mac(app):
    run("codesign", "--verify", "--deep", "--strict", app)


def attr(name):
    return f"{{{SPARKLE}}}{name}"


def enclosure(parent, tools, blob, download, previous=None):
    properties = {"url": download + blob.name, "length": str(blob.stat().st_size),
                  "type": "application/octet-stream", attr("edSignature"): sign_archive(tools, blob)}
    if previous:
        properties[attr("deltaFrom")] = previous
    ET.SubElement(parent, "enclosure", properties)


def write_feed(tools, assets, tag, info, full, deltas):
    rss = ET.Element("rss", {"version": "2.0"})
    channel = ET.SubElement(rss, "channel")
    ET.SubElement(channel, "title").text = "PJDV M39 for macOS"
    ET.SubElement(channel, "link").text = REPO + "/releases"
    ET.SubElement(channel, "description").text = "PJDV M39 macOS updates"
    item = ET.SubElement(channel, "item")
    ET.SubElement(item, "title").text = "PJDV M39 " + tag[1:]
    ET.SubElement(item, "link").text = REPO + "/releases/tag/" + tag
    ET.SubElement(item, "pubDate").text = format_datetime(datetime.now(timezone.utc), usegmt=True)
    ET.SubElement(item, attr("version")).text = info["CFBundleVersion"]
    ET.SubElement(item, attr("shortVersionString")).text = tag[1:]
    ET.SubElement(item, attr("minimumSystemVersion")).text = info["LSMinimumSystemVersion"]
    download = REPO + "/releases/download/" + tag + "/"
    enclosure(item, tools, full, download)
    if deltas:
        collection = ET.SubElement(item, attr("deltas"))
        for build, delta in deltas:
            enclosure(collection, tools, delta, download, build)
    ET.indent(rss)
    feed = assets / "appcast.xml"
    ET.ElementTree(rss).write(feed, encoding="utf-8", xml_declaration=True)
    signer(tools, feed)
    signer(tools, "--verify", feed)


def published_build(tools):
    if not TRACKED_FEED.exists():
        return 0
    signer(tools, "--verify", TRACKED_FEED)
    versions = ET.parse(TRACKED_FEED).findall(f"./channel/item/{attr('version')}")
    require(versions and all(re.fullmatch(r"[1-9][0-9]*", v.text or "") for v in versions),
            "The existing update feed contains no valid release builds")
    return max(int(v.text) for v in versions)


def prepare(args, scratch, assets):
    tools = args.sparkle_dir.resolve() / "bin"
    mac, ios = args.mac_app.resolve(), args.ios_app.resolve()
    info, mobile = app_info(mac, True), app_info(ios, False)
    match = re.fullmatch(r"v(\d+\.\d+\.\d+)(?:b([1-9]\d*))?", args.tag)
    require(match and match.group(1) == info["CFBundleShortVersionString"], "Tag does not match the app version")
    require(not match.group(2) or match.group(2) == info["CFBundleVersion"], "Tag beta build does not match the bundle")
    for key in ("CFBundleShortVersionString", "CFBundleVersion"):
        require(info[key] == mobile[key], f"Installer mismatch: {key}")
    release_key = PUBLIC_KEY.read_text().strip()
    require(len(base64.b64decode(release_key, validate=True)) == 32 and info.get("SUPublicEDKey") == release_key,
            "Mac app does not embed the pinned release key")
    require(info.get("SUFeedURL") == FEED and info.get("SURequireSignedFeed") is True and
            info.get("SUVerifyUpdateBeforeExtraction") is True, "Unexpected Mac updater settings")
    framework = mac / "Contents/Frameworks/Sparkle.framework"
    require((framework / "Sparkle").is_file(), "Mac updater framework missing")
    local_key = run(tools / "generate_keys", "--account", ACCOUNT, "-p")
    require(release_key == local_key, "Signing Keychain account does not match this project")
    latest_build = published_build(tools)
    require(int(info["CFBundleVersion"]) > latest_build, "Build must increase beyond the published feed")
    verify_mac(mac)
    inventory = tree(mac, True)
    basename = "PJDVM39-" + args.tag[1:]
    ipa, dmg = assets / (basename + "-iOS-unsigned.ipa"), assets / (basename + "-macOS.dmg")
    write_ipa(ios, ipa)
    image_source = scratch / "image-root"
    image_source.mkdir()
    run("ditto", "--noextattr", "--noqtn", "--norsrc", mac, image_source / NAME)
    run("hdiutil", "create", "-fs", "APFS", "-format", "UDZO", "-volname", "PJDV M39 " + args.tag[1:],
        "-srcfolder", image_source, dmg)
    run("hdiutil", "verify", dmg)
    deltas = []
    builds = set()
    with mounted_app(dmg) as new:
        require(tree(new, True) == inventory, "Packaged DMG differs from the signed application")
        verify_mac(new)
        for old_dmg in args.previous_dmg:
            run("hdiutil", "verify", old_dmg)
            with mounted_app(old_dmg) as old:
                prior = app_info(old, True)
                build = prior["CFBundleVersion"]
                require(int(build) < int(info["CFBundleVersion"]) and build not in builds,
                        f"Previous build must be distinct and strictly older: {build}")
                require(prior.get("SUPublicEDKey") in (None, release_key), "Predecessor used a different signing key")
                verify_mac(old)
                builds.add(build)
                delta = assets / (basename + "-macOS-from-build" + build + ".delta")
                run(tools / "BinaryDelta", "create", "--version", "4", "--compression", "lzfse", old, new, delta)
                with tempfile.TemporaryDirectory(prefix="replay-", dir=scratch) as tmp:
                    replay = Path(tmp) / NAME
                    run(tools / "BinaryDelta", "apply", old, replay, delta)
                    require(tree(replay, True) == inventory, "Applied delta differs from the full installer")
                    verify_mac(replay)
                deltas.append((build, delta))
    require(not latest_build or str(latest_build) in builds, "Provide the full DMG for the last published build")
    write_feed(tools, assets, args.tag, info, dmg, deltas)
    artifacts = sorted(assets.iterdir())
    (assets / "SHA256SUMS.txt").write_text("".join(f"{checksum(f)}  {f.name}\n" for f in artifacts))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--tag", required=True)
    parser.add_argument("--mac-app", type=Path, required=True)
    parser.add_argument("--ios-app", type=Path, required=True)
    parser.add_argument("--sparkle-dir", type=Path, required=True, help="Verified Sparkle 2.9.6 distribution")
    parser.add_argument("--previous-dmg", type=Path, action="append", required=True,
                        help="A previous official full Mac installer; repeat for additional source builds")
    parser.add_argument("--output", type=Path, required=True, help="New release assets directory")
    args = parser.parse_args()
    output = args.output.absolute()
    require(not os.path.lexists(output), f"Output already exists: {output}")
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".pjdv-release-", dir=output.parent) as tmp:
        scratch = Path(tmp)
        assets = scratch / "assets"
        assets.mkdir()
        prepare(args, scratch, assets)
        assets.rename(output)
    print("Verified release files:", output)


if __name__ == "__main__":
    try:
        main()
    except (OSError, KeyError, ValueError, RuntimeError, subprocess.CalledProcessError, zipfile.BadZipFile) as error:
        sys.exit(str(error))
