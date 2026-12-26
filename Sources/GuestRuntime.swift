import Foundation
import AVFAudio

@_silgen_name("pjdv_guest_load")
private func loadGuestImages(_ error: UnsafeMutablePointer<CChar>, _ capacity: UInt) -> Int32
@_silgen_name("pjdv_guest_math_probe")
private func guestMathProbe() -> Int32
@_silgen_name("pjdv_guest_autoplay_supported") private func autoplaySupported() -> Int32
@_silgen_name("pjdv_autoplay_configure") private func configureAutoplay(_ enabled: Int32)

// Changed only on the idle launcher. Every enabled session gets a fresh save
// snapshot; no test scores, options or clear flags are ever merged back.
enum AutoPlaySession {
    static var supported: Bool { autoplaySupported() != 0 }
    static var enabled = ProcessInfo.processInfo.environment["PJDV_AUTOPLAY"] == "1"
    private static var disposableRoot: URL?
    static func saveDirectory(normal: URL, temp: URL, enabled: Bool) throws -> URL {
        configureAutoplay(0)
        guard enabled else { return normal }
        guard supported else { throw NSError(domain: "PJDV.AutoPlay", code: 1,
            userInfo: [NSLocalizedDescriptionKey: L("当前构建未包含 AutoPlay 测试入口")]) }
        #if targetEnvironment(macCatalyst) && PJDV_SCORE_QA
        // Only an expressly isolated QA build can reopen a disposable test
        // profile. Never reopen it in a player build or copy it to a live save.
        if let test=ProcessInfo.processInfo.environment["PJDV_APP_DATA_TEST_ROOT"],
           test.hasPrefix("/"),ProcessInfo.processInfo.environment["PJDV_REPLAY_SCORE_QA"]=="1",
           ProcessInfo.processInfo.environment["PJDV_AUTOPLAY"]=="1",
           let key=getenv("PJDV_SCORE_DOMAIN").map({String(cString:$0)}), key.count==64,
           key.allSatisfy({$0.isHexDigit}),temp.deletingLastPathComponent().path==test {
            let group=temp.appendingPathComponent("AutoPlayQA/"+key,isDirectory:true)
            guard group.resolvingSymlinksInPath().standardizedFileURL.path==group.standardizedFileURL.path
                else {throw ModLoadError.unsupported}
            let existing=try ModComposition.scoreSave(root:group,domain:key,readOnly:true)
            guard existing.resolvingSymlinksInPath().standardizedFileURL.path==existing.standardizedFileURL.path
                else {throw ModLoadError.unsupported}
            if !FileManager.default.fileExists(atPath:existing.path) {
                try FileManager.default.createDirectory(at:group,withIntermediateDirectories:true)
                let source=group.appendingPathComponent(UUID().uuidString,isDirectory:true)
                defer {try? FileManager.default.removeItem(at:source)}
                if FileManager.default.fileExists(atPath:normal.path) {
                    try FileManager.default.copyItem(at:normal,to:source)
                } else {try FileManager.default.createDirectory(at:source,withIntermediateDirectories:true)}
                try FileManager.default.moveItem(at:source,to:existing)
            }
            configureAutoplay(1)
            return existing
        }
        #endif
        let root = temp.appendingPathComponent("AutoPlay", isDirectory: true).appendingPathComponent(UUID().uuidString, isDirectory: true)
        let save = root.appendingPathComponent("GuestSave", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        do {
            if FileManager.default.fileExists(atPath: normal.path) { try FileManager.default.copyItem(at: normal, to: save) }
            else { try FileManager.default.createDirectory(at: save, withIntermediateDirectories: true) }
        } catch { try? FileManager.default.removeItem(at: root); throw error }
        disposableRoot = root
        configureAutoplay(1)
        return save
    }
    static func end() {
        configureAutoplay(0)
        if let root = disposableRoot { try? FileManager.default.removeItem(at: root) }
        disposableRoot = nil
    }
}

@_silgen_name("pjdv_attach_metal_layer")
func attachGuestMetalLayer(_ layer: UnsafeMutableRawPointer?)

@_silgen_name("pjdv_guest_boot")
private func bootGuest(_ rom: UnsafePointer<CChar>, _ dlc: UnsafePointer<CChar>, _ save: UnsafePointer<CChar>, _ temp: UnsafePointer<CChar>, _ log: UnsafePointer<CChar>) -> Int32
@_silgen_name("pjdv_guest_state")
private func readGuestState(_ out: UnsafeMutablePointer<CChar>, _ capacity: UInt)

// UIKit scenes share one native runtime. Retain its owner even if the
// presenting window disconnects while the preparation worker is running.
@MainActor final class GameSessionOwnership<Owner: AnyObject> {
    private(set) var current: Owner?

