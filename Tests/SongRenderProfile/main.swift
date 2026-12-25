// swiftc Sources/SongRenderProfile.swift Tests/SongRenderProfile/main.swift -o <test>
// <test> <scratch-directory> [user's original romfs directory [mounted DLC/8 directory]]
import Foundation
import Darwin

let args = CommandLine.arguments
precondition((2...4).contains(args.count))
let fm = FileManager.default
let temp = URL(fileURLWithPath: args[1]).appendingPathComponent(UUID().uuidString)
try fm.createDirectory(at: temp, withIntermediateDirectories: true)
defer { try? fm.removeItem(at: temp) }

let domain = "pjdv.tests.render." + UUID().uuidString
let defaults = UserDefaults(suiteName: domain)!
defer { defaults.removePersistentDomain(forName: domain) }
do {
    let key = "experimentalInternalHeight"
    let fx = "gameSpatialUpscaling"
    defaults.set(1080, forKey: key)
    defaults.set(false, forKey: fx)
    precondition(GameVisualStyle.selected(in: defaults) == .original)
    #if os(macOS) || targetEnvironment(macCatalyst)
    defaults.set(true, forKey: GameVisualStyle.stageKey)
    precondition(GameVisualStyle.selected(in: defaults) == .original)
    CharacterMaterialStyle.pc.select(in: defaults)
    precondition(GameVisualStyle.selected(in: defaults) == .hd)
    precondition(GameVisualStyle.allCases.count == 3)
    #else
    precondition(GameVisualStyle.allCases == [.original, .pc])
    #endif
    for start in GameVisualStyle.allCases {
        for end in GameVisualStyle.allCases {
            start.select(in: defaults)
            end.select(in: defaults)
            precondition(GameVisualStyle.selected(in: defaults) == end)
            precondition(CharacterMaterialStyle.selected(in: defaults) == end.material)
            precondition(defaults.integer(forKey: key) == 1080 && !defaults.bool(forKey: fx))
            #if os(macOS) || targetEnvironment(macCatalyst)
            precondition(defaults.bool(forKey: GameVisualStyle.stageKey) == (end == .hd))
            #endif
        }
    }
    defaults.removePersistentDomain(forName: domain)
}
#if os(macOS) || targetEnvironment(macCatalyst)
do {
    let suite = domain + ".mobile"
    let store = UserDefaults(suiteName: suite)!
    defer { store.removePersistentDomain(forName: suite) }
    let stage = "macStageTexturesHD.v1"
    let options = ["gameSpatialUpscaling", "macExperimentalUHDOutput", "gameHighRefreshChart",
                   "gameHDREnabled", "rtStageShadowEnabled", stage]
    for key in ["entryHighRenderQuality", "highRenderQuality"] {
        store.removePersistentDomain(forName: suite)
        let light = MacLightweightGraphics(defaults: store, qualityKey: key, stageKey: stage)
        let mac = InternalSceneResolution(defaults: store, mac: true, highPerformanceMac: true, gpuFamily: 9)
        // Unsupported heights and a small display must not create a backup or make writes.
        light.apply(.hd, maximum: .original)
        light.apply(.balanced, maximum: .fullHD)
        light.apply(.fullHD, maximum: .fullHD)
        precondition(!light.canRestore && mac.effective(upTo: .fullHD) == .fullHD)
        light.apply(.original, maximum: .original)
        precondition(light.canRestore && mac.effective(upTo: .fullHD) == .original)
        light.restore()
        precondition(!light.canRestore && (store.persistentDomain(forName: suite) ?? [:]).isEmpty)
        store.set(2, forKey: "gamePVInterpolation")
        store.set(2, forKey: "macSceneAlgorithm")
        for option in options { store.set(true, forKey: option) }
        CharacterMaterialStyle.pc.select(in: store)
        GameRenderQuality.high.store(in: store, key: key)
        mac.select(.fullHD)
        store.set("2160p", forKey: "macWindowPhysicalSize")
        store.set(Data([42]), forKey: "macPCStageBookmark.v1")
        let before = store.persistentDomain(forName: suite)!
        for mode: InternalSceneResolution.Mode in [.hd, .original, .hd] {
            light.apply(mode, maximum: .fullHD)
            precondition(light.canRestore && mac.effective(upTo: .fullHD) == mode)
            precondition(options.allSatisfy { !store.bool(forKey: $0) })
            precondition(GameRenderQuality.selection(defaults: store, key: key) == .standard)
            precondition(CharacterMaterialStyle.selected(in: store) == .original)
            precondition(store.integer(forKey: "gamePVInterpolation") == 0 && store.integer(forKey: "macSceneAlgorithm") == 0)
            precondition(store.string(forKey: "macWindowPhysicalSize") == "2160p" && store.data(forKey: "macPCStageBookmark.v1") == Data([42]))
        }
        MacLightweightGraphics(defaults: store, qualityKey: key, stageKey: stage).restore()
        precondition(!light.canRestore && NSDictionary(dictionary: before).isEqual(to: store.persistentDomain(forName: suite)!))
        light.apply(.hd, maximum: .hd)
        // Reapplying after a user edit must restore their new settings.
        store.set(true, forKey: "gameSpatialUpscaling")
        light.apply(.original, maximum: .fullHD)
        light.restore()
        precondition(store.bool(forKey: "gameSpatialUpscaling") && mac.effective(upTo: .fullHD) == .hd)
    }
    print("PASS Mac lightweight graphics: profile keys, screen limits, automatic defaults, PC restore, custom settings")
}
#endif

