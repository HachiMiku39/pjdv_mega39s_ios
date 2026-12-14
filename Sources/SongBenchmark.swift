import Foundation

struct SongBenchmarkConfiguration: Codable, Equatable {
    let resolution: Int
    let width, height: Int
    let metalFX, hdr, rayTracing, enhanced, lowPower: Bool
    let maximumRefresh: Int
    let pcMaterials: Bool
    #if targetEnvironment(macCatalyst)
    var macStageHD: Bool? = nil
    #endif
}

struct SongBenchmarkResult: Codable {
    enum Rating: String, Codable { case stable, reduce, inconclusive }
    enum Limitation: String, Codable { case interrupted, heat, coverage, simulator, changed }
    let resolution, difficulty: Int
    let duration, sourceFPS, displayFPS, p95MS, p99MS, longestMS: Double
    let over25MS, over50MS: Int
    let worstFiveSecondFPS: Double
    let hottest: Int
    let rating: Rating
    let limitation: Limitation?
    let gradingVersion: Int?
    static let currentGradingVersion = 2

    static func evaluate(timestamps: [Double], sourceFrames: UInt64, duration: Double,
                         resolution: Int, difficulty: Int, hottest: Int,
                         uninterrupted: Bool, configurationChanged: Bool = false,
                         simulator: Bool = false, maximumRefresh: Int = 60, sampleStart: Double? = nil) -> SongBenchmarkResult? {
        guard duration.isFinite, duration > 0, duration <= 900,
              [0, 720, 900, 1080].contains(resolution), (0...4).contains(difficulty),
              (2...72_000).contains(timestamps.count), let firstStamp = timestamps.first, let lastStamp = timestamps.last,
              timestamps.allSatisfy(\.isFinite), lastStamp > firstStamp, lastStamp-firstStamp <= 900 else { return nil }
        let start = sampleStart ?? firstStamp
        let end = start + duration
        guard start.isFinite, end.isFinite else { return nil }
        // Presented times and the host sample bounds share the monotonic clock.
        // A drawable committed before the sample can call back after it starts.
        let presented = timestamps.filter { $0 >= start && $0 <= end }
        guard presented.count >= 2, let first = presented.first, let last = presented.last else { return nil }
        var intervals: [Double] = []
        intervals.reserveCapacity(presented.count-1)
        for (a, b) in zip(presented, presented.dropFirst()) {
            guard a < b else { return nil }
            intervals.append((b-a)*1_000)
        }
        let sorted = intervals.sorted()
        func percentile(_ fraction: Double) -> Double { sorted[Int(ceil(fraction * Double(sorted.count)))-1] }
        let slow = intervals.filter { $0 > 25.05 }.count
        let source = Double(sourceFrames) / duration
        let display = Double(intervals.count) / (last-first)
        let worst = slowestFiveSeconds(in: presented, from: start, through: end)
        let limit: Limitation?
        if !uninterrupted { limit = .interrupted }
        else if configurationChanged { limit = .changed }
        else if simulator { limit = .simulator }
        else if hottest >= 2 { limit = .heat }
        else if display > 75 || source > 75 || duration < 120 || duration > 600 || first-start > 0.25 || end-last > 0.25 || sourceFrames==0 { limit = .coverage }
        else { limit = nil }
        // 60 presentations on a 90 Hz panel alternate between one and two
        // refresh periods. Require the observed cadence before relaxing P95.
        let quantum = 1000.0 / 90.0
        let one = intervals.lazy.filter { abs($0-quantum) <= 0.65 }.count
        let two = intervals.lazy.filter { abs($0-2*quantum) <= 0.65 }.count
        let count = Double(intervals.count)
        let cadence90 = maximumRefresh >= 90 && Double(one + two) / count >= 0.95 &&
            Double(min(one, two)) / count >= 0.35
        let p95Budget = cadence90 ? 2*quantum + 0.65 : 18.0
        let stable = source >= 58.5 && display >= 58.5 && percentile(0.95)<=p95Budget && Double(slow)/Double(intervals.count)<=0.015 && worst>=54
        return Self(resolution: resolution, difficulty: difficulty, duration: duration, sourceFPS: source, displayFPS: display,
                    p95MS: percentile(0.95), p99MS: percentile(0.99), longestMS: sorted.last!, over25MS: slow,
                    over50MS: intervals.filter { $0>50.05 }.count, worstFiveSecondFPS: worst, hottest: hottest,
                    rating: limit == nil ? (stable ? .stable : .reduce) : .inconclusive, limitation: limit, gradingVersion: Self.currentGradingVersion)
    }
    // Count presentations in (t, t+5]. The count can decrease only as
    // t crosses a presentation. Include both endpoints of the observed song.
    private static func slowestFiveSeconds(in times: [Double], from start: Double, through end: Double) -> Double {
        guard end - start >= 5 else { return 0 }
        var left = 0, right = 0, minimum = Int.max
        func count(startingAt t: Double) {
            let epsilon = 0.0000001  // roundoff at an exact refresh boundary
            while left < times.count && times[left] <= t + epsilon { left += 1 }
            right = max(left, right)
            while right < times.count && times[right] <= t + 5 + epsilon { right += 1 }
            minimum = min(minimum, right-left)
        }
        count(startingAt: start)
        for t in times {
            if t > end-5 { break }
            count(startingAt: t)
        }
        count(startingAt: end-5)
        return Double(minimum)/5
    }
}

