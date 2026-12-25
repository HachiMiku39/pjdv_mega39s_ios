import Foundation
import CryptoKit

enum CharacterMaterialStyle: String, CaseIterable {
    case original, pc

    fileprivate static let preference = "characterMaterialStyle"
    static func selected(in defaults: UserDefaults = .standard) -> Self {
        defaults.string(forKey: preference).flatMap(Self.init(rawValue:)) ?? .original
    }
    func select(in defaults: UserDefaults = .standard) { defaults.set(rawValue, forKey: Self.preference) }

    /// Match the guest's first-file-wins ROM overlay search. Preserve every byte of
    /// an existing argument file, including its encoding, comments and line endings.
    func prepare(rom: URL, layers: inout [String], temp: URL) throws -> URL? {
        guard self == .pc else { return nil }
        let fm = FileManager.default
        let roots = layers.map { URL(fileURLWithPath: $0, isDirectory: true) } + [rom]
        let args = roots.map { $0.appendingPathComponent("args.txt") }.first { fm.fileExists(atPath: $0.path) }
        var bytes = Data()
        if let args {
            let maximum = 256 * 1024
            guard try args.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
                throw CocoaError(.fileReadCorruptFile)
            }
            let file = try FileHandle(forReadingFrom: args)
            defer { try? file.close() }
            bytes = try file.read(upToCount: maximum + 1) ?? Data()
            guard bytes.count <= maximum, !bytes.contains(0) else { throw CocoaError(.fileReadCorruptFile) }
            let token = Data("-no_npr".utf8)
            let exists = bytes.split { $0 == 10 || $0 == 13 }.contains { line in
                let trimmed = line.drop(while: { $0 == 9 || $0 == 32 })
                return trimmed.starts(with: token) && trimmed.dropFirst(token.count).allSatisfy { $0 == 9 || $0 == 32 }
            }
            if exists { return nil }
            if !bytes.isEmpty && bytes.last != 10 { bytes.append(10) }
        }
        bytes.append(contentsOf: "-no_npr\n".utf8)
        let dir = temp.appendingPathComponent("CharacterMaterial-" + UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: false)
        do { try bytes.write(to: dir.appendingPathComponent("args.txt"), options: .atomic) }
        catch { try? fm.removeItem(at: dir); throw error }
        layers.insert(dir.path, at: 0)
        return dir
    }
}

/// One user-facing choice, stored in the existing two preference keys so that
/// profiles, older installs and the lightweight preset restore the same choice.
enum GameVisualStyle: String, CaseIterable {
    case original, pc
    #if targetEnvironment(macCatalyst) || os(macOS)
    case hd
    static let stageKey = "macStageTexturesHD.v1"
    #endif

    var material: CharacterMaterialStyle { self == .original ? .original : .pc }

    static func selected(in defaults: UserDefaults = .standard) -> Self {
        guard CharacterMaterialStyle.selected(in: defaults) == .pc else { return .original }
        #if targetEnvironment(macCatalyst) || os(macOS)
        if defaults.bool(forKey: stageKey) { return .hd }
        #endif
        return .pc
    }

    func select(in defaults: UserDefaults = .standard) {
        material.select(in: defaults)
        #if targetEnvironment(macCatalyst) || os(macOS)
        defaults.set(self == .hd, forKey: Self.stageKey)
        #endif
    }
}

enum GameRenderQuality: CaseIterable {
    case automatic, standard, high

    static func selection(defaults: UserDefaults, key: String) -> Self {
        guard let value = defaults.object(forKey: key) as? Bool else { return .automatic }
        return value ? .high : .standard
    }

    func store(in defaults: UserDefaults, key: String) {
        if self == .automatic { defaults.removeObject(forKey: key) }
        else { defaults.set(self == .high, forKey: key) }
    }

    func usesHighGameProfile(initialDocked: Bool) -> Bool {
        self == .high || (self == .automatic && initialDocked)
    }

    func improvesSongRendering(family: Int) -> Bool {
        self == .high || (self == .automatic && family >= 9)
    }
}