// Character style augments the args file the ROM would open, without modifying its owner.
do {
    precondition(CharacterMaterialStyle.selected(in: defaults) == .original)
    CharacterMaterialStyle.pc.select(in: defaults)
    precondition(CharacterMaterialStyle.selected(in: defaults) == .pc)
    CharacterMaterialStyle.original.select(in: defaults)
    precondition(CharacterMaterialStyle.selected(in: defaults) == .original)
    let base = temp.appendingPathComponent("style-base")
    let mod = temp.appendingPathComponent("style-mod")
    for dir in [base, mod] { try fm.createDirectory(at: dir, withIntermediateDirectories: false) }
    let args = "args.txt", token = Data("-no_npr\n".utf8)
    var layers = [mod.path]
    let disabled = try CharacterMaterialStyle.original.prepare(rom: base, layers: &layers, temp: temp)
    precondition(disabled == nil && layers == [mod.path])
    func verify(_ expected: Data) throws {
        var active = [mod.path]
        let generated = try CharacterMaterialStyle.pc.prepare(rom: base, layers: &active, temp: temp)!
        defer { try? fm.removeItem(at: generated) }
        let files = try fm.contentsOfDirectory(atPath: generated.path)
        let payload = try Data(contentsOf: generated.appendingPathComponent(args))
        precondition(files == [args] && payload == expected && active == [generated.path, mod.path])
    }
    try verify(token)
    try Data("-base\r\n".utf8).write(to: base.appendingPathComponent(args)); try verify(Data("-base\r\n".utf8) + token)
    let original = Data("-mod\n# -no_npr\n-other".utf8) + Data([0xff])
    let file = mod.appendingPathComponent(args)
    try original.write(to: file); try verify(original + Data([10]) + token)
    let reread = try Data(contentsOf: file); precondition(reread == original)
    try Data("-existing\r\n   -no_npr\t\r\n".utf8).write(to: file)
    let existing = try CharacterMaterialStyle.pc.prepare(rom: base, layers: &layers, temp: temp)
    precondition(existing == nil && layers == [mod.path])
    for bad in [Data([0, 65]), Data(repeating: 65, count: 256 * 1024 + 1)] {
        try bad.write(to: file)
        do { _ = try CharacterMaterialStyle.pc.prepare(rom: base, layers: &layers, temp: temp); preconditionFailure("accepted invalid args") }
        catch { precondition(layers == [mod.path]) }
    }
}

let key = "highRenderQuality"
func choice() -> GameRenderQuality { .selection(defaults: defaults, key: key) }