    func claim(_ candidate: Owner) -> Bool {
        guard current == nil else { return false }
        current = candidate
        return true
    }

    func finish(_ candidate: Owner, cleanup: () -> Void) -> Bool {
        guard current === candidate else { return false }
        cleanup()
        current = nil
        return true
    }
}

enum GuestRuntime {
    enum LaunchEvent {
        case status(String)
        #if targetEnvironment(macCatalyst)
        case macStage(MacStageHD.State)
        #endif
        case started
        case failed(String)
    }
    private static var resources: ResourceAccess?
    private static let initialOverlay = ProcessInfo.processInfo.environment["DM_ROMFS_OVERLAY"]
    private static var modMenuRoot: URL?
    private static var songRenderRoot: URL?
    #if targetEnvironment(macCatalyst)
    private static var macStageRoot: URL?
    #endif
    private static var characterMaterialRoot: URL?
    private static var gameTextFontRoot: URL?
    static func releaseResourceAccess() {
        resources = nil; AutoPlaySession.end()
        if let root = modMenuRoot { try? FileManager.default.removeItem(at:root) }
        modMenuRoot = nil
        if let root = songRenderRoot { try? FileManager.default.removeItem(at: root) }
        songRenderRoot = nil
        if let root = gameTextFontRoot { try? FileManager.default.removeItem(at: root) }
        gameTextFontRoot = nil
        if let root = characterMaterialRoot { try? FileManager.default.removeItem(at: root) }
        characterMaterialRoot = nil
        #if targetEnvironment(macCatalyst)
        if let root = macStageRoot { try? FileManager.default.removeItem(at: root) }
        macStageRoot = nil
        #endif
    }
    static func currentStatus() -> String {
        var value = [CChar](repeating: 0, count: 256)
        value.withUnsafeMutableBufferPointer { readGuestState($0.baseAddress!, UInt($0.count)) }
        return String(cString: value)
    }
    static func validateMapping(enhanceSongs: Bool, unlockPVRate: Bool = false, internal1080: Bool = false,
                                visualStyle: GameVisualStyle = .original, songTest: Bool = false,
                                completion: @escaping (LaunchEvent) -> Void) {
        let autoplay = songTest || AutoPlaySession.enabled
        let useGoogleSans = GameTextFontSelection.usesGoogleSans
        let launchOverlay = initialOverlay
        #if targetEnvironment(macCatalyst)
        let macStage = MacStageHD.Selection(forHDStyle: visualStyle == .hd)
        #endif
        DispatchQueue.global(qos: .userInitiated).async {
            let selectedMods = Result { try RuntimeModCatalog.current.selectedMods() }
            var error = [CChar](repeating: 0, count: 256)
            let loaded = error.withUnsafeMutableBufferPointer {
                loadGuestImages($0.baseAddress!, UInt($0.count))
            }
            guard loaded != 0 else {
                let message = "Guest mapping failed: " + String(cString: error)
                DispatchQueue.main.async { completion(.failed(message)) }
                return
            }
            guard guestMathProbe() != 0 else {
                DispatchQueue.main.async { completion(.failed("Guest native SDK probe failed")) }
                return
            }
            DispatchQueue.main.async { completion(.status("Guest images mapped • SDK probe passed\nGame initialization pending")) }
            do {
                let audio = AVAudioSession.sharedInstance()
                try audio.setCategory(.playback, mode: .default)
                try audio.setPreferredSampleRate(48_000)
                try audio.setPreferredIOBufferDuration(0.005)
                try audio.setActive(true)
                let documents = ResourceLibrary.appDataRoot
                #if targetEnvironment(macCatalyst)
                // An explicit isolated profile is useful for first-boot regression.
                // Ordinary launches always keep the existing Documents profile.
                let originalSave = ProcessInfo.processInfo.environment["PJDV_SAVE_TEST_ROOT"].map { URL(fileURLWithPath: $0, isDirectory: true) }
                    ?? documents.appendingPathComponent("GuestSave", isDirectory: true)
                #else
                let originalSave = documents.appendingPathComponent("GuestSave", isDirectory: true)
                #endif
                let temp = documents.appendingPathComponent("GuestTemp", isDirectory: true)
                let access = try ResourceLibrary.open()
                let layout = try ResourceLayout.locate(access.root)
                var normalSave: URL
                var modLayers = [String]()
                let mods=try selectedMods.get()
                unsetenv("PJDV_SCORE_DOMAIN")
                if !mods.isEmpty {
                    let scoreDomain=ModComposition.scoreDomain(mods)
                    setenv("PJDV_SCORE_DOMAIN",scoreDomain,1)
                    let session=try ModComposition.prepare(mods,catalog:RuntimeModCatalog.current,base:layout.rom,dlc:layout.dlc,
                        root:ModInbox.managedRoot(under:documents).appendingPathComponent("Compositions",isDirectory:true))
                    modLayers = session.paths
                    let profile=ModInbox.managedRoot(under:documents).appendingPathComponent("Profiles/"+session.profileID!,isDirectory:true)
                    normalSave = try ModComposition.scoreSave(root:profile,domain:scoreDomain,readOnly:autoplay || songTest)
                    if !songTest, !FileManager.default.fileExists(atPath:normalSave.path), FileManager.default.fileExists(atPath:originalSave.path) {
                        if autoplay { normalSave = originalSave }
                        else {
                            let parent=normalSave.deletingLastPathComponent()
                            try FileManager.default.createDirectory(at:parent,withIntermediateDirectories:true)
                            let staging=parent.appendingPathComponent(".seed-"+UUID().uuidString,isDirectory:true)
                            defer {try? FileManager.default.removeItem(at:staging)}
                            try FileManager.default.copyItem(at:originalSave,to:staging)
                            try FileManager.default.moveItem(at:staging,to:normalSave)
                        }
                    }
                } else {
                    normalSave = originalSave
                }
                if songTest {
                    normalSave = try SongBenchmarkSave.source(profile: normalSave, original: originalSave)
                } else {
                    try FileManager.default.createDirectory(at: normalSave, withIntermediateDirectories: true)
                }
                try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
                var layers = modLayers + (launchOverlay ?? "").split(separator: ":").map(String.init)
                let dlc7 = internal1080 && layout.dlcContents.contains(where: { $0.index == 8 })
                    ? layout.dlc.appendingPathComponent("8", isDirectory: true) : nil
                songRenderRoot = SongRenderOverlay.prepare(enabled: enhanceSongs, unlockPVRate: unlockPVRate, internal1080: internal1080,
                                                          rom: layout.rom, dlc7: dlc7, layers: &layers, temp: temp)
                AppLanguage.configure(available: layout.languages)
                if useGoogleSans {
                    do {
                        gameTextFontRoot = try GameTextFontOverlay.prepare(rom: layout.rom, dlc: layout.dlc,
                            dlcIndexes: layout.dlcContents.map(\.index), layers: &layers, temp: temp, language: AppLanguage.current)
                    } catch {
                        let message = L("Google Sans 字体无法应用，本次使用游戏原字体。")
                        NSLog("PJDV: %@ (%@ %ld)", message, (error as NSError).domain, (error as NSError).code)
                        DispatchQueue.main.async { completion(.status(message)) }
                    }
                }
                do {
                    characterMaterialRoot = try visualStyle.material.prepare(rom: layout.rom, layers: &layers, temp: temp)
                    NSLog("PJDV visual style %@, material %@", visualStyle.rawValue, visualStyle.material.rawValue)
                } catch {
                    let message = L("无法应用 PC 人物材质。请检查游戏或 MOD 的 args.txt，或在画质菜单选择原版人物画风。")
                    DispatchQueue.main.async { completion(.failed(message)) }
                    return
                }
                #if targetEnvironment(macCatalyst)
                let (stageState, stageRoot) = MacStageHD.prepare(macStage, rom: layout.rom, layers: &layers, temp: temp)
                macStageRoot = stageRoot
                if stageState != .disabled {
                    NSLog("PJDV Mac PV266 HD: %@", stageState.rawValue)
                    DispatchQueue.main.async { completion(.macStage(stageState)) }
                }
                #endif
                let overlay = layers.joined(separator: ":")
                if layers.isEmpty { unsetenv("DM_ROMFS_OVERLAY") }
                else { setenv("DM_ROMFS_OVERLAY", overlay, 1) }
                setenv("PJDV_SESSION_OVERLAY", overlay, 1)
                let save = try AutoPlaySession.saveDirectory(normal: normalSave, temp: temp, enabled: autoplay)
                if songTest {
                    let sandbox = temp.appendingPathComponent("AutoPlay", isDirectory: true)
                    guard save.path.withCString({ file in sandbox.path.withCString { base in pjdvBenchBegin(file, base) } }) == 1 else {
                        throw NSError(domain: "PJDV.Benchmark", code: Int(pjdvBenchError()),
                                      userInfo: [NSLocalizedDescriptionKey: benchFailureText(pjdvBenchError())])
                    }
                }
                AppLanguage.prepareSession()
                // Declare only this import's validated, physically complete
                // DLC set. Stale folders and unrelated content are not exposed.
                setenv("PJDV_DLC_INDEXES",layout.dlcContents.map{String($0.index)}.joined(separator:","),1)
                setenv("PJDV_UNLOCK_ALL","1",1)
                let renderingRoot = try GameRenderingAssets.root(layout)
                setenv("PJDV_RENDER_ROOT", renderingRoot.path, 1)
                resources = access
                let rom = layout.rom.path
                let dlc = layout.dlc.path
                guard let menuRoot = Bundle.main.url(forResource: "ExitMenu", withExtension: nil),
                      FileManager.default.fileExists(atPath: menuRoot.appendingPathComponent("manifest.json").path) else {
                    DispatchQueue.main.async { completion(.failed("Exit menu resources unavailable")) };return
                }
                // The exit menu is prepended by the native host. Feed the active
                // costume-name table through its one-slot merge before boot.
                let menuLayers = gameTextFontRoot != nil ? layers : modLayers
                let sessionMenu = try ModSessionUI.prepare(bundle:menuRoot,layers:menuLayers,temp:temp,language:AppLanguage.current)
                if sessionMenu != menuRoot { modMenuRoot = sessionMenu }
                setenv("PJDV_EXIT_MENU_ROOT", sessionMenu.path, 1)
                let started = rom.withCString { r in dlc.withCString { d in save.path.withCString { s in temp.path.withCString { t in
                    documents.appendingPathComponent("PJDV-runtime.log").path.withCString { log in bootGuest(r, d, s, t, log) }
                } } } }
                let event: LaunchEvent = started != 0 ? .started : .failed(currentStatus())
                DispatchQueue.main.async { completion(event) }
            } catch let issue as SongBenchmarkSave.Problem {
                DispatchQueue.main.async { completion(.failed(issue.playerMessage)) }
            } catch let error as NSError where error.domain == "PJDV.Benchmark" {
                DispatchQueue.main.async { completion(.failed(error.localizedDescription)) }
            } catch {
                DispatchQueue.main.async { completion(.failed(ModImportController.userMessage(error))) }
            }
        }
    }
}

@_silgen_name("pjdv_game_graphics_active")
func gameGraphicsActive() -> Int32
@_silgen_name("dm_nvn_frame_count")
func guestSubmittedFrames() -> UInt64
@_silgen_name("dm_pad_set")
private func setGuestPad(_ buttons: UInt64, _ lx: Int32, _ ly: Int32, _ rx: Int32, _ ry: Int32)
private struct NativeTouch { let id: UInt32; let x: Float; let y: Float }
@_silgen_name("dm_touch_set")
private func setGuestTouches(_ values: UnsafePointer<NativeTouch>?, _ count: Int32)
@_silgen_name("dm_touch_reset")
private func resetGuestTouches()
func publishGuestInput(_ frame: InputFrame, resetTouches: Bool = false) {
    if resetTouches { resetGuestTouches() }
    func axis(_ n: Float) -> Int32 { Int32((n * 32767).rounded()) }
    let pad = frame.pad
    setGuestPad(pad.buttons.rawValue, axis(pad.leftStick.x), axis(pad.leftStick.y), axis(pad.rightStick.x), axis(pad.rightStick.y))
    let values = frame.touches.map { NativeTouch(id: UInt32($0.id), x: $0.x, y: $0.y) }
    values.withUnsafeBufferPointer { setGuestTouches($0.baseAddress, Int32($0.count)) }
}