struct InternalSceneResolution {
    enum Mode: Int, CaseIterable, Comparable {
        case original = 0, hd = 720
        #if targetEnvironment(macCatalyst) || os(macOS)
        case balanced = 900
        #endif
        case fullHD = 1080
        static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    static let environmentKey = "PJDV_INTERNAL_HEIGHT"
    fileprivate static let preferenceKey = "experimentalInternalHeight"
    private let defaults: UserDefaults
    private let hardwareMaximum: Mode
    private let defaultMode: Mode
    let testOverride: Mode?

    init(defaults: UserDefaults, mac: Bool = false, highPerformanceMac: Bool = false, gpuFamily: Int = 7,
         testEnvironment: [String: String] = [:]) {
        self.defaults = defaults
        if gpuFamily < 7 { hardwareMaximum = .original }
        else if mac { hardwareMaximum = .fullHD }
        else { hardwareMaximum = .hd }
        defaultMode = min(hardwareMaximum, highPerformanceMac ? .fullHD : .hd)
        guard testEnvironment["PJDV_APP_DATA_TEST_ROOT"]?.hasPrefix("/") == true else {
            testOverride = nil
            return
        }
        if let raw = testEnvironment[Self.environmentKey].flatMap(Int.init),
           let mode = Self.migratedMode(raw) {
            testOverride = mode
        } else {
            switch testEnvironment["PJDV_INTERNAL_1080P"] {
            case "1": testOverride = .fullHD
            case "0": testOverride = .original
            default: testOverride = nil
            }
        }
    }

    private static func migratedMode(_ height: Int) -> Mode? {
        if height == 1440 || height == 2160 { return .fullHD }
        return Mode(rawValue: height)
    }

    func effective(upTo limit: Mode) -> Mode {
        let stored = (defaults.object(forKey: Self.preferenceKey) as? NSNumber).flatMap { Self.migratedMode($0.intValue) }
        let legacy = (defaults.object(forKey: "experimentalInternal1080p") as? Bool).map {
            $0 ? Mode.fullHD : .original
        }
        return min(testOverride ?? stored ?? legacy ?? defaultMode, min(hardwareMaximum, limit))
    }

    func select(_ mode: Mode) {
        guard testOverride == nil else { return }
        defaults.set(mode.rawValue, forKey: Self.preferenceKey)
    }

    func maximum(panel: CGSize) -> Mode {
        guard panel.width >= 1280, panel.height >= 720 else { return .original }
        if panel.width >= 1920 && panel.height >= 1080 { return min(hardwareMaximum, .fullHD) }
        return min(hardwareMaximum, .hd)
    }
}

#if targetEnvironment(macCatalyst) || os(macOS)
/// Explicit Mac launcher actions only. Preserve missing keys so automatic
/// quality and older installations' output preferences survive a round trip.
struct MacLightweightGraphics {
    let defaults: UserDefaults
    let qualityKey: String
    let stageKey: String
    private var snapshotKey: String { "macLightweight.previous.v1." + qualityKey }

    private var common: [String: Any] {
        [qualityKey: false, CharacterMaterialStyle.preference: CharacterMaterialStyle.original.rawValue,
         stageKey: false, "gameSpatialUpscaling": false, "macExperimentalUHDOutput": false,
         "macSceneAlgorithm": 0, "gamePVInterpolation": 0, "gameHighRefreshChart": false,
         "gameHDREnabled": false, "rtStageShadowEnabled": false]
    }
    private var keys: [String] { Array(common.keys) + [InternalSceneResolution.preferenceKey] }
    var canRestore: Bool { defaults.dictionary(forKey: snapshotKey) != nil }

    private func values(_ keys: [String]) -> [String: Any] {
        var result: [String: Any] = [:]
        for key in keys { result[key] = defaults.object(forKey: key) }
        return result
    }

    func apply(_ mode: InternalSceneResolution.Mode, maximum: InternalSceneResolution.Mode) {
        guard (mode == .original || mode == .hd), mode <= maximum else { return }
        let current = defaults.object(forKey: InternalSceneResolution.preferenceKey) as? Int
        let switchingWithinPreset = (current == 0 || current == 720) &&
            NSDictionary(dictionary: values(Array(common.keys))).isEqual(to: common)
        if !canRestore || !switchingWithinPreset {
            defaults.set(values(keys), forKey: snapshotKey)
        }
        for (key, value) in common { defaults.set(value, forKey: key) }
        defaults.set(mode.rawValue, forKey: InternalSceneResolution.preferenceKey)
    }