precondition(choice() == .automatic)
precondition(!choice().usesHighGameProfile(initialDocked: false))
precondition(choice().usesHighGameProfile(initialDocked: true))
precondition(!choice().improvesSongRendering(family: 7) && !choice().improvesSongRendering(family: 8))
precondition(choice().improvesSongRendering(family: 9))
GameRenderQuality.high.store(in: defaults, key: key)
precondition(choice().improvesSongRendering(family: 7) && choice().usesHighGameProfile(initialDocked: false))
GameRenderQuality.standard.store(in: defaults, key: key)
precondition(!choice().improvesSongRendering(family: 9) && !choice().usesHighGameProfile(initialDocked: true))
GameRenderQuality.automatic.store(in: defaults, key: key)
precondition(choice() == .automatic && defaults.object(forKey: key) == nil)

let internalResolution = InternalSceneResolution(defaults: defaults)
typealias Mode = InternalSceneResolution.Mode
func resolved(_ settings: InternalSceneResolution = internalResolution, _ ceiling: Mode = .fullHD) -> Mode {
    settings.effective(upTo: ceiling)
}
let highMac = InternalSceneResolution(defaults: defaults, mac: true, highPerformanceMac: true, gpuFamily: 9)
let family7Mac = InternalSceneResolution(defaults: defaults, mac: true, highPerformanceMac: true, gpuFamily: 7)
let ipad = InternalSceneResolution(defaults: defaults, gpuFamily: 9)
let entryMac = InternalSceneResolution(defaults: defaults, mac: true, gpuFamily: 7)
precondition(resolved(entryMac) == .hd && entryMac.maximum(panel: CGSize(width: 1920, height: 1080)) == .fullHD)
let fullPanel = CGSize(width: 3840, height: 2400)
precondition(resolved() == .hd && resolved(ipad) == .hd && resolved(highMac) == .fullHD)
precondition(resolved(highMac,.hd) == .hd && defaults.object(forKey: "experimentalInternalHeight") == nil)
precondition(highMac.maximum(panel:fullPanel) == .fullHD && family7Mac.maximum(panel:fullPanel) == .fullHD)
precondition(ipad.maximum(panel:fullPanel) == .hd && internalResolution.maximum(panel:fullPanel) == .hd)
precondition(highMac.maximum(panel:CGSize(width:2420,height:1668)) == .fullHD)
precondition(highMac.maximum(panel:CGSize(width:1600,height:900)) == .hd)
precondition(ipad.maximum(panel:CGSize(width:1279,height:720)) == .original)
precondition(InternalSceneResolution(defaults:defaults,gpuFamily:6).maximum(panel:fullPanel) == .original)
#if os(macOS) || targetEnvironment(macCatalyst)
highMac.select(.balanced)
precondition(resolved(highMac) == .balanced && resolved(ipad) == .hd)
defaults.removeObject(forKey: "experimentalInternalHeight")
#endif
for oldHeight in [1080,1440,2160] {
    defaults.set(oldHeight, forKey: "experimentalInternalHeight")
    precondition(resolved(ipad) == .hd && resolved() == .hd)
    precondition(resolved(highMac) == .fullHD)
    precondition(defaults.integer(forKey: "experimentalInternalHeight") == oldHeight)
}
defaults.removeObject(forKey:"experimentalInternalHeight")
defaults.set(false,forKey:"experimentalInternal1080p");precondition(resolved(ipad) == .original && resolved(highMac) == .original)
defaults.set(true,forKey:"experimentalInternal1080p");precondition(resolved(ipad) == .hd && resolved(highMac) == .fullHD)
defaults.set("1440fx",forKey:"outputResolution");internalResolution.select(.original);precondition(resolved(ipad) == .original && resolved(highMac) == .original)
let isolated = ["PJDV_APP_DATA_TEST_ROOT":temp.path,InternalSceneResolution.environmentKey:"1440"]
let forced = InternalSceneResolution(defaults: defaults, testEnvironment: isolated)
forced.select(.hd);precondition(resolved(forced) == .hd && resolved() == .original)
let forcedMac = InternalSceneResolution(defaults: defaults, mac: true, highPerformanceMac: true, gpuFamily: 9, testEnvironment: isolated)
precondition(resolved(forcedMac) == .fullHD && resolved(forcedMac,.fullHD) == .fullHD)
let oldOverride = ["PJDV_APP_DATA_TEST_ROOT":temp.path,"PJDV_INTERNAL_1080P":"1"]
precondition(resolved(InternalSceneResolution(defaults:defaults,testEnvironment:oldOverride)) == .hd)
precondition(resolved(InternalSceneResolution(defaults:defaults,testEnvironment:[InternalSceneResolution.environmentKey:"1080"])) == .original)
internalResolution.select(.hd);precondition(resolved(highMac) == .hd && defaults.string(forKey:"outputResolution") == "1440fx")
print("Original, fixed 720p, optional Mac 1080p, legacy preferences, hardware/panel caps and independent output passed")