struct SongBenchmarkAttempt: Codable {
    enum Outcome: String, Codable { case completed, cancelled, failed, insufficient }
    let date: Date?
    let outcome: Outcome
    let config: SongBenchmarkConfiguration?
    let result: SongBenchmarkResult?
    let errorCode: Int32?
    let detail: String?

    private static let key = "pjdv.ghostBenchmark.lastAttempt.v2"
    private static let ratedKey = "pjdv.ghostBenchmark.lastRated.v3"
    var isRated: Bool {
        guard outcome == .completed, let result else { return false }
        return result.gradingVersion == SongBenchmarkResult.currentGradingVersion && result.rating != .inconclusive
    }
    static func lastRated(from defaults: UserDefaults = .standard) -> Self? {
        guard let data = defaults.data(forKey: ratedKey), data.count < 32_768,
              let run = try? JSONDecoder().decode(Self.self, from: data), run.isRated else { return nil }
        return run
    }
    static func load(from defaults: UserDefaults = .standard) -> Self? {
        if let data = defaults.data(forKey: key), data.count < 32_768,
           let attempt = try? JSONDecoder().decode(Self.self, from: data) { return attempt }
        guard let legacy = defaults.data(forKey: "lastGhostBenchmark.v1"), legacy.count < 32_768,
              let result = try? JSONDecoder().decode(SongBenchmarkResult.self, from: legacy),
              [0, 720, 1080].contains(result.resolution), (0...4).contains(result.difficulty) else { return nil }
        return Self(date: nil, outcome: .completed, config: nil, result: result, errorCode: nil, detail: nil)
    }
    func save(to defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(self), data.count < 32_768 else { return }
        defaults.set(data, forKey: Self.key)
        if isRated { defaults.set(data, forKey: Self.ratedKey) }
    }
}

enum SongBenchmarkTiers {
    static func lower(measured: Int, maximum: Int) -> Int? {
        guard [720, 900, 1080].contains(measured), [0, 720, 900, 1080].contains(maximum) else { return nil }
        return min(measured >= 900 ? 720 : 0, maximum)
    }
    static func forSession(preferred: Int, maximum: Int, temporary: Int?) -> Int {
        min(temporary ?? preferred, maximum)
    }
}

enum SongBenchmarkSave {
    enum Problem: Error { case firstSaveNeeded, unreadable }

    // The benchmark knows only the retail v1.0.9 sys.dat layout. The guest
    // validates the menu fields again when reading its isolated copy.
    private static func check(_ folder: URL) throws {
        let file = folder.appendingPathComponent("sys.dat")
        do {
            let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
            guard attributes[.type] as? FileAttributeType == .typeRegular,
                  (attributes[.size] as? NSNumber)?.intValue == 0x15264c else { throw Problem.unreadable }
            let handle = try FileHandle(forReadingFrom: file)
            defer { try? handle.close() }
            func word(_ bytes: Data, at offset: Int) -> UInt32 {
                bytes[offset..<offset+4].reversed().reduce(0) { ($0 << 8) | UInt32($1) }
            }
            guard let header = try handle.read(upToCount: 8), header.count == 8,
                  word(header, at: 0) == 0 else { throw Problem.unreadable }
            let firstID = word(header, at: 4)
            guard firstID == UInt32.max || (1...24575).contains(firstID) else { throw Problem.unreadable }
            try handle.seek(toOffset: 0x1525a8)
            guard let menu = try handle.read(upToCount: 16), menu.count == 16,
                  word(menu, at: 0) <= 4, word(menu, at: 4) <= 24575,
                  word(menu, at: 12) <= 32 else { throw Problem.unreadable }
        } catch let error as CocoaError where error.code == .fileNoSuchFile || error.code == .fileReadNoSuchFile {
            throw Problem.firstSaveNeeded
        } catch {
            throw Problem.unreadable
        }
    }

    static func source(profile: URL, original: URL) throws -> URL {
        do {
            try check(profile)
            return profile
        } catch Problem.firstSaveNeeded where profile != original {
            // A new mod combination can use the ordinary save as a read-only
            // seed. Never materialize a combination save just to run a test.
            try check(original)
            return original
        }
    }
}