    func restore() {
        guard let saved = defaults.dictionary(forKey: snapshotKey) else { return }
        for key in keys {
            if let value = saved[key] { defaults.set(value, forKey: key) }
            else { defaults.removeObject(forKey: key) }
        }
        defaults.removeObject(forKey: snapshotKey)
    }
}
#endif

enum SongRenderOverlay {
    static let weights = "rom_switch/rom/pv_weight_db.txt"
    static func adpPath(_ id: Int) -> String { "rom_switch/rom/add_param/pv_\(id).adp" }

    // Offsets identify time-zero properties in these exact ADP files: 77 is
    // handheld resolution and 75 is the handheld PV 30 FPS limit (one byte).
    private struct Song {
        let id: Int, weight: Int, size: Int, scaleOffset: Int
        let rateLimitOffset: Int?
        let digest: String
    }
    private static let songs = [
        Song(id: 269, weight: 1, size: 15_032, scaleOffset: 0x430, rateLimitOffset: nil,
             digest: "982072ca82e580d6e98975bc4a5d91c5ef6abfbe39131fea85ebed78c51d6a01"),
        Song(id: 271, weight: 3, size: 7_512, scaleOffset: 0x730, rateLimitOffset: 0x770,
             digest: "b67d29601bd1b138d899c004c370df6131bb67b343d4e35fd03f8b3785e3c522"),
        Song(id: 832, weight: 1, size: 7_864, scaleOffset: 0x6d0, rateLimitOffset: 0x710,
             digest: "2c3fd54b6f7d7200fc6d07e157b33a57d36e6bda36c43985a1d18f8fba682e00")
    ]
    private static let ghostRule = Song(id: 266, weight: 3, size: 23_896, scaleOffset: 0x5f0, rateLimitOffset: nil,
        digest: "db35714c3b4dc442f4ab86defa8c3d83aabe93dd27a43634cace4fad81cdb144")
    private static let loveIsWar = Song(id: 1, weight: -1, size: 2_296, scaleOffset: 0x4b0, rateLimitOffset: nil,
        digest: "f3144fca02c96270087ad6cab50df4b7401f1e393c6ac262dc4e0feb0eb7cb29")
    static let loveIsWarADP = "rom_switch_dlc/dlc7/rom/add_param/pv_001.adp"
    static let dlc7Weights = "rom_switch_dlc/dlc7/rom/dlc7_pv_weight_db.txt"