var ownedTestLayers = [URL]()
defer { for layer in ownedTestLayers { try? fm.removeItem(at: layer) } }
let asset = SongRenderOverlay.adpPath(269)
let weights = SongRenderOverlay.weights
let unknown = temp.appendingPathComponent("unknown"), mod = temp.appendingPathComponent("mod")
func store(_ data: Data, in root: URL, at name: String) throws {
    let file = root.appendingPathComponent(name)
    try fm.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    try data.write(to: file)
}
func plan(_ rom: URL, layers: [String] = [], enabled: Bool = true, unlockPVRate: Bool = false,
          internal1080: Bool = false, dlc7: URL? = nil, destination: URL = temp) -> (URL?, [String]) {
    var ordered = layers
    let output = SongRenderOverlay.prepare(enabled: enabled, unlockPVRate: unlockPVRate, internal1080: internal1080,
                                           rom: rom, dlc7: dlc7, layers: &ordered, temp: destination)
    if let output { ownedTestLayers.append(output) }
    return (output, ordered)
}
func require(_ value: URL?) throws -> URL {
    guard let value else { throw NSError(domain: "missing expected layer", code: 1) }
    return value
}
precondition(plan(unknown).0 == nil)
try store(Data(repeating: 0, count: 15_032), in: unknown, at: asset)
try store(Data(repeating: 0, count: 3762), in: unknown, at: weights)
precondition(plan(unknown).0 == nil)
if args.count >= 3 {
    let rom = URL(fileURLWithPath: args[2])
    let table = try Data(contentsOf: rom.appendingPathComponent(weights))
    let source = String(decoding: table, as: UTF8.self)
    let ids = [269, 271, 832]
    func verifyLayer(_ root: URL, songs allowed: [Int], input: String) throws {
        var expected = input
        for id in ids {
            let path = SongRenderOverlay.adpPath(id)
            let file = root.appendingPathComponent(path)
            precondition(fm.fileExists(atPath: file.path) == allowed.contains(id))
            if allowed.contains(id) {
                let w = id == 271 ? 3 : 1
                expected = expected.replacingOccurrences(of: "pv_weight.\(id)=\(w)", with: "pv_weight.\(id)=0")
            }
        }
        let actual = try Data(contentsOf: root.appendingPathComponent(weights))
        precondition(actual == Data(expected.utf8))
    }
    let vanilla = try require(plan(rom).0)
    try verifyLayer(vanilla, songs: ids, input: source)
    for (id, offset, prior) in [(269, 0x430, 0x30), (271, 0x730, 0x30), (832, 0x6d0, 0x50)] {
        let path = SongRenderOverlay.adpPath(id)
        let original = try Data(contentsOf: rom.appendingPathComponent(path))
        let changed = try Data(contentsOf: vanilla.appendingPathComponent(path))
        precondition(original.count == changed.count)
        precondition(original.indices.filter { original[$0] != changed[$0] } == [offset + 2])
        precondition(original[offset..<(offset + 4)].elementsEqual([0, 0, UInt8(prior), 0x3f]))
        precondition(changed[offset..<(offset + 4)].elementsEqual([0, 0, 0x80, 0x3f]))
    }
    let explicitHigh = try require(plan(rom, unlockPVRate: true).0)
    try verifyLayer(explicitHigh, songs: ids, input: source)
    for id in ids {
        let path = SongRenderOverlay.adpPath(id)
        let automatic = try Data(contentsOf: vanilla.appendingPathComponent(path))
        let high = try Data(contentsOf: explicitHigh.appendingPathComponent(path))
        let changedOffsets = automatic.indices.filter { automatic[$0] != high[$0] }
        if let flag = [271: 0x770, 832: 0x710][id] {
            precondition(changedOffsets == [flag] && automatic[flag] == 1 && high[flag] == 0)
        } else { precondition(changedOffsets.isEmpty) }
    }
    let overlayADPs = try fm.contentsOfDirectory(atPath: vanilla.appendingPathComponent("rom_switch/rom/add_param").path)
    precondition(Set(overlayADPs) == Set(ids.map { "pv_\($0).adp" }))
    precondition(plan(rom, enabled: false).0 == nil)

    let dlc7 = args.count == 4 ? URL(fileURLWithPath: args[3]) : nil
    let ghostPath = SongRenderOverlay.adpPath(266)
    let koiPath = SongRenderOverlay.loveIsWarADP
    let internalOnly = try require(plan(rom, enabled: false, internal1080: true, dlc7: dlc7).0)
    func verifyScaleOnly(_ path: String, originalRoot: URL, offset: Int) throws {
        var original = try Data(contentsOf: originalRoot.appendingPathComponent(path))
        original.replaceSubrange(offset..<(offset + 4), with: [0, 0, 0x80, 0x3f])
        let output = try Data(contentsOf: internalOnly.appendingPathComponent(path))
        precondition(output == original)
    }
    try verifyScaleOnly(ghostPath, originalRoot: rom, offset: 0x5f0)
    let autoTable = try String(contentsOf: vanilla.appendingPathComponent(weights), encoding: .utf8)
    let experimentalTable = try String(contentsOf: internalOnly.appendingPathComponent(weights), encoding: .utf8)
    precondition(experimentalTable == autoTable.replacingOccurrences(of: "pv_weight.266=3", with: "pv_weight.266=0"))
    for id in ids {
        let path = SongRenderOverlay.adpPath(id)
        let defaultSong = try Data(contentsOf: vanilla.appendingPathComponent(path))
        let experimentalSong = try Data(contentsOf: internalOnly.appendingPathComponent(path))
        precondition(defaultSong == experimentalSong) // no PV cadence unlock
    }
    let omittedDLC = try require(plan(rom, internal1080: true).0)
    precondition(!fm.fileExists(atPath: omittedDLC.appendingPathComponent(koiPath).path))
    if let dlc7 {
        try verifyScaleOnly(koiPath, originalRoot: dlc7, offset: 0x4b0)
        precondition(!fm.fileExists(atPath: internalOnly.appendingPathComponent(SongRenderOverlay.dlc7Weights).path))
        let off = try require(plan(rom, dlc7: dlc7).0)
        precondition(!fm.fileExists(atPath: off.appendingPathComponent(koiPath).path))
        let songMod = temp.appendingPathComponent("internal-song-mod")
        try store(Data("custom Ghost Rule ADP".utf8), in: songMod, at: ghostPath)
        let partial = try require(plan(rom, layers: [songMod.path], internal1080: true, dlc7: dlc7).0)
        precondition(!fm.fileExists(atPath: partial.appendingPathComponent(ghostPath).path))
        precondition(fm.fileExists(atPath: partial.appendingPathComponent(koiPath).path))
        let partialTable = try String(contentsOf: partial.appendingPathComponent(weights), encoding: .utf8)
        precondition(partialTable == autoTable)
        for customPath in [koiPath, SongRenderOverlay.dlc7Weights] {
            let dlcMod = temp.appendingPathComponent(UUID().uuidString)
            try store(Data("custom DLC resource".utf8), in: dlcMod, at: customPath)
            let layer = try require(plan(rom, layers: [dlcMod.path], internal1080: true, dlc7: dlc7).0)
            precondition(fm.fileExists(atPath: layer.appendingPathComponent(ghostPath).path))
            precondition(!fm.fileExists(atPath: layer.appendingPathComponent(koiPath).path))
        }
        print("Internal 1080p PV266 + DLC7 PV001: exact scale-only bytes, DLC weight intact, off/absent DLC and partial Mods passed")
    }
    // A complete table may contain other Mod edits and its own formatting.
    let other = source.replacingOccurrences(of: "pv_weight.002=0", with: "pv_weight.002=-2")
        .replacingOccurrences(of: "\n", with: "\r\n") + "pv_weight.1999=-2\r\n"
    try store(Data(other.utf8), in: mod, at: weights)
    let unrelated = temp.appendingPathComponent("earlier").path
    let (merged, ordered) = plan(rom, layers: [unrelated, mod.path])
    let mergedRoot = try require(merged)
    precondition(ordered == [unrelated, mergedRoot.path, mod.path])
    try verifyLayer(mergedRoot, songs: ids, input: other)
    let modSource = try Data(contentsOf: mod.appendingPathComponent(weights))
    precondition(modSource == Data(other.utf8))

    for id in ids {
        let path = SongRenderOverlay.adpPath(id)
        try store(Data("custom ADP".utf8), in: mod, at: path)
        let root = try require(plan(rom, layers: [mod.path], unlockPVRate: true).0)
        try verifyLayer(root, songs: ids.filter { $0 != id }, input: other)
        try fm.removeItem(at: mod.appendingPathComponent(path))
    }
    for content in [
        source.replacingOccurrences(of: "pv_weight.269=1", with: "pv_weight.269=-2"),
        source.replacingOccurrences(of: "pv_weight.269=1", with: ""),
        source + "pv_weight.0269=1\n",
        source + "pv_weight.269=1\n"
    ] {
        try store(Data(content.utf8), in: mod, at: weights)
        try verifyLayer(require(plan(rom, layers: [mod.path]).0), songs: [271, 832], input: content)
    }
    for invalid in ["pv_weight.269=1\n", source + "unknown=1\n"] {
        try store(Data(invalid.utf8), in: mod, at: weights)
        let (layer, paths) = plan(rom, layers: [mod.path])
        precondition(layer == nil && paths == [mod.path])
    }
    // An unknown PV269 asset must not suppress PV271; a missing PV832 is skipped independently.
    try store(table, in: unknown, at: weights)
    let teo = SongRenderOverlay.adpPath(271)
    try store(Data(contentsOf: rom.appendingPathComponent(teo)), in: unknown, at: teo)
    try verifyLayer(require(plan(unknown).0), songs: [271], input: source)
    let separate = try require(plan(rom).0)
    precondition(separate != vanilla && !separate.path.hasPrefix(temp.path + "/"))
    var firstStat = stat(), secondStat = stat()
    precondition(stat(temp.path, &firstStat) == 0 && stat(separate.path, &secondStat) == 0)
    precondition(firstStat.st_dev == secondStat.st_dev)
    try fm.removeItem(at: separate)
    precondition(fm.fileExists(atPath: vanilla.appendingPathComponent(weights).path))

    // A real write failure occurs after the system grants our replacement directory.
    var saved = rlimit()
    precondition(getrlimit(RLIMIT_FSIZE, &saved) == 0)
    let originalHandler = signal(SIGXFSZ, SIG_IGN)
    var limited = saved
    limited.rlim_cur = 512
    precondition(setrlimit(RLIMIT_FSIZE, &limited) == 0)
    var failedLayers = [unrelated]
    let failed = SongRenderOverlay.prepare(enabled: true, rom: rom, layers: &failedLayers, temp: temp)
    precondition(setrlimit(RLIMIT_FSIZE, &saved) == 0)
    signal(SIGXFSZ, originalHandler)
    precondition(failed == nil && failedLayers == [unrelated])
    let afterTable = try Data(contentsOf: rom.appendingPathComponent(weights))
    precondition(afterTable == table)
    print("PV269/271/832: exact time-zero scale, explicit-high cadence flags and three weights; later keyframes, per-song Mod priority, unrelated rows, invalid assets and staging fallback passed")
}
print("Auto/standard/high, GPU family 7/8/9, missing and unknown baseline passed")
