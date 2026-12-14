#if targetEnvironment(macCatalyst) || os(macOS)
import Foundation
import CryptoKit

/// A private, external PC archive may supply textures only for the exact Switch stage
/// audited against it. The launcher never exposes the selected directory as an overlay.
enum MacStageHD {
    static let preference = "macStageTexturesHD.v1"
    private static let bookmark = "macPCStageBookmark.v1"
    static let filename = "stgpv266.farc"
    static let relativePath = "rom_switch/rom/objset/" + filename
    private static let pc = (68_715_936, "818eeab2597aadd2b5e6c89e6ff35786019559f0118833176529fb389f311dae")
    private static let original = (44_492_208, "f689b22156c9a5de768995c2f20b037b22fa311a35e66a80f93598a07c2aa75b")

    struct Selection {
        let enabled: Bool
        let bookmarkData: Data?
        let adjacentFile: URL
        init(defaults: UserDefaults = .standard, bundle: URL = Bundle.main.bundleURL) {
            enabled = defaults.bool(forKey: preference)
            bookmarkData = defaults.data(forKey: bookmark)
            adjacentFile = bundle.deletingLastPathComponent().appendingPathComponent(filename)
        }
        var configured: Bool {
            bookmarkData != nil || FileManager.default.fileExists(atPath: adjacentFile.path)
        }
    }

    enum State: String {
        case disabled, active, mod, baseMismatch, unavailable
    }

    private static func check(_ url: URL, expected: (Int, String), output: FileHandle? = nil) throws {
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard values.isRegularFile == true, values.isSymbolicLink == false, values.fileSize == expected.0 else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let input = try FileHandle(forReadingFrom: url)
        defer { try? input.close() }
        var hash = SHA256()
        var remaining = expected.0
        while remaining > 0 {
            guard let block = try input.read(upToCount: min(remaining, 1 << 20)), !block.isEmpty else {
                throw CocoaError(.fileReadCorruptFile)
            }
            hash.update(data: block)
            try output?.write(contentsOf: block)
            remaining -= block.count
        }
        guard (try input.read(upToCount: 1) ?? Data()).isEmpty,
              hash.finalize().map({ String(format: "%02x", $0) }).joined() == expected.1 else {
            throw CocoaError(.fileReadCorruptFile)
        }
    }

    static func validatedBookmark(_ url: URL) throws -> Data {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        try check(url, expected: pc)
        return try url.bookmarkData(options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess],
                                    includingResourceValuesForKeys: nil, relativeTo: nil)
    }

    static func select(bookmarkData: Data?, defaults: UserDefaults = .standard) {
        defaults.set(bookmarkData, forKey: bookmark)
        defaults.set(true, forKey: preference)
    }

    /// Copy just this archive while hashing it, so the guest uses the verified bytes
    /// even if the original drive disconnects or a download overwrites its source.
    static func prepare(_ selection: Selection, rom: URL, layers: inout [String], temp: URL) -> (State, URL?) {
        guard selection.enabled else { return (.disabled, nil) }
        let fm = FileManager.default
        let parent = "rom_switch/rom/objset"
        for path in layers {
            let directory = URL(fileURLWithPath: path).appendingPathComponent(parent)
            if (try? fm.contentsOfDirectory(atPath: directory.path))?.contains(where: {
                $0.lowercased().hasPrefix("stgpv266") && $0.lowercased().hasSuffix(".farc")
            }) == true { return (.mod, nil) }
        }
        do { try check(rom.appendingPathComponent(relativePath), expected: original) }
        catch { return (.baseMismatch, nil) }
        let root = temp.appendingPathComponent("MacStageHD-" + UUID().uuidString, isDirectory: true)
        let target = root.appendingPathComponent(relativePath)
        do {
            var stale = false
            let source = try selection.bookmarkData.map {
                try URL(resolvingBookmarkData: $0, options: [.withSecurityScope, .withoutUI],
                        relativeTo: nil, bookmarkDataIsStale: &stale)
            } ?? selection.adjacentFile
            let access = source.startAccessingSecurityScopedResource()
            defer { if access { source.stopAccessingSecurityScopedResource() } }
            try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            guard fm.createFile(atPath: target.path, contents: nil) else { throw CocoaError(.fileWriteUnknown) }
            let out = try FileHandle(forWritingTo: target)
            do { try check(source, expected: pc, output: out); try out.close() }
            catch { try? out.close(); throw error }
            layers.append(root.path)
            return (.active, root)
        } catch {
            try? fm.removeItem(at: root)
            return (.unavailable, nil)
        }
    }
}
#endif