    private static func read(_ url: URL, limit: Int) -> Data? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              attributes[.type] as? FileAttributeType == .typeRegular,
              let size = (attributes[.size] as? NSNumber)?.intValue, (0...limit).contains(size),
              let file = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? file.close() }
        guard let bytes = try? file.read(upToCount: size + 1), bytes.count == size else { return nil }
        return bytes
    }

    private static func digest(_ bytes: Data) -> String {
        SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
    }

    // Identify the digit in each unambiguous, stock song row. An absent,
    // changed or duplicate target opts out just that song, including its ADP.
    private static func weightFields(_ data: Data, songs: [Song]) -> (otherKeys: Set<String>, offsets: [Int: Int])? {
        let groups = ["pv_weight", "module_weight", "hairstyle_weight", "threshold_weight",
                      "game_mode_weight", "customize_item_weight"]
        var otherKeys = Set<String>(), seenSongs = Set<Int>(), offsets = [Int: Int]()
        for raw in data.split(separator: 10) {
            let line = raw.last == 13 ? raw.dropLast() : raw[...]
            guard var text = String(data: line, encoding: .utf8) else { return nil }
            if line.startIndex == 0, text.first == "\u{FEFF}" { text.removeFirst() }
            if text.isEmpty || text.hasPrefix("#") { continue }
            let fields = text.split(separator: "=", omittingEmptySubsequences: false)
            guard fields.count == 2 else { return nil }
            let key = String(fields[0])
            let name = key.split(separator: ".", omittingEmptySubsequences: false)
            guard name.count == 2, groups.contains(String(name[0])) else { return nil }
            if name[0] == "pv_weight" {
                guard let id = Int(name[1]), id >= 0 else { return nil }
                if let song = songs.first(where: { $0.id == id }) {
                    let first = seenSongs.insert(id).inserted
                    if first && text == "pv_weight.\(id)=\(song.weight)" { offsets[id] = line.endIndex - 1 }
                    else { offsets.removeValue(forKey: id) }
                    continue
                }
            }
            guard Int32(fields[1]) != nil, otherKeys.insert(key).inserted else { return nil }
        }
        return (otherKeys, offsets)
    }

    private static func scaledADP(_ song: Song, file: URL, unlockPVRate: Bool) -> Data? {
        guard var adp = read(file, limit: song.size), adp.count == song.size, digest(adp) == song.digest else { return nil }
        var scale = Float(1).bitPattern.littleEndian
        withUnsafeBytes(of: &scale) { adp.replaceSubrange(song.scaleOffset..<(song.scaleOffset + $0.count), with: $0) }
        if unlockPVRate, let flag = song.rateLimitOffset { adp[flag] = 0 }
        return adp
    }

    static func prepare(enabled: Bool, unlockPVRate: Bool = false, internal1080: Bool = false,
                        rom: URL, dlc7: URL? = nil, layers: inout [String], temp: URL) -> URL? {
        let baseSongs = internal1080 ? songs + [ghostRule] : songs
        guard enabled || internal1080,
              let original = read(rom.appendingPathComponent(weights), limit: 3762), original.count == 3762,
              digest(original) == "e9ff207c2eeab9b73a4bc970d3173bbb90090327ee854d5df94eecf69d911202",
              let base = weightFields(original, songs: baseSongs) else { return nil }
        let fm = FileManager.default
        func provider(_ relativePath: String) -> Int? {
            layers.firstIndex { fm.fileExists(atPath: URL(fileURLWithPath: $0).appendingPathComponent(relativePath).path) }
        }
        var table = original, offsets = base.offsets
        var position = layers.endIndex
        if let index = provider(weights) {
            let url = URL(fileURLWithPath: layers[index]).appendingPathComponent(weights)
            guard let custom = read(url, limit: 256 * 1024), let fields = weightFields(custom, songs: baseSongs),
                  base.otherKeys.isSubset(of: fields.otherKeys) else { return nil }
            table = custom
            offsets = fields.offsets
            // Preserve every unrelated byte and place the merged table
            // immediately before its provider so the change takes effect.
            position = index
        }
        var files = [(String, Data)]()
        for song in baseSongs {
            let path = adpPath(song.id)
            guard let offset = offsets[song.id], provider(path) == nil,
                  let adp = scaledADP(song, file: rom.appendingPathComponent(path), unlockPVRate: unlockPVRate) else { continue }
            table[offset] = 0x30 // ASCII zero selects the original MAX quality threshold for this PV.
            files.append((path, adp))
        }
        if !files.isEmpty { files.append((weights, table)) }
        // This DLC has its own weight table and a negative weight for PV001.
        // Keep the DLC's table intact and defer to any Mod supplying it or the ADP.
        if internal1080, let dlc7, provider(loveIsWarADP) == nil, provider(dlc7Weights) == nil,
           let dlcTable = read(dlc7.appendingPathComponent(dlc7Weights), limit: 641),
           digest(dlcTable) == "60b01fbe93fc4446efd6a39d9d5c4e6c9e89af0edd99695f2eded54a7167467b",
           let adp = scaledADP(loveIsWar, file: dlc7.appendingPathComponent(loveIsWarADP), unlockPVRate: false) {
            files.append((loveIsWarADP, adp))
        }
        guard !files.isEmpty else { return nil }
        // Foundation creates a unique, purgeable directory on the session
        // volume. An abrupt process exit leaves no PV data in Documents.
        guard let root = try? fm.url(for: .itemReplacementDirectory, in: .userDomainMask,
                                     appropriateFor: temp, create: true) else { return nil }
        do {
            for (relativePath, data) in files {
                let target = root.appendingPathComponent(relativePath)
                try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
                try data.write(to: target, options: .atomic)
            }
            layers.insert(root.path, at: position)
            return root
        } catch {
            try? fm.removeItem(at: root)
            NSLog("PJDV song render override unavailable (%d)", (error as NSError).code)
            return nil
        }
    }
}
