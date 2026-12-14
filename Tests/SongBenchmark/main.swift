import Foundation
func result(_ rate: Double, _ duration: Int, heat: Int = 0, complete: Bool = true) -> SongBenchmarkResult? {
    let timestamps = (0...Int(rate*Double(duration))).map { Double($0)/rate + 100 }
    return SongBenchmarkResult.evaluate(timestamps: timestamps, sourceFrames: UInt64(timestamps.count-1),
        duration: Double(duration), resolution: 720, difficulty: 3, hottest: heat, uninterrupted: complete)
}
precondition(result(60, 180)?.rating == .stable)
precondition(result(50, 180)?.rating == .reduce)
precondition(result(60, 20)?.rating == .inconclusive)
precondition(result(60, 180, heat: 2)?.limitation == .heat)
precondition(result(60, 180, complete: false)?.rating == .inconclusive)

for refresh in [60, 90, 120] {
    let frames = 60 * 180
    let times = (0...frames).map { i in
        (Double(i) * Double(refresh) / 60).rounded() / Double(refresh) + 100
    }
    let observed = SongBenchmarkResult.evaluate(timestamps: times, sourceFrames: UInt64(frames), duration: 180,
            resolution: 720, difficulty: 3, hottest: 0, uninterrupted: true, maximumRefresh: refresh)!
    precondition(observed.rating == .stable && abs(observed.displayFPS-60)<0.01)
    if refresh == 90 { precondition(observed.p95MS>22 && observed.p95MS<23) }
    let unstable = SongBenchmarkResult.evaluate(timestamps: times, sourceFrames: UInt64(frames-960), duration: 180,
            resolution: 720, difficulty: 3, hottest: 0, uninterrupted: true, maximumRefresh: refresh)!
    precondition(unstable.rating == .reduce)
}
let times = (0...10_800).map { 100+Double($0)/60 }
func testRun(_ rate: UInt64 = 10_800, bg: Bool = false, changed: Bool = false, sim: Bool = false) -> SongBenchmarkResult {
    SongBenchmarkResult.evaluate(timestamps: times,sourceFrames: rate,duration: 180,resolution: 720,difficulty: 3,
        hottest: 0,uninterrupted: !bg,configurationChanged: changed,simulator: sim)!
}
precondition(testRun(bg: true).limitation == .interrupted && testRun(changed: true).limitation == .changed)
precondition(testRun(sim:true).limitation == .simulator)
precondition(result(120, 180)?.limitation == .coverage)
precondition(SongBenchmarkTiers.forSession(preferred: 0,maximum: 720,temporary: 1080)==720)
precondition(SongBenchmarkTiers.forSession(preferred: 0,maximum: 1080,temporary: 1080)==1080)
precondition(SongBenchmarkTiers.forSession(preferred: 0,maximum: 1080,temporary: nil)==0)
precondition(SongBenchmarkTiers.forSession(preferred: 900,maximum: 1080,temporary: 900)==900)
precondition(SongBenchmarkTiers.lower(measured: 900,maximum: 1080)==720)
precondition(SongBenchmarkTiers.lower(measured: 1080,maximum: 720)==720)
precondition(SongBenchmarkTiers.lower(measured: 720,maximum: 720)==0)
precondition(SongBenchmarkTiers.lower(measured: 0,maximum: 720)==nil)
let config = SongBenchmarkConfiguration(resolution: 720,width: 1920,height: 1080,metalFX:true,hdr:false,rayTracing:false,
                                         enhanced:true,lowPower:false,maximumRefresh:120,pcMaterials:false)
