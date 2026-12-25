import Foundation

// Run against two local, read-only fixtures. Never copy a game file into source control.
guard CommandLine.arguments.count == 4 else {
    fatalError("usage: test /path/to/romfs /path/to/Steam/stgpv266.farc /scratch")
}
let rom = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let pc = URL(fileURLWithPath: CommandLine.arguments[2])
let scratch = URL(fileURLWithPath: CommandLine.arguments[3], isDirectory: true)
let trial = scratch.appendingPathComponent(UUID().uuidString, isDirectory: true)
let fm = FileManager.default
let suite = "test.stage." + UUID().uuidString
let settings = UserDefaults(suiteName: suite)!
try fm.createDirectory(at: trial, withIntermediateDirectories: true)
defer {
    settings.removePersistentDomain(forName: suite)
    try? fm.removeItem(at: trial)
}
let fakeApp = trial.appendingPathComponent("Test.app")
let stage = trial.appendingPathComponent(MacStageHD.filename)
func expect(_ state: MacStageHD.State, base: URL, mods: [String] = []) throws {
    let selection = MacStageHD.Selection(defaults: settings, bundle: fakeApp)
    var layers = mods
    let (actual, output) = MacStageHD.prepare(selection, rom: base, layers: &layers, temp: trial)
    precondition(actual == state, "\(state) vs \(actual)")
    if let output {
        precondition(state == .active && layers == mods + [output.path])
        let file = output.appendingPathComponent(MacStageHD.relativePath)
        precondition(fm.contentsEqual(atPath: file.path, andPath: pc.path))
        let others = fm.enumerator(atPath: output.path)!.allObjects.compactMap { $0 as? String }.filter { $0.hasSuffix(".farc") }
        precondition(others == [MacStageHD.relativePath])
        try fm.removeItem(at: output)
    } else {
        precondition(layers == mods && state != .active)
    }
    let leftovers = try fm.contentsOfDirectory(atPath: trial.path).filter { $0.hasPrefix("MacStageHD-") }
    precondition(leftovers.isEmpty)
    print("PASS", actual)
}
try expect(.disabled, base: rom)
settings.set(true, forKey: MacStageHD.preference)
try expect(.baseMismatch, base: trial)
try expect(.unavailable, base: rom)
try fm.createSymbolicLink(at: stage, withDestinationURL: pc)
try expect(.unavailable, base: rom)
try fm.removeItem(at: stage)
try fm.copyItem(at: pc, to: stage)
try expect(.active, base: rom)
let mod = trial.appendingPathComponent("mod")
let destination = mod.appendingPathComponent(MacStageHD.relativePath)
try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
try Data([1]).write(to: destination)
try expect(.mod, base: rom, mods: [mod.path])
try fm.moveItem(at: destination, to: destination.deletingLastPathComponent().appendingPathComponent("stgpv266s01.farc"))
try expect(.mod, base: rom, mods: [mod.path])
let f = try FileHandle(forWritingTo: stage)
try f.seek(toOffset: 100_000)
try f.write(contentsOf: Data(repeating: 0, count: 256))
try f.close()
try expect(.unavailable, base: rom)
try fm.removeItem(at: stage)
let bookmark = try MacStageHD.validatedBookmark(pc)
MacStageHD.select(bookmarkData: bookmark, defaults: settings)
try expect(.active, base: rom)
settings.set(false, forKey: MacStageHD.preference)
MacStageHD.select(bookmarkData: bookmark, defaults: settings)
try expect(.disabled, base: rom)
let pinned = MacStageHD.Selection(defaults: settings, bundle: fakeApp, forHDStyle: true)
precondition(pinned.enabled && pinned.configured)
settings.set(true, forKey: MacStageHD.preference)
precondition(!MacStageHD.Selection(defaults: settings, bundle: fakeApp, forHDStyle: false).enabled)
precondition(pinned.enabled)
print("PASS explicit HD session snapshot and independent stage selection")