let name = "bench-test-" + UUID().uuidString
let defaults = UserDefaults(suiteName:name)!
defaults.set(2,forKey:"gamePVInterpolation"); defaults.set(true,forKey:"gameHighRefreshChart")
defaults.set(0,forKey:"experimentalInternalHeight")
let fm = FileManager.default, store = fm.temporaryDirectory.appendingPathComponent(name)
try fm.createDirectory(at:store,withIntermediateDirectories:true)
defer { defaults.removePersistentDomain(forName:name); try? fm.removeItem(at:store) }
let valid = testRun()
var old = try JSONSerialization.jsonObject(with:JSONEncoder().encode(valid)) as! [String:Any]
old.removeValue(forKey:"limitation")
old.removeValue(forKey:"gradingVersion")
defaults.set(try JSONSerialization.data(withJSONObject:old),forKey:"lastGhostBenchmark.v1")
precondition(SongBenchmarkAttempt.load(from:defaults)?.date==nil && SongBenchmarkAttempt.load(from:defaults)?.result?.rating == .stable)
for status in [SongBenchmarkAttempt.Outcome.completed,.failed,.cancelled,.insufficient] {
    let entry=SongBenchmarkAttempt(date:Date(),outcome:status,config:config,result:status == .completed ? valid:nil,errorCode:nil,detail:nil)
    entry.save(to:defaults)
    let copy=SongBenchmarkAttempt.load(from:defaults)!
    precondition(copy.config==config && copy.outcome==status)
}
precondition(SongBenchmarkAttempt.lastRated(from:defaults)?.result?.rating == .stable)
let sampleStart = 100.0
func withDroppedFrames(start: Double, end: Double, length: Double) -> SongBenchmarkResult {
    let stamps = (0...Int(length*60)).map { Double($0)/60 }.filter { $0 < start || $0 >= end }.map { sampleStart+$0 }
    return SongBenchmarkResult.evaluate(timestamps: stamps,sourceFrames: UInt64(stamps.count-1),duration: length,
        resolution: 1080,difficulty: 3,hottest: 0,uninterrupted: true,sampleStart: sampleStart)!
}
let aligned = withDroppedFrames(start:57.55,end:58.45,length:180)
let spanning = withDroppedFrames(start:59.55,end:60.45,length:180)
let lastSegment = withDroppedFrames(start:180.12,end:181.6,length:181.8)
precondition(aligned.rating == .reduce && spanning.rating == .reduce && aligned.worstFiveSecondFPS == spanning.worstFiveSecondFPS)
precondition(spanning.worstFiveSecondFPS < 50 && lastSegment.worstFiveSecondFPS < 43 && lastSegment.rating == .reduce)
let missingEnd = withDroppedFrames(start:178.1,end:181,length:180)
let missingStart = withDroppedFrames(start:0,end:0.8,length:180)
precondition(missingEnd.limitation == .coverage && missingStart.limitation == .coverage)
precondition(defaults.integer(forKey:"gamePVInterpolation")==2 && defaults.bool(forKey:"gameHighRefreshChart") &&
             defaults.integer(forKey:"experimentalInternalHeight")==0)

if CommandLine.arguments.count > 1 {
    let csv = try String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8)
    let rows = csv.split(separator: "\n").dropFirst().compactMap { row -> Double? in
        let cols = row.split(separator: "\t")
        guard cols.count >= 2, let tick = Int(cols[0]), (4365...16208).contains(tick),
              let timestamp = Double(cols[1]), timestamp > 0 else { return nil }
        return timestamp
    }.sorted()
    let report = SongBenchmarkResult.evaluate(timestamps: rows, sourceFrames: 16208-4365,
        duration: rows.last!-rows.first!, resolution: 720, difficulty: 3, hottest: 0, uninterrupted: true)!
    print(String(decoding: try JSONEncoder().encode(report), as: UTF8.self))
    precondition(report.rating == .stable && report.longestMS > 100)
}
print("PASS stable/slow, 60/90/120 Hz, heat/interruption, tier ceilings/lower retry, unchanged settings, legacy report and history.")

// First import can have resources and even a mod profile directory but no game-created save.
do {
    let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    let base = temp.appendingPathComponent("ordinary", isDirectory: true)
    let mods = temp.appendingPathComponent("combination", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: temp) }
    try FileManager.default.createDirectory(at: mods, withIntermediateDirectories: true)
    func expect(_ problem: SongBenchmarkSave.Problem, at profile: URL) {
        do { _ = try SongBenchmarkSave.source(profile: profile, original: base); preconditionFailure("Expected save validation error") }
        catch let error as SongBenchmarkSave.Problem { precondition(error == problem) }
        catch { preconditionFailure("Unexpected error: \(error)") }
    }
    expect(.firstSaveNeeded, at: base)
    expect(.firstSaveNeeded, at: mods)
    precondition(!FileManager.default.fileExists(atPath: base.path))
    try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
    var fixture = Data(repeating: 0, count: 0x15264c)
    fixture[4] = 1 // Minimal unit fixture, never passed to the game.
    let systemFile = base.appendingPathComponent("sys.dat")
    try fixture.write(to: systemFile)
    let selected = try SongBenchmarkSave.source(profile: mods, original: base)
    precondition(selected == base)
    let modFile = mods.appendingPathComponent("sys.dat")
    precondition(!FileManager.default.fileExists(atPath: modFile.path))
    try Data().write(to: modFile)
    expect(.unreadable, at: mods)
    fixture[4] = 0
    try fixture.write(to: modFile)
    expect(.unreadable, at: mods)
    fixture[4] = 1
    fixture[0x1525a8] = 5
    try fixture.write(to: modFile)
    expect(.unreadable, at: mods)
    try FileManager.default.removeItem(at: modFile)
    try FileManager.default.createSymbolicLink(at: modFile, withDestinationURL: systemFile)
    expect(.unreadable, at: mods)
    print("PASS benchmark first-save preflight, empty mod fallback, malformed inputs and read-only behavior")
}
