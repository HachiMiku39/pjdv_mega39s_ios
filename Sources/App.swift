import UIKit
import MetalKit
import GameController
import AVFAudio
import Darwin
#if targetEnvironment(macCatalyst)
import UniformTypeIdentifiers
#endif

#if targetEnvironment(macCatalyst)
@objc(PJDVMacUpdates) private protocol MacUpdatesPlugin {
    @objc(startUpdaterWithInstallPermission:) static func startUpdater(withInstallPermission canInstall: @escaping () -> Bool) -> Bool
    @objc(checkForUpdates) static func checkForUpdates() -> Bool
}
@objc(PJDVMacHardware) private protocol MacHardwarePlugin { static func hardwareSnapshot() -> [String: NSNumber] }
@objc(PJDVMacDisplay) private protocol MacDisplayPlugin {
    static func displaySnapshot() -> [String: NSNumber]
    @objc(displaySnapshotForSystemFrame:) static func displaySnapshot(forSystemFrame frame: CGRect) -> [String: NSNumber]
    @objc(isGameForegroundForSystemFrame:) optional static func isGameForeground(forSystemFrame frame: CGRect) -> Bool
    static func configureLaunchWindow()
    static func windowSizePreset() -> String
    @objc(selectWindowSizePreset:) static func selectWindowSizePreset(_ preset: String)
}
private enum MacDisplay {
    static let plugin: MacDisplayPlugin.Type? = {
        guard let url = Bundle.main.builtInPlugInsURL?.appendingPathComponent("PJDVMacLifecycle.bundle"),
              let bundle = Bundle(url: url), bundle.load() else { return nil }
        return bundle.principalClass as? MacDisplayPlugin.Type
    }()
    static var snapshot: [String: NSNumber] { plugin?.displaySnapshot() ?? [:] }
    static func snapshot(for view: UIView) -> [String: NSNumber] {
        if #available(macCatalyst 16.0, *), let scene = view.window?.windowScene {
            let frame = scene.effectiveGeometry.systemFrame
            if !frame.isEmpty, !frame.isInfinite { return plugin?.displaySnapshot(forSystemFrame: frame) ?? [:] }
        }
        return snapshot
    }
}

@MainActor
enum MacWindowSizeMenu {
    static let changed = Notification.Name("PJDVWindowSizePresetDidChange")
    static var selected: String { MacDisplay.plugin?.windowSizePreset() ?? "1080p" }
    static func label(for preset: String) -> String {
        preset == "screen" ? L("匹配屏幕可用区域") : preset
    }
    static func make() -> UIMenu {
        let actions = ["720p", "1080p", "1440p", "screen", "2160p"].map { preset in
            UIAction(title: label(for: preset), state: preset == selected ? .on : .off) { _ in
                MacDisplay.plugin?.selectWindowSizePreset(preset)
                UIMenuSystem.main.setNeedsRebuild()
            }
        }
        return UIMenu(title: L("窗口尺寸"), children: actions)
    }
}

#endif
@MainActor
struct GameOutputDisplay {
    let panel: CGSize
    let maximumRefresh: Int
    let desktop: CGSize
    let scale: CGFloat
    @discardableResult
    func apply(_ requested: CGSize, to canvas: MTKView) -> CGSize {
        let size = GameDisplayPolicy.fitOutput(requested, within: panel)
        if canvas.drawableSize != size { canvas.drawableSize = size }
        // Gameplay pauses MTKView and acquires drawables directly from its layer.
        if let layer = canvas.layer as? CAMetalLayer, layer.drawableSize != size { layer.drawableSize = size }
        return size
    }
    static var changeNotification: Notification.Name {
        #if targetEnvironment(macCatalyst)
        return Notification.Name("PJDVHostDisplayDidChange")
        #else
        return UIScreen.modeDidChangeNotification
        #endif
    }

    init(for view: UIView) {
        let screen = view.window?.windowScene?.screen ?? UIScreen.main
        #if targetEnvironment(macCatalyst)
        let info = MacDisplay.snapshot(for: view)
        maximumRefresh = info["maximumRefresh"]?.intValue ?? screen.maximumFramesPerSecond
        panel = CGSize(width: info["physicalWidth"]?.doubleValue ?? 0, height: info["physicalHeight"]?.doubleValue ?? 0)
        desktop = CGSize(width: info["desktopWidth"]?.doubleValue ?? 0, height: info["desktopHeight"]?.doubleValue ?? 0)
        // Catalyst view coordinates can have a different scale from AppKit points.
        if let width = view.window?.bounds.width, width > 0, let pixels = info["contentWidth"], pixels.doubleValue > 0 {
            scale = CGFloat(pixels.doubleValue) / width
        } else { scale = screen.scale }
        #else
        maximumRefresh = screen.maximumFramesPerSecond
        panel = GameDisplayPolicy.orientedPanel(screen.nativeBounds.size, displayBounds: screen.bounds.size)
        desktop = panel
        scale = screen.scale
        #endif
    }
}

private enum HostHardware {
    static func sysctlString(_ name: String) -> String? {
        var n = 0
        guard sysctlbyname(name, nil, &n, nil, 0) == 0, n > 1, n < 1024 else { return nil }
        var bytes = [CChar](repeating: 0, count: n)
        guard sysctlbyname(name, &bytes, &n, nil, 0) == 0 else { return nil }
        return String(cString: bytes)
    }
    static let mac: [String: NSNumber] = {
        #if targetEnvironment(macCatalyst)
        guard let url = Bundle.main.builtInPlugInsURL?.appendingPathComponent("PJDVMacLifecycle.bundle"),
              let bundle = Bundle(url: url), bundle.load(), let plugin = bundle.principalClass as? MacHardwarePlugin.Type else { return [:] }
        return plugin.hardwareSnapshot()
        #else
        return [:]
        #endif
    }()
    static let soc: String = {
        if let brand = sysctlString("machdep.cpu.brand_string"), brand.contains("Apple") { return brand }
        let machine = sysctlString("hw.machine") ?? ""
        if ["iPad16,3", "iPad16,4", "iPad16,5", "iPad16,6"].contains(machine) { return "Apple M4" }
        if ["iPad13,4", "iPad13,5", "iPad13,6", "iPad13,7", "iPad13,8", "iPad13,9", "iPad13,10", "iPad13,11", "iPad13,16", "iPad13,17"].contains(machine) { return "Apple M1" }
        return MTLCreateSystemDefaultDevice()?.name ?? machine
    }()
    static let summary: String = {
        let machine = sysctlString("hw.machine") ?? ""
        let gpu: String
        if let cores = mac["gpuCores"], cores.intValue > 0 { gpu = "\(cores)" }
        // iPadOS has no public Metal API for core counts. Only exact, known
        // device identifiers use a documented specification fallback.
        // Apple M4 iPad Pro: https://support.apple.com/119892
        else if ["iPad16,3", "iPad16,4", "iPad16,5", "iPad16,6"].contains(machine) { gpu = "10 (spec)" }
        else if soc == "Apple M1", machine.hasPrefix("iPad13,") { gpu = "8 (spec)" }
        else { gpu = L("系统未提供") }
        return "SoC: \(soc)\nCPU: \(ProcessInfo.processInfo.processorCount) cores · GPU: \(gpu) cores\nRAM total: \(String(format: "%.1f GiB", Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824))"
    }()
}

@_silgen_name("pjdv_set_native_fps") private func setNativeFPS(_ value: Int32)
@_silgen_name("pjdv_native_fps_target") private func nativeFPS() -> Int32

#if targetEnvironment(macCatalyst)
@_silgen_name("pjdv_mac_configure_scene")
private func macConfigureScene(_ height: Int32, _ algorithm: Int32)
@_silgen_name("pjdv_mac_scene_status")
private func macSceneStatus() -> Int32
#endif
@_silgen_name("pjdv_set_upscale_mode")
private func setUpscaleMode(_ mode: Int32)
@_silgen_name("pjdv_metalfx_supported")
private func metalFXSupported(_ device: UnsafeMutableRawPointer) -> Int32
@_silgen_name("pjdv_upscale_status")
private func upscaleStatus() -> Int32
@_silgen_name("pjdv_set_rt_stage_mode")
private func setRTStageMode(_ mode: Int32)
@_silgen_name("pjdv_rt_stage_mode")
private func rtStageMode() -> Int32
@_silgen_name("pjdv_rt_stage_status")
private func rtStageStatus() -> Int32
@_silgen_name("pjdv_rt_stage_supported")
private func rtStageSupported(_ device: UnsafeMutableRawPointer) -> Int32

@_silgen_name("pjdv_set_hdr_mode") private func setHDRMode(_ mode: Int32, _ headroom: Float)
@_silgen_name("pjdv_hdr_status") private func hdrStatus() -> Int32

@_silgen_name("pjdv_set_game_frame_generation") private func setGameFG(_ mode: Int32)
@_silgen_name("pjdv_has_note_ui_backend") private func hasNoteUIBackend() -> Int32
@_silgen_name("pjdv_request_note_ui") private func requestNoteUI(_ enabled: Int32)
@_silgen_name("pjdv_guest_rhythm_playback") private func guestRhythmPlayback() -> Int32
@_silgen_name("pjdv_game_frame_generation_mode") private func gameFGMode() -> Int32

// GPU family is separate from operating-system and feature availability.
private enum DeviceGraphicsProfile {
    static let policy: GameHardwarePolicy = {
        let detected: Int
        #if targetEnvironment(simulator)
        detected = 9 // Simulator reports a synthetic GPU; never a hardware qualification.
        #else
        let d = MTLCreateSystemDefaultDevice()
        detected = d?.supportsFamily(.apple9) == true ? 9 : d?.supportsFamily(.apple8) == true ? 8 : d?.supportsFamily(.apple7) == true ? 7 : 0
        #endif
        let cap = ProcessInfo.processInfo.environment["PJDV_GPU_FAMILY_CAP"].flatMap(Int.init)
        return GameHardwarePolicy(family: GameHardwarePolicy.cappedFamily(detected: detected, requested: cap))
    }()
}

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    #if targetEnvironment(macCatalyst)
    override func buildMenu(with builder: UIMenuBuilder) {
        super.buildMenu(with: builder)
        if builder.system == .main {
            builder.insertChild(MacWindowSizeMenu.make(), atStartOfMenu: .window)
        }
    }
    static func main() {
        // AppKit can finish restoring windows before UIKit calls its delegate.
        MacDisplay.plugin?.configureLaunchWindow()
        UIApplicationMain(CommandLine.argc, CommandLine.unsafeArgv, nil, NSStringFromClass(AppDelegate.self))
    }
    #endif
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        window?.rootViewController?.supportedInterfaceOrientations ?? .landscape
    }

    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: "Main", sessionRole: session.role)
        configuration.delegateClass = SceneDelegate.self
        return configuration
    }
}

@MainActor
enum DisplayActivity {
    private static var owners = Set<ObjectIdentifier>()

    static func keepAwake(_ active: Bool, for owner: AnyObject) {
        let id = ObjectIdentifier(owner)
        if active { owners.insert(id) } else { owners.remove(id) }
        UIApplication.shared.isIdleTimerDisabled = !owners.isEmpty
    }
}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
               options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: scene)
        if !LabController.restoreDetachedGame(in: window) {
            window.rootViewController = HostLaunchController()
        }
        self.window = window
        window.makeKeyAndVisible()
        #if !targetEnvironment(macCatalyst)
        if #available(iOS 16.0, *) {
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: .landscape)) { error in
                NSLog("PJDV M39 landscape request: %@", error.localizedDescription)
            }
        }
        #endif
    }
    func sceneDidBecomeActive(_ scene: UIScene) {
        if let game = window?.rootViewController as? LabController {
            DisplayActivity.keepAwake(true, for: game)
        }
    }

    func sceneWillResignActive(_ scene: UIScene) {
        if let game = window?.rootViewController as? LabController {
            requestNoteUI(0)
            DisplayActivity.keepAwake(false, for: game)
        }
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        guard let window, let game = window.rootViewController as? LabController else { return }
        game.detach(from: window)
    }

    func windowScene(_ windowScene: UIWindowScene, didUpdate previousCoordinateSpace: UICoordinateSpace,
                     interfaceOrientation previousInterfaceOrientation: UIInterfaceOrientation, traitCollection previousTraitCollection: UITraitCollection) {
        window?.rootViewController?.viewIfLoaded?.setNeedsLayout()
    }
    @available(iOS 26.0, macCatalyst 26.0, *)
    func windowScene(_ windowScene: UIWindowScene, didUpdateEffectiveGeometry previousEffectiveGeometry: UIWindowScene.Geometry) {
        window?.rootViewController?.viewIfLoaded?.setNeedsLayout()
    }
}

final class LabController: UIViewController {
    fileprivate static let sessions = GameSessionOwnership<LabController>()
    private weak var sessionWindow: UIWindow?

    fileprivate static func restoreDetachedGame(in window: UIWindow) -> Bool {
        guard let game = sessions.current, game.sessionWindow == nil else { return false }
        game.attach(to: window)
        return true
    }

    fileprivate func attach(to window: UIWindow) {
        sessionWindow = window
        window.rootViewController = self
        DisplayActivity.keepAwake(window.windowScene?.activationState == .foregroundActive, for: self)
    }

    fileprivate func detach(from window: UIWindow) {
        guard sessionWindow === window else { return }
        DisplayActivity.keepAwake(false, for: self)
        input.clear()
        heldKeyboardKeys.removeAll()
        virtualPad?.releaseButtons()
        metalView?.resetTouchTracking()
        if exitAlertVisible {
            dismiss(animated: false)
            exitAlertVisible = false
        }
        window.rootViewController = nil
        sessionWindow = nil
    }

    fileprivate func activateWindow() {
        guard let session = sessionWindow?.windowScene?.session else { return }
        UIApplication.shared.requestSceneSessionActivation(session, userActivity: nil, options: nil, errorHandler: nil)
    }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { duoPose == .tabletop ? .portrait : .landscape }
    override var shouldAutorotate: Bool { true }

    private let status = UILabel()
    private let input = InputStore()
    private let inputSink = OrderedInputSink { frame, reset in publishGuestInput(frame, resetTouches: reset) }
    private var controllers: ControllerBridge?
    private var virtualPad: VirtualPad?
    private var duoPose = GameDisplayPolicy.DuoPose.ordinary
    private var isPhone: Bool { UIDevice.current.userInterfaceIdiom == .phone }
    private var isMac: Bool {
        #if targetEnvironment(macCatalyst)
        return true
        #else
        return false
        #endif
    }
    private var renderer: LabRenderer?
    private var metalView: TouchMetalView?
    private var lastUpdate = 0.0
    private var sessionTimer: Timer?
    private var sessionHasStarted = false
    private var exitAlertVisible = false
    private var pendingExitError: Int32 = 0
    private var backgroundObserver: NSObjectProtocol?
    private var displayObserver: NSObjectProtocol?
    private var chartDisplayHz = 0
    private var chartMenuLowPower = false
    private var menuPanel: CGSize?
    private var limitedOutput: CGSize?
    private let performance = PerformanceWindow(frame: .zero)
    private let padToggle = UIButton(type: .system)
    private let outputToggle = UIButton(type: .system)
    private let autoplayBadge = UILabel()
    private let graphicsPreferences = GameGraphicsPreferences(defaults: .standard, conservative: DeviceGraphicsProfile.policy.conservative)
    private var requestedInterpolation: Int32 = 0
    private var appliedInterpolation: Int32 = 0
    private var rhythmPlayback: Int32 = 0
    var songTest = false
    private var songTestStarted: (seconds: Double, frame: UInt64)?
    private var songTestExitRequested = false
    private var songTestFinished = false
    private var songTestInterrupted = false
    private var songTestPeakThermal = 0
    private var songTestBackground: NSObjectProtocol?
    var songTestTier: InternalSceneResolution.Mode?
    private var songTestConfig: SongBenchmarkConfiguration?
    private var sessionStyle = GameVisualStyle.original
    private var songTestConfigChanged = false
    #if targetEnvironment(macCatalyst)
    private var macHDActive = false
    #endif
    private var songTestCancelled = false
    private var songTestEnhanced = false
    private var songTestAttempt: SongBenchmarkAttempt?
    private var sceneMode: InternalSceneResolution.Mode = .hd
    private var spatialEnabled: Bool { supportsMetalFX && graphicsPreferences.metalFX }
    private var hdrEnabled = ProcessInfo.processInfo.environment["PJDV_GAME_HDR"] == "1" || UserDefaults.standard.bool(forKey: "gameHDREnabled")
    private var supportsHDR: Bool {
        #if targetEnvironment(simulator)
        return false
        #else
        guard DeviceGraphicsProfile.policy.allowsHDR else { return false }
        if #available(iOS 16.0, macCatalyst 16.0, *) {
            return (view.window?.screen ?? UIScreen.main).potentialEDRHeadroom > 1
        }
        return false
        #endif
    }
    private var currentEDRHeadroom: Float {
        if #available(iOS 16.0, macCatalyst 16.0, *) {
            return Float((view.window?.screen ?? UIScreen.main).currentEDRHeadroom)
        }
        return 1
    }
    private var supportsGame120: Bool {
        #if targetEnvironment(simulator)
        return false
        #else
        // Never promote a 60 Hz external display using a cached built-in panel.
        let hz = menuPanel == nil ? GameOutputDisplay(for: view).maximumRefresh : chartDisplayHz
        return GameFrameGenerationPolicy.permits120(hardware: DeviceGraphicsProfile.policy, phone: isPhone,
            maximumRefresh: hz,
            lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled)
        #endif
    }
    private var supportsMetalFX = false
    private var supportsRTStage = false
    private var connectedControllers = 0
    private var virtualEnabled = UserDefaults.standard.object(forKey: "virtualPadEnabled") as? Bool ?? true
    private var guestStatus = "Guest image mapping pending"
    private var debugVisible = UserDefaults.standard.object(forKey: "debugInfoVisible") as? Bool ?? true
    private var performanceVisible = UserDefaults.standard.object(forKey: "performanceVisible") as? Bool ?? true
    private var supportsNative120: Bool {
        #if targetEnvironment(macCatalyst)
        return supportsGame120 && GameFrameGenerationPolicy.native120ModelAllowed(soc: HostHardware.soc, mac: true)
        #else
        return false
        #endif
    }

    // The same fixed keyboard layout works on iPad hardware, Catalyst and Simulator.
    private var keyboardGeneration: [String: Int] = [:]
    private var heldKeyboardKeys = Set<String>()
    override var canBecomeFirstResponder: Bool { true }
    #if !targetEnvironment(macCatalyst)
    // This responder handles game controls, never text entry. UIKit may restore
    // it after a context menu closes; use a zero-height custom input view so
    // restoring hardware-keyboard focus cannot summon the software keyboard.
    private lazy var hardwareKeyboardInputView: UIView = UIView(frame: .zero)
    override var inputView: UIView? { hardwareKeyboardInputView }
    #endif
    private var keyboardDeleteToken: String {
        if #available(iOS 15.0, macCatalyst 15.0, *) { return UIKeyCommand.inputDelete }
        return "\u{7f}"
    }
    override var keyCommands: [UIKeyCommand]? {
        ["\r", "\u{8}", "\u{7f}", keyboardDeleteToken, " ", "a", "w", "s", "d", "q", "e", "p", "m", "i", "k", "j", "l", UIKeyCommand.inputUpArrow, UIKeyCommand.inputDownArrow,
         UIKeyCommand.inputLeftArrow, UIKeyCommand.inputRightArrow].map {
            UIKeyCommand(input: $0, modifierFlags: [], action: #selector(simulatorKey(_:)))
        }
    }
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        becomeFirstResponder()
    }
    private func keyboardButton(_ key: String) -> PadButtons? {
        // UIKit arrow tokens are case-sensitive identifiers, not letters.
        switch key {
        case UIKeyCommand.inputUpArrow: return .up
        case UIKeyCommand.inputDownArrow: return .down
        case UIKeyCommand.inputLeftArrow: return .left
        case UIKeyCommand.inputRightArrow: return .right
        default: break
        }
        switch key.lowercased() {
        case "d": return .a // Xbox B: east face button.
        case "s": return .b       // Xbox A: south face button.
        case "w": return .x       // Xbox Y: north face button.
        case "a": return .y       // Xbox X: west face button.
        case " ": return [.x, .y, .a, .b] // One chord source; release preserves separately held face keys.
        case "q": return .l
        case "e": return .r
        case "i": return .up
        case "k": return .down
        case "j": return .left
        case "l": return .right
        case "p", "\u{8}", "\u{7f}", keyboardDeleteToken: return .plus
        case "m", "\r", "\n": return .minus
        default: return nil
        }
    }
    @objc private func simulatorKey(_ command: UIKeyCommand) {
        guard let key = command.input, let button = keyboardButton(key), !heldKeyboardKeys.contains(key) else { return }
        let generation = (keyboardGeneration[key] ?? 0) + 1
        keyboardGeneration[key] = generation
        var state = PadState(); state.buttons = button
        input.update(source: "simulator-keyboard-" + key, state: state)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            guard let self, self.keyboardGeneration[key] == generation, !self.heldKeyboardKeys.contains(key) else { return }
            self.input.remove(source: "simulator-keyboard-" + key)
        }
    }
    private func keyboardKey(_ press: UIPress) -> String? {
        guard let key = press.key else { return nil }
        switch key.keyCode {
        // Physical QWERTY positions keep Chinese IMEs and Caps Lock from
        // changing the bindings. ZL/ZR and both sticks have no keyboard binding.
        case .keyboardA: return "a"
        case .keyboardW: return "w"
        case .keyboardS: return "s"
        case .keyboardD: return "d"
        case .keyboardQ: return "q"
        case .keyboardE: return "e"
        case .keyboardP: return "p"
        case .keyboardM: return "m"
        case .keyboardI: return "i"
        case .keyboardK: return "k"
        case .keyboardJ: return "j"
        case .keyboardL: return "l"
        case .keyboardSpacebar: return " "
        case .keyboardDeleteOrBackspace, .keyboardDeleteForward: return "\u{8}"
        case .keyboardReturnOrEnter, .keypadEnter: return "\r"
        case .keyboardUpArrow: return UIKeyCommand.inputUpArrow
        case .keyboardDownArrow: return UIKeyCommand.inputDownArrow
        case .keyboardLeftArrow: return UIKeyCommand.inputLeftArrow
        case .keyboardRightArrow: return UIKeyCommand.inputRightArrow
        default: return key.charactersIgnoringModifiers.lowercased()
        }
    }
    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        var unhandled = Set<UIPress>()
        for press in presses {
            if let modifiers = press.key?.modifierFlags,
               !modifiers.intersection([.command, .control, .alternate]).isEmpty {
                unhandled.insert(press); continue
            }
            guard let key = keyboardKey(press), let button = keyboardButton(key) else { unhandled.insert(press); continue }
            heldKeyboardKeys.insert(key)
            keyboardGeneration[key] = (keyboardGeneration[key] ?? 0) + 1
            var state = PadState(); state.buttons = button
            input.update(source: "simulator-keyboard-" + key, state: state)
        }
        if !unhandled.isEmpty { super.pressesBegan(unhandled, with: event) }
    }
    private func releaseKeyboardPresses(_ presses: Set<UIPress>) -> Set<UIPress> {
        var unhandled = Set<UIPress>()
        for press in presses {
            guard let key = keyboardKey(press), keyboardButton(key) != nil else { unhandled.insert(press); continue }
            heldKeyboardKeys.remove(key)
            keyboardGeneration[key] = (keyboardGeneration[key] ?? 0) + 1
            input.remove(source: "simulator-keyboard-" + key)
        }
        return unhandled
    }
    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        let unhandled = releaseKeyboardPresses(presses)
        if !unhandled.isEmpty { super.pressesEnded(unhandled, with: event) }
    }
    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        let unhandled = releaseKeyboardPresses(presses)
        if !unhandled.isEmpty { super.pressesCancelled(unhandled, with: event) }
    }
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        backgroundObserver = NotificationCenter.default.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.input.clear()
            self?.metalView?.resetTouchTracking()
            self?.virtualPad?.releaseButtons()
            self?.heldKeyboardKeys.removeAll()
        }
        guard let device = MTLCreateSystemDefaultDevice() else {
            DispatchQueue.main.async { [weak self] in self?.closeSession(message: "Metal device unavailable", saved: false) }
            return
        }
        #if !targetEnvironment(simulator)
        guard DeviceGraphicsProfile.policy.supported else {
            let message = "需要 Apple GPU family 7 或更新设备\niPhone A14 起；iPad／Mac M1 同代 GPU 起\n当前设备：\(device.name)"
            DispatchQueue.main.async { [weak self] in self?.closeSession(message: message, saved: false) }
            return
        }
        #endif
        let quality = GameRenderProfile.prepareSession(for: sessionWindow ?? view, testTier: songTest ? songTestTier : nil)
        sessionStyle = .selected()
        songTestEnhanced = quality.enhanceSongs
        if songTest { requestNoteUI(0) }
        selectInterpolation(0)
        setNativeFPS(60)
        supportsMetalFX = metalFXSupported(Unmanaged.passUnretained(device as AnyObject).toOpaque()) != 0
        sceneMode = quality.sceneMode
        let testMode = ProcessInfo.processInfo.environment["PJDV_GAME_FG"]
        let launchFG = GameFrameGenerationPolicy.launchMode(testMode ?? String(graphicsPreferences.interpolation), permits120: supportsGame120)
        if !songTest && launchFG != 0 { hdrEnabled = false; selectInterpolation(launchFG) }
        NSLog("PJDV MetalFX available=%d", supportsMetalFX ? 1 : 0)
        supportsRTStage = DeviceGraphicsProfile.policy.allowsRayTracing && rtStageSupported(Unmanaged.passUnretained(device as AnyObject).toOpaque()) != 0
        let rtEnabled = ProcessInfo.processInfo.environment["PJDV_RT_STAGE"] == "1" || UserDefaults.standard.bool(forKey: "rtStageShadowEnabled")
        setRTStageMode(supportsRTStage && rtEnabled ? 1 : 0)
        input.onChange = { [weak input, inputSink] in if let input { inputSink.publish(input.snapshot()) } }
        let canvas = TouchMetalView(device: device, input: input)
        canvas.autoResizeDrawable = false
        updateDrawable(canvas, display: GameOutputDisplay(for: canvas))
        controllers = ControllerBridge(input: input) { [weak self] count in
            self?.connectedControllers = count
            self?.updatePadVisibility()
        }
        canvas.preferredFramesPerSecond = 60
        canvas.colorPixelFormat = .bgra8Unorm
        canvas.clearColor = MTLClearColorMake(0.025, 0.04, 0.07, 1)
        view.addSubview(canvas)
        metalView = canvas
        #if !targetEnvironment(macCatalyst)
        if #available(iOS 27.1, *) {
            view.addInteraction(UIHingeInteraction { [weak self] _, update in
                guard let self, self.isPhone else { return }
                let next: GameDisplayPolicy.DuoPose
                switch update.hinge?.status {
                case .closed: next = .folded
                case .partiallyOpen: next = .tabletop
                case .fullyOpen: next = .expanded
                default: next = .ordinary
                }
                guard next != self.duoPose else { return }
                self.input.clear(); self.virtualPad?.releaseButtons(); self.duoPose = next
                self.setNeedsUpdateOfSupportedInterfaceOrientations()
                self.view.window?.windowScene?.requestGeometryUpdate(.iOS(interfaceOrientations: next == .tabletop ? .portrait : .landscape))
                self.view.setNeedsLayout()
                NSLog("PJDV Duo pose=%@", next.rawValue)
            })
        }
        #endif
        attachGuestMetalLayer(Unmanaged.passUnretained(canvas.layer).toOpaque())
        do {
            renderer = try LabRenderer(device: device, view: canvas)
            renderer?.onFrame = { [weak self] frames, elapsed in
                guard let self, elapsed - self.lastUpdate >= 1 else { return }
                self.lastUpdate = elapsed
                self.updateOutputLabel()
                guard self.debugVisible else { return }
                #if targetEnvironment(simulator)
                let platform = "Simulator — performance requires a physical device"
                #else
                #if targetEnvironment(macCatalyst)
                let platform = "macOS · Apple GPU family \(DeviceGraphicsProfile.policy.family)"
                #else
                let platform = "\(self.isPhone ? "iOS" : "iPadOS") \(UIDevice.current.systemVersion) · Apple GPU family \(DeviceGraphicsProfile.policy.family)"
                #endif
                #endif
                let frame = self.input.snapshot()
                self.status.text = "PJDV M39 • Metal host\n\(platform)\n\(HostHardware.summary)\nDrawable: \(Int(canvas.drawableSize.width)) × \(Int(canvas.drawableSize.height))\nFrames submitted: \(frames) • Controllers: \(GCController.controllers().count)\nButtons: \(String(frame.pad.buttons.rawValue, radix: 16)) • Touches: \(frame.touches.count)\n\(GuestRuntime.currentStatus())"
            }
            canvas.delegate = renderer
            status.text = "Metal host initializing…"
        } catch {
            status.text = "Metal initialization failed: \(error.localizedDescription)"
        }
        showStatus()
        status.isHidden = !debugVisible
        let pad = VirtualPad(input: input)
        view.addSubview(pad)
        virtualPad = pad
        padToggle.accessibilityIdentifier = "controls.virtualPadToggle"
        padToggle.setTitleColor(.white, for: .normal)
        padToggle.backgroundColor = UIColor.black.withAlphaComponent(0.65)
        padToggle.layer.cornerRadius = 12
        padToggle.addTarget(self, action: #selector(toggleVirtualPad), for: .touchUpInside)
        view.addSubview(padToggle)
        if songTest {
            songTestBackground = NotificationCenter.default.addObserver(forName: UIScene.willDeactivateNotification,
                object: nil, queue: .main) { [weak self] note in
                    guard let self, self.songTestStarted != nil,
                          let scene = note.object as? UIWindowScene, scene === self.viewIfLoaded?.window?.windowScene else { return }
                    self.songTestInterrupted = true
                }
        }
        outputToggle.accessibilityIdentifier = "display.outputResolution"
        outputToggle.setTitleColor(.white, for: .normal)
        outputToggle.backgroundColor = UIColor.black.withAlphaComponent(0.65)
        outputToggle.layer.cornerRadius = 12
        outputToggle.showsMenuAsPrimaryAction = true
        view.addSubview(outputToggle)
        applyOutputMode()
        displayObserver = NotificationCenter.default.addObserver(forName: GameOutputDisplay.changeNotification, object: nil, queue: .main) { [weak self] _ in self?.view.setNeedsLayout() }
        view.addSubview(performance)
        performance.isHidden = !performanceVisible
        autoplayBadge.text = L("AutoPlay 测试 · 不记录成绩")
        autoplayBadge.font = .boldSystemFont(ofSize: 12); autoplayBadge.textColor = .systemOrange
        autoplayBadge.textAlignment = .center; autoplayBadge.backgroundColor = UIColor.black.withAlphaComponent(0.7)
        autoplayBadge.isUserInteractionEnabled = false; autoplayBadge.isHidden = !songTest && !AutoPlaySession.enabled
        autoplayBadge.accessibilityIdentifier = "autoplay.testIndicator"; view.addSubview(autoplayBadge)
        updatePadVisibility()
        AppLanguage.prepareSession()
        GuestRuntime.validateMapping(enhanceSongs: quality.enhanceSongs, unlockPVRate: quality.unlockPVRate,
                                     internal1080: quality.internal1080,
                                     visualStyle: sessionStyle, songTest: songTest) { [weak self] event in
            guard let self, Self.sessions.current === self else { return }
            switch event {
            case .status(let message): self.guestStatus = message
            case .started: self.sessionHasStarted = true
            #if targetEnvironment(macCatalyst)
            case .macStage(let stage):
                self.macHDActive = stage == .active
                if stage != .active { self.sessionStyle = .pc }
                if let canvas = self.metalView { self.refreshOutputMenu(display: GameOutputDisplay(for: canvas)) }
                if stage == .unavailable || stage == .baseMismatch {
                    self.guestStatus = SessionText.pick("高清舞台不可用，已回退原版","高畫質舞台無法使用，已回復原版",
                        "HD stage unavailable. Using the original stage.", "HD ステージを使用できないため通常版で再生します。", "기본 스테이지 사용 중")
                }
            #endif
            case .failed(let message):
                self.guestStatus = message
                if guestSessionPhase() == 0 { self.closeSession(message: message, saved: false) }
            }
        }
        let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in self?.pollSession() }
        sessionTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let safe = view.bounds.inset(by: view.safeAreaInsets)
        let layout = GameDisplayPolicy.layout(bounds: view.bounds, safe: safe, phone: isPhone, pose: duoPose)
        metalView?.frame = layout.game
        virtualPad?.layoutProfile = isPhone ? (duoPose == .ordinary ? "phone" : "duo." + duoPose.rawValue) : "tablet"
        virtualPad?.frame = layout.pad
        let controls = layout.controls
        let padToggleWidth = min(controls.width - 16, isPhone ? 250.0 : 330.0)
        padToggle.frame = CGRect(x: controls.midX - padToggleWidth / 2, y: controls.minY + 6, width: padToggleWidth, height: 30)
        outputToggle.frame = CGRect(x: controls.midX - 126, y: controls.minY + 38, width: 252, height: 30)
        autoplayBadge.frame = CGRect(x: controls.maxX - 230, y: controls.minY + 6, width: 220, height: 24)
        padToggle.titleLabel?.font = .systemFont(ofSize: isPhone ? 12 : 16)
        padToggle.titleLabel?.adjustsFontSizeToFitWidth = true
        padToggle.titleLabel?.minimumScaleFactor = 0.7
        outputToggle.titleLabel?.adjustsFontSizeToFitWidth = true
        outputToggle.titleLabel?.minimumScaleFactor = 0.55
        outputToggle.titleLabel?.font = .systemFont(ofSize: isPhone ? 12 : 16)
        status.isHidden = !debugVisible
        if let canvas = metalView {
            let display = GameOutputDisplay(for: canvas)
            if menuPanel != display.panel || chartDisplayHz != display.maximumRefresh { applyOutputMode() }
            else { updateDrawable(canvas, display: display) }
        }
        performance.place(in: layout.metrics, controlsExpanded: !(virtualPad?.isHidden ?? true) && duoPose != .tabletop, compact: isPhone)
    }

    deinit {
        sessionTimer?.invalidate()
        if let observer = backgroundObserver { NotificationCenter.default.removeObserver(observer) }
        if let observer = displayObserver { NotificationCenter.default.removeObserver(observer) }
        if let observer = songTestBackground { NotificationCenter.default.removeObserver(observer) }
    }

    private func pollSession() {
        let lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        if lowPower != chartMenuLowPower { applyOutputMode() }
        refreshInterpolation()
        if songTest { pollSongTest() }
        if !songTest && hasNoteUIBackend() != 0 && graphicsPreferences.highRefreshChart {
            let enabled = GameFrameGenerationPolicy.permitsHighRefreshChart(maximumRefresh: chartDisplayHz,
                lowPower: lowPower) &&
                view.window?.windowScene?.activationState == .foregroundActive && nativeFPS() == 60 &&
                gameFGMode() == 0 && !hdrEnabled && guestRhythmPlayback() == 1
            requestNoteUI(enabled ? 1 : 0)
        }
        renderer?.updateGuestHUD()
        let phase = guestSessionPhase()
        let error = guestExitError()
        if error != 0 { pendingExitError = error }
        if guestExitPrompt() != 0, viewIfLoaded?.window != nil, !exitAlertVisible, presentedViewController == nil {
            exitAlertVisible = true
            input.clear()
            let alert = UIAlertController(title: SessionText.exit, message: SessionText.confirm, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: SessionText.cancel, style: .cancel) { [weak self] _ in
                self?.input.clear(); self?.exitAlertVisible = false; answerGuestExit(0)
            })
            alert.addAction(UIAlertAction(title: SessionText.exit, style: .destructive) { [weak self] _ in
                self?.input.clear(); self?.exitAlertVisible = false; answerGuestExit(1)
            })
            alert.preferredAction = alert.actions.first
            present(alert, animated: true)
        }
        if phase == 4 || phase == 5 {
            view.isUserInteractionEnabled = false
            status.text = SessionText.saving
        } else if phase == 2 {
            view.isUserInteractionEnabled = true
        }
        if pendingExitError != 0, !songTest || phase == 2 || phase == 6,
           viewIfLoaded?.window != nil, !exitAlertVisible, presentedViewController == nil {
            let error = pendingExitError; pendingExitError = 0
            let retryBenchmarkExit = songTest && phase == 2
            let message = phase == 6 ? SessionText.stopFailed :
                (retryBenchmarkExit ? SessionText.benchmarkExitFailed : SessionText.saveFailed)
            let alert = UIAlertController(title: SessionText.exitFailed,
                message: message + " (\(error))", preferredStyle: .alert)
            if retryBenchmarkExit {
                alert.addAction(UIAlertAction(title: SessionText.retryExit, style: .default) { [weak self] _ in
                    self?.songTestExitRequested = false
                })
            } else {
                alert.addAction(UIAlertAction(title: SessionText.ok, style: .default))
            }
            present(alert, animated: true)
        }
        guard phase == 0, sessionHasStarted else { return }
        closeSession(message: SessionText.saved, saved: true)
    }

    private func closeSession(message: String, saved: Bool) {
        guard Self.sessions.finish(self, cleanup: {
            requestNoteUI(0)
            DisplayActivity.keepAwake(false, for: self)
            sessionTimer?.invalidate(); sessionTimer = nil
            input.clear(); virtualPad?.releaseButtons(); controllers = nil
            metalView?.isPaused = true; metalView?.delegate = nil; renderer = nil
            attachGuestMetalLayer(nil)
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            GuestRuntime.releaseResourceAccess()
        }) else { return }
        #if targetEnvironment(macCatalyst)
        if !songTest, saved, MacHostTermination.terminate() { return }
        #endif
        if songTest {
            let error = pjdvBenchError()
            if songTestAttempt == nil {
                songTestAttempt = SongBenchmarkAttempt(date: Date(), outcome: songTestCancelled ? .cancelled : .failed,
                    config: songTestConfig, result: nil, errorCode: error == 0 ? nil : error, detail: message)
            }
            songTestAttempt?.save()
            pjdvBenchReset()
            _ = PerformanceMonitor.shared.frames.finishSongTest()
        }
        sessionWindow?.rootViewController = HostLaunchController(message: songTest ? "" : message, benchmark: songTestAttempt)
        sessionWindow = nil
    }

    private func sampleSongConfiguration() -> SongBenchmarkConfiguration {
        let size = metalView?.drawableSize ?? .zero
        var configuration = SongBenchmarkConfiguration(resolution: sceneMode.rawValue, width: Int(size.width), height: Int(size.height),
            metalFX: spatialEnabled, hdr: hdrEnabled && supportsHDR, rayTracing: rtStageMode() != 0,
            enhanced: songTestEnhanced, lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled,
            maximumRefresh: chartDisplayHz, pcMaterials: sessionStyle.material == .pc)
        #if targetEnvironment(macCatalyst)
        configuration.macStageHD = macHDActive
        #endif
        return configuration
    }

    private var songTestForeground: Bool {
        guard let window = viewIfLoaded?.window, !window.isHidden,
              let scene = window.windowScene, scene.activationState == .foregroundActive else { return false }
        #if targetEnvironment(macCatalyst)
        var frame = CGRect.zero
        if #available(macCatalyst 16.0, *) { frame = scene.effectiveGeometry.systemFrame }
        return MacDisplay.plugin?.isGameForeground?(forSystemFrame: frame) == true
        #else
        return true
        #endif
    }

    private func pollSongTest() {
        if songTestCancelled { pjdvBenchCancel() }
        let phase = pjdvBenchPhase()
        if phase == 4 {
            if !songTestForeground { songTestInterrupted = true }
            let config = sampleSongConfiguration()
            songTestPeakThermal = max(songTestPeakThermal, ProcessInfo.processInfo.thermalState.rawValue)
            if let current = songTestConfig, songTestStarted != nil, config != current { songTestConfigChanged = true }
            if songTestStarted == nil {
                songTestConfig = config
                songTestStarted = (CACurrentMediaTime(), guestSubmittedFrames())
                PerformanceMonitor.shared.frames.startSongTest()
            }
            return
        }
        guard phase == 5 || phase == 6 || phase == 7 else { return }
        if !songTestFinished {
            songTestFinished = true
            let end = CACurrentMediaTime()
            let times = PerformanceMonitor.shared.frames.finishSongTest()
            let frame = guestSubmittedFrames()
            let config = songTestConfig ?? sampleSongConfiguration()
            var result: SongBenchmarkResult?
            if phase == 5, let start = songTestStarted, frame >= start.frame {
                #if targetEnvironment(simulator)
                let isSimulator = true
                #else
                let isSimulator = false
                #endif
                result = SongBenchmarkResult.evaluate(timestamps: times, sourceFrames: frame-start.frame,
                    duration: end-start.seconds, resolution: config.resolution,
                    difficulty: Int(pjdvBenchChart()), hottest: max(songTestPeakThermal, ProcessInfo.processInfo.thermalState.rawValue),
                    uninterrupted: !songTestInterrupted && songTestForeground, configurationChanged: songTestConfigChanged || config != sampleSongConfiguration(),
                    simulator: isSimulator, maximumRefresh: config.maximumRefresh, sampleStart: start.seconds)
            }
            let outcome: SongBenchmarkAttempt.Outcome
            switch phase {
            case 5: outcome = result == nil ? .insufficient : .completed
            case 6: outcome = .cancelled
            default: outcome = .failed
            }
            songTestAttempt = SongBenchmarkAttempt(date: Date(), outcome: outcome, config: config,
                result: result, errorCode: phase == 7 ? pjdvBenchError() : nil, detail: nil)
        }
        // A failed worker start (-1) also waits for an explicit retry.
        if !songTestExitRequested { songTestExitRequested = pjdvBenchExit() != 0 }
    }

    private func showStatus() {
        status.numberOfLines = 0
        status.textColor = .white
        status.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        status.backgroundColor = UIColor.black.withAlphaComponent(0.65)
        status.translatesAutoresizingMaskIntoConstraints = false
        status.accessibilityIdentifier = "lab.status"
        view.addSubview(status)
        NSLayoutConstraint.activate([
            status.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 16),
            status.trailingAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -16),
            status.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16)
        ])
    }

    private func updatePadVisibility() {
        let show = GameDisplayPolicy.showVirtualPad(enabled: virtualEnabled, controllerCount: connectedControllers)
        if !show { virtualPad?.releaseButtons() }
        virtualPad?.isHidden = !show
        view.setNeedsLayout()
        let state = virtualEnabled ? L("开") : L("关")
        padToggle.setTitle(connectedControllers > 0 ? LF("虚拟手柄：%@ · 已自动隐藏", state) : LF("虚拟手柄：%@", state), for: .normal)
        padToggle.accessibilityValue = connectedControllers > 0 ? L("已连接手柄；触屏可用") : L("触屏可用")
    }

    @objc private func toggleVirtualPad() {
        virtualEnabled.toggle()
        UserDefaults.standard.set(virtualEnabled, forKey: "virtualPadEnabled")
        updatePadVisibility()
    }

    #if targetEnvironment(macCatalyst)
    private func permitsUHD(on panel: CGSize) -> Bool {
        GameDisplayPolicy.allowsMacUHD(panel: panel, internalHeight: sceneMode.rawValue,
            supportedFX: supportsMetalFX && !graphicsPreferences.conservative,
            lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled,
            hdr: hdrEnabled && supportsHDR, benchmark: songTest)
    }
    #endif

    private func outputSize(on panel: CGSize) -> CGSize {
        #if targetEnvironment(macCatalyst)
        if graphicsPreferences.macUHD && spatialEnabled && permitsUHD(on: panel) {
            return GameDisplayPolicy.macUHDSize
        }
        #endif
        return GameDisplayPolicy.contentSize(fullHD: sceneMode.rawValue >= 900, metalFX: spatialEnabled)
    }

    private func updateDrawable(_ canvas: MTKView, display: GameOutputDisplay) {
        let requested = outputSize(on: display.panel)
        let pixels = display.apply(requested, to: canvas)
        limitedOutput = pixels == requested ? nil : pixels
    }

    private func selectInterpolation(_ mode: Int32) {
        requestedInterpolation = mode
        rhythmPlayback = mode == 0 ? 0 : guestRhythmPlayback()
        let effective = rhythmPlayback == 0 ? mode : 0
        setGameFG(effective)
        appliedInterpolation = gameFGMode()
        if appliedInterpolation != effective { requestedInterpolation = 0 }
    }

    private func refreshInterpolation() {
        guard requestedInterpolation != 0 else { return }
        if gameFGMode() != appliedInterpolation || (requestedInterpolation == 2 && !supportsGame120) {
            // Respect the renderer's GPU-error fallback and a changed display or power policy.
            selectInterpolation(0)
            setNativeFPS(60)
            applyOutputMode()
            return
        }
        let next = guestRhythmPlayback()
        guard next != rhythmPlayback else { return }
        selectInterpolation(requestedInterpolation)
        NSLog("PJDV frame policy PV=%d rhythmState=%d effectiveFG=%d", requestedInterpolation, rhythmPlayback, appliedInterpolation)
        applyOutputMode()
    }

    private func applyOutputMode() {
        guard let canvas = metalView else { return }
        // Explicit developer readback only; normal drawable stays framebuffer-only.
        canvas.framebufferOnly = ProcessInfo.processInfo.environment["PJDV_PRESENT_CAPTURE"] != "1"
        if !DeviceGraphicsProfile.policy.allowsRayTracing { setRTStageMode(0) }
        let edr = hdrEnabled && supportsHDR
        canvas.colorPixelFormat = edr ? .rgba16Float : .bgra8Unorm
        if let layer = canvas.layer as? CAMetalLayer {
            layer.colorspace = edr ? CGColorSpace(name: CGColorSpace.extendedLinearSRGB) : CGColorSpace(name: CGColorSpace.sRGB)
            if #available(iOS 16.0, macCatalyst 16.0, *) { layer.wantsExtendedDynamicRangeContent = edr }
        }
        setHDRMode(edr ? 1 : 0, currentEDRHeadroom)
        let display = GameOutputDisplay(for: canvas)
        menuPanel = display.panel
        chartDisplayHz = display.maximumRefresh
        chartMenuLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        // Apply demotions before selecting the display cadence, not during HUD refresh.
        if requestedInterpolation == 2 && !supportsGame120 { selectInterpolation(0); setNativeFPS(60) }
        if nativeFPS() == 120 && !supportsNative120 { setNativeFPS(60) }
        if chartDisplayHz < 120 || chartMenuLowPower { requestNoteUI(0) }
        canvas.preferredFramesPerSecond = gameFGMode() == 2 ? 120 : gameFGMode() == 1 ? 60 : Int(nativeFPS())
        updateDrawable(canvas, display: display)
        setUpscaleMode(spatialEnabled ? 1 : 0)
        updateOutputLabel()
        refreshOutputMenu(display: display)
    }

    private func refreshOutputMenu(display: GameOutputDisplay) {
        let shadowActions = [(Int32(0), L("原版阴影")), (Int32(1), L("光追舞台阴影（试验）"))].map { mode, title in
            UIAction(title: L(title), attributes: mode == 1 && !supportsRTStage ? [.disabled] : [], state: rtStageMode() == mode ? .on : .off) { [weak self] _ in
                setRTStageMode(DeviceGraphicsProfile.policy.allowsRayTracing && mode == 1 ? 1 : 0)
                UserDefaults.standard.set(mode == 1, forKey: "rtStageShadowEnabled")
                self?.applyOutputMode()
            }
        }
        // Selecting an explicitly labelled experiment is the opt-in. Hardware,
        // refresh-rate and power checks remain independent of launch variables.
        func rateAction(_ mode: Int32, _ title: String, available: Bool = true) -> UIAction {
            let selected = requestedInterpolation == 0 && nativeFPS() == (mode == 3 ? 30 : mode == 4 ? 120 : 60)
            return UIAction(title: L(title), attributes: available ? [] : [.disabled], state: selected ? .on : .off) { [weak self] _ in
                guard let self, available else { return }
                self.selectInterpolation(0)
                if mode != 0 { self.graphicsPreferences.highRefreshChart = false; requestNoteUI(0) }
                self.graphicsPreferences.interpolation = 0
                setNativeFPS(mode == 3 ? 30 : mode == 4 ? 120 : 60)
                self.applyOutputMode()
            }
        }
        let nativeRates = [rateAction(3, "原生 30 FPS（实验）"), rateAction(0, "原生 60 FPS"),
                           rateAction(4, "原生 120 FPS（实验，时序待验证）", available: supportsNative120)]
        #if targetEnvironment(macCatalyst)
        let allowUHD = permitsUHD(on: display.panel)
        #else
        let allowUHD = false
        #endif
        let experimentalOptions = GameExperimentMenu.options(preferences: graphicsPreferences, supportsFX: supportsMetalFX, allowUHD: allowUHD,
            supports120: supportsGame120, chartHz: chartDisplayHz, activeInterpolation: requestedInterpolation,
            onUpscale: { [weak self] in self?.applyOutputMode() },
            onChart: { [weak self] enabled in
                guard let self else { return }
                if enabled {
                    self.hdrEnabled = false
                    UserDefaults.standard.set(false, forKey: "gameHDREnabled")
                    setNativeFPS(60)
                } else { requestNoteUI(0) }
                self.applyOutputMode()
            },
            onInterpolation: { [weak self] mode in
                guard let self else { return }
                if mode != 0 { self.hdrEnabled = false }
                setNativeFPS(60)
                self.selectInterpolation(mode)
                self.applyOutputMode()
            })
        let debugAction = UIAction(title: L(debugVisible ? "隐藏左上角调试信息" : "显示左上角调试信息"), state: debugVisible ? .on : .off) { [weak self] _ in
            guard let self else { return }; self.debugVisible.toggle(); self.status.isHidden = !self.debugVisible
            UserDefaults.standard.set(self.debugVisible, forKey: "debugInfoVisible"); self.applyOutputMode()
        }
        let metricsAction = UIAction(title: L(performanceVisible ? "隐藏 FPS／CPU／RAM" : "显示 FPS／CPU／RAM"), state: performanceVisible ? .on : .off) { [weak self] _ in
            guard let self else { return }; self.performanceVisible.toggle(); self.performance.isHidden = !self.performanceVisible
            UserDefaults.standard.set(self.performanceVisible, forKey: "performanceVisible"); self.applyOutputMode()
        }
        let hdrActions = [(false, L("SDR（原版色调映射）")), (true, L("HDR 高光映射（实验）"))].map { enabled, title in
            UIAction(title: L(title), attributes: enabled && !supportsHDR ? [.disabled] : [], state: (hdrEnabled && supportsHDR) == enabled ? .on : .off) { [weak self] _ in
                if enabled {
                    self?.selectInterpolation(0); self?.graphicsPreferences.interpolation = 0
                    self?.graphicsPreferences.highRefreshChart = false; requestNoteUI(0)
                }
                self?.hdrEnabled = enabled
                UserDefaults.standard.set(enabled, forKey: "gameHDREnabled")
                self?.applyOutputMode()
            }
        }
        outputToggle.menu = UIMenu(children: [
            UIMenu(title: L("帧率"), children: nativeRates),
            StyleMenu.make(current: sessionStyle) { [weak self] choice in
                guard let self, let canvas = self.metalView else { return }
                choice.select()
                self.refreshOutputMenu(display: GameOutputDisplay(for: canvas))
            },
            UIMenu(title: L("实验功能"), children: experimentalOptions),
            UIMenu(title: L("舞台光照"), options: .displayInline, children: shadowActions),
            UIMenu(title: L("动态范围"), options: .displayInline, children: hdrActions),
            UIMenu(title: L("显示信息"), options: .displayInline, children: [debugAction, metricsAction])])

        if songTest {
            let cancel = UIAction(title: L("取消性能测试"), attributes: .destructive) { [weak self] _ in
                if self?.songTestFinished == true, guestSessionPhase() == 2 {
                    self?.songTestExitRequested = false
                }
                self?.songTestCancelled = true
                pjdvBenchCancel()
            }
            outputToggle.menu = UIMenu(children: [cancel])
        }
        // UIKit's menu takes keyboard focus. Restore game key handling after
        // dismissal so changing graphics settings cannot strand keyboard input.
        // The iPad responder still uses a zero-height inputView.
        if view.window != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                guard let self, self.view.window != nil, self.presentedViewController == nil else { return }
                self.becomeFirstResponder()
            }
        }
    }

    private func updateOutputLabel() {
        if songTest { outputToggle.setTitle(L("性能测试"), for: .normal); return }
        let label: String
        let target = outputSize(on: menuPanel ?? .zero)
        let name = "\(Int(target.height))p"
        if target.height == 2160 {
            switch upscaleStatus() {
            case 1: label = "1080p → 2160p · MetalFX Spatial"
            case 2, 3, 4: label = "1080p → 2160p · " + L("普通放大")
            default: label = "1080p → 2160p · " + L("MetalFX 准备中")
            }
        } else if spatialEnabled && sceneMode != .fullHD {
            #if targetEnvironment(macCatalyst)
            let composited = macSceneStatus()
            let status = composited != 0 ? composited : upscaleStatus()
            #else
            let status = upscaleStatus()
            #endif
            switch status {
            case 5: label = "\(name) · MetalFX Spatial · UI 1080p"
            case 6: label = "\(name) · MetalFX Temporal · UI 1080p"
            case 7: label = "810p → \(name) · MetalFX Spatial · UI 1080p"
            case 1: label = "\(name) · MetalFX"
            case 3, 4: label = "\(name) · " + L("普通放大")
            default: label = "\(name) · " + L("MetalFX 准备中")
            }
        } else { label = name }
        var shadow = ""
        if rtStageMode() == 1 {
            switch rtStageStatus() {
            case 1: shadow = L(" · RT 舞台")
            case 3: shadow = L(" · RT 回退")
            default: shadow = L(" · RT 待场景")
            }
        }
        if hdrEnabled && supportsHDR {
            setHDRMode(1, currentEDRHeadroom)
            shadow += hdrStatus() == 1 ? " · HDR" : hdrStatus() == 4 ? L(" · HDR 错误") : L(" · HDR 待3D")
        }
        let fgLabel: String
        if requestedInterpolation != 0 && rhythmPlayback != 0 {
            let selection = requestedInterpolation == 2 ? "60→120" : "30→60"
            fgLabel = LF(rhythmPlayback == 1 ? " · 打歌原生 60 · PV %@" : " · 原生 60（场景未识别） · PV %@", selection)
        } else {
            fgLabel = gameFGMode() == 2 ? L(" · 60→120 ProMotion（实验）") : gameFGMode() == 1 ? L(" · 30→60 图像插帧") : ""
        }
        let actual = limitedOutput.map { " → \(Int($0.width))×\(Int($0.height))" } ?? ""
        let title = L("输出：") + label + actual + shadow + fgLabel
        if outputToggle.title(for: .normal) != title {
            outputToggle.setTitle(title, for: .normal)
        }
    }

    @objc private func toggleFrameRate() {
        guard let canvas = metalView else { return }
        canvas.preferredFramesPerSecond = canvas.preferredFramesPerSecond == 60 ? 30 : 60
    }
}

final class LabRenderer: NSObject, MTKViewDelegate {
    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private let started = CACurrentMediaTime()
    private var frames = 0
    var onFrame: ((Int, Double) -> Void)?

    init(device: MTLDevice, view: MTKView) throws {
        guard let queue = device.makeCommandQueue(),
              let shaderURL = Bundle.main.url(forResource: "Shaders", withExtension: "msl") else {
            throw NSError(domain: "PJDVM39", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "Missing Metal queue or demo shader source"])
        }
        let shaderSource = try String(contentsOf: shaderURL, encoding: .utf8)
        let library = try device.makeLibrary(source: shaderSource, options: nil)
        guard let vertex = library.makeFunction(name: "lab_vertex"),
              let fragment = library.makeFunction(name: "lab_fragment") else {
            throw NSError(domain: "PJDVM39", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "Missing Metal queue or shaders"])
        }
        self.queue = queue
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = vertex
        descriptor.fragmentFunction = fragment
        descriptor.colorAttachments[0].pixelFormat = view.colorPixelFormat
        self.pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
        super.init()
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func updateGuestHUD() {
        guard gameGraphicsActive() != 0 else { return }
        onFrame?(Int(guestSubmittedFrames()), CACurrentMediaTime() - started)
    }

    func draw(in view: MTKView) {
        if gameGraphicsActive() != 0 {
            // The guest owns this CAMetalLayer and its presentation clock.
            // Stop MTKView's placeholder display loop before a guest display
            // link is attached or its refresh rate changes. The session timer
            // updates diagnostics independently; input is event-driven.
            view.isPaused = true
            updateGuestHUD()
            return
        }
        guard view.drawableSize.width > 0, view.drawableSize.height > 0,
              let drawable = view.currentDrawable, let pass = view.currentRenderPassDescriptor,
              let command = queue.makeCommandBuffer(),
              let encoder = command.makeRenderCommandEncoder(descriptor: pass) else { return }
        let elapsed = CACurrentMediaTime() - started
        var uniforms = SIMD2<Float>(Float(elapsed), Float(view.drawableSize.width / view.drawableSize.height))
        encoder.setRenderPipelineState(pipeline)
        encoder.setVertexBytes(&uniforms, length: MemoryLayout<SIMD2<Float>>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        #if targetEnvironment(simulator)
        command.addCompletedHandler { command in
            if command.status == .completed && gameGraphicsActive() == 0 {
                pjdvFramePresented(command.gpuEndTime > 0 ? command.gpuEndTime : CACurrentMediaTime())
            }
        }
        #else
        drawable.addPresentedHandler { drawable in if gameGraphicsActive() == 0 { pjdvFramePresented(drawable.presentedTime) } }
        #endif
        command.present(drawable)
        command.commit()
        frames += 1
        onFrame?(frames, elapsed)
    }
}


// The game chooses its original render profile during guest initialization.
// Offer the choice only while idle; never reconfigure targets mid-song.
private enum GameRenderProfile {
    fileprivate static var preferenceKey: String { DeviceGraphicsProfile.policy.conservative ? "entryHighRenderQuality" : "highRenderQuality" }
    // Snapshot the process launch override before writing this session's mode.
    private static let initialDocked = ProcessInfo.processInfo.environment["PJDV_GAME_DOCKED"] == "1"
    static let internalResolution: InternalSceneResolution = {
        let family = DeviceGraphicsProfile.policy.family
        #if targetEnvironment(macCatalyst)
        let highPerformance = GameDisplayPolicy.allowsHighInternalResolution(mac: true, soc: HostHardware.soc,
                                                                            gpuCores: HostHardware.mac["gpuCores"]?.intValue)
        return InternalSceneResolution(defaults: .standard, mac: true, highPerformanceMac: highPerformance, gpuFamily: family,
                                       testEnvironment: ProcessInfo.processInfo.environment)
        #elseif targetEnvironment(simulator)
        return InternalSceneResolution(defaults: .standard, gpuFamily: family, testEnvironment: ProcessInfo.processInfo.environment)
        #else
        return InternalSceneResolution(defaults: .standard, gpuFamily: family)
        #endif
    }()
    static var choice: GameRenderQuality { .selection(defaults: .standard, key: preferenceKey) }
    static func select(_ choice: GameRenderQuality) { choice.store(in: .standard, key: preferenceKey) }

    @MainActor static func maximum(for view: UIView) -> InternalSceneResolution.Mode {
        internalResolution.maximum(panel: GameOutputDisplay(for: view).panel)
    }

    @MainActor static func prepareSession(for view: UIView, testTier: InternalSceneResolution.Mode? = nil) -> (enhanceSongs: Bool, unlockPVRate: Bool, internal1080: Bool, sceneMode: InternalSceneResolution.Mode) {
        let selected = choice
        let ceiling = maximum(for: view)
        let preferred = internalResolution.effective(upTo: ceiling)
        let height = SongBenchmarkTiers.forSession(preferred: preferred.rawValue, maximum: ceiling.rawValue, temporary: testTier?.rawValue)
        let mode = InternalSceneResolution.Mode(rawValue: height) ?? preferred
        let internal1080 = mode != .original
        #if targetEnvironment(macCatalyst)
        // The guest ADP interpreter uses 1080 to request a full 1280x720 viewport.
        // The Mac renderer independently chooses the physical backing dimensions.
        setenv(InternalSceneResolution.environmentKey, String(mode == .balanced ? 1080 : mode.rawValue), 1)
        macConfigureScene(Int32(mode.rawValue), Int32(UserDefaults.standard.integer(forKey: "macSceneAlgorithm")))
        #else
        setenv(InternalSceneResolution.environmentKey, String(mode.rawValue), 1)
        #endif
        setenv("PJDV_GAME_DOCKED", selected.usesHighGameProfile(initialDocked: initialDocked) ? "1" : "0", 1)
        return (mode != .original && selected.improvesSongRendering(family: DeviceGraphicsProfile.policy.family), selected == .high, internal1080, mode)
    }
}

@MainActor
private enum GameExperimentMenu {
    static func options(preferences: GameGraphicsPreferences, supportsFX: Bool, allowUHD: Bool, supports120: Bool, chartHz: Int,
                        activeInterpolation: Int32, onUpscale: @escaping () -> Void,
                        onChart: @escaping (Bool) -> Void,
                        onInterpolation: @escaping (Int32) -> Void) -> [UIMenuElement] {
        let spatial = UIAction(title: L("MetalFX 空间超分"), identifier: UIAction.Identifier("graphics.spatial"),
                               attributes: supportsFX ? [] : .disabled, state: supportsFX && preferences.metalFX ? .on : .off) { _ in
            preferences.metalFX.toggle()
            #if targetEnvironment(macCatalyst)
            if !preferences.metalFX { preferences.macUHD = false }
            #endif
            onUpscale()
        }
        let modes: [(Int32, String)] = [(0, "关闭插帧"), (1, "PV 30→60 插帧 · 打歌原生 60（实验）"),
                                       (2, "PV 60→120 插帧 · 打歌原生 60（实验）")]
        let rates = modes.map { mode, title in
            UIAction(title: L(title), identifier: UIAction.Identifier("graphics.interpolation.\(mode)"),
                     attributes: mode == 2 && !supports120 ? .disabled : [], state: mode == activeInterpolation ? .on : .off) { _ in
                preferences.interpolation = mode
                onInterpolation(mode)
            }
        }
        var items: [UIMenuElement] = [spatial, UIMenu(title: L("帧插值"), children: rates)]
        #if targetEnvironment(macCatalyst)
        let uhdTitle = SessionText.pick("4K 输出 · 1080p → 2160p（实验）", "4K 輸出 · 1080p → 2160p（實驗）",
            "4K Output · 1080p → 2160p (Experimental)", "4K 出力 · 1080p → 2160p（実験）", "4K 출력 · 1080p → 2160p (실험)")
        let uhd = UIAction(title: uhdTitle, identifier: .init("graphics.macUHD"),
            attributes: allowUHD || preferences.macUHD ? [] : .disabled,
            state: preferences.macUHD ? (allowUHD && preferences.metalFX ? .on : .mixed) : .off) { _ in
            let enable = !preferences.macUHD
            if enable && !allowUHD { return }
            if enable { preferences.metalFX = true }
            preferences.macUHD = enable
            onUpscale()
        }
        if #available(macCatalyst 16.0, *), !allowUHD {
            uhd.subtitle = SessionText.pick("需 M3 级 GPU、4K 屏幕、内部 1080p、SDR 及正常供电模式",
                "需 M3 級 GPU、4K 螢幕、內部 1080p、SDR 及正常供電模式",
                "Requires an M3-class GPU, 4K display, internal 1080p, SDR and Low Power Mode off",
                "M3相当のGPU、4K画面、内部1080p、SDR、低電力モードオフが必要です",
                "M3급 GPU, 4K 화면, 내부 1080p, SDR 및 저전력 모드 끄기 필요")
        }
        items.insert(uhd, at: 1)
        #endif
        if hasNoteUIBackend() != 0 && chartHz >= 120 {
            let permitted = GameFrameGenerationPolicy.permitsHighRefreshChart(maximumRefresh: chartHz,
                lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled)
            items.append(UIAction(title: L("音符与界面 120 Hz（实验）"), identifier: .init("graphics.chart120"),
                attributes: permitted ? [] : .disabled, state: preferences.highRefreshChart ? .on : .off) { _ in
                preferences.highRefreshChart.toggle()
                onChart(preferences.highRefreshChart)
            })
        }
        return items
    }
}

// iPadOS keeps the host alive and launches a completely new guest session.
final class HostLaunchController: UIViewController {
    private let message: String
    private var benchmarkReport: SongBenchmarkAttempt?
    private weak var benchmarkSheet: UIAlertController?
    private var benchmarkSetupText = ""
    private let quality = UIButton(type: .system)
    private let visualStyle = UIButton(type: .system)
    private let experiments = UIButton(type: .system)
    private let resourceStatus = UILabel()
    private let start = UIButton(type: .system)
    private let language = UIButton(type: .system)
    private let gameTextFont = UIButton(type: .system)
    private let autoplay = UIButton(type: .system)
    private let songTestButton = UIButton(type: .system)
    private var startedExperiment = false
    private var launchDuoProfile = "phone"
    private let inbox=AppImportInbox()
    private var inboxTimer:Timer?
    private let inboxStatus=UILabel()
    private let updates = UIButton(type: .system)
    private var availableUpdate: AvailableRelease?
    #if targetEnvironment(macCatalyst)
    private var macUpdates: MacUpdatesPlugin.Type?
    #endif
    private var resourceGeneration = 0
    private var launcherInterface: LauncherInterface?
    init(message: String = "", benchmark: SongBenchmarkAttempt? = nil) {
        self.message = message
        benchmarkReport = benchmark
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError("Use programmatic initialization") }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .landscape }
    override func viewDidLoad() {
        super.viewDidLoad()
        start.setTitle(SessionText.start, for: .normal);start.titleLabel?.font = .boldSystemFont(ofSize: 24)
        start.accessibilityIdentifier = "launcher.startGame"
        start.isEnabled = false
        start.addTarget(self, action: #selector(startGame), for: .touchUpInside)
        visualStyle.accessibilityIdentifier = "launcher.visualStyle"
        visualStyle.showsMenuAsPrimaryAction = true
        quality.accessibilityIdentifier = "launcher.renderQuality"
        quality.titleLabel?.font = .systemFont(ofSize: 20, weight: .medium)
        quality.showsMenuAsPrimaryAction = true
        updateQualityMenu()
        resourceStatus.font = .systemFont(ofSize: 15)
        resourceStatus.textColor = .lightGray;resourceStatus.numberOfLines = 0;resourceStatus.textAlignment = .center
        resourceStatus.accessibilityIdentifier = "launcher.resourceStatus"
        let resources = UIButton(type: .system);resources.setTitle(L("导入 XCI／资源管理"), for: .normal)
        resources.titleLabel?.font = .systemFont(ofSize: 20, weight: .medium)
        resources.accessibilityIdentifier = "launcher.resources"
        resources.addTarget(self, action: #selector(manageResources), for: .touchUpInside)
        let mods=UIButton(type:.system);mods.setTitle(L("MOD 管理（实验）"),for:.normal)
        mods.titleLabel?.font = .systemFont(ofSize:20,weight:.medium)
        mods.accessibilityIdentifier="launcher.mods"
        mods.addTarget(self,action:#selector(manageMods),for:.touchUpInside)
        experiments.accessibilityIdentifier = "launcher.graphicsExperiments"
        experiments.showsMenuAsPrimaryAction = true
        updateExperimentMenu()
        language.accessibilityIdentifier = "launcher.language"; language.showsMenuAsPrimaryAction = true
        updateLanguageMenu()
        gameTextFont.accessibilityIdentifier = "launcher.gameTextFont"
        gameTextFont.showsMenuAsPrimaryAction = true
        updateGameTextFontMenu()
        let sticks = UIButton(type: .system); sticks.setTitle(L("虚拟按键：大小与位置"), for: .normal); sticks.accessibilityIdentifier = "launcher.stickLayout"
        sticks.addTarget(self, action: #selector(editSticks), for: .touchUpInside)
        songTestButton.setTitle(L("性能测试"), for: .normal)
        songTestButton.accessibilityIdentifier = "launcher.benchmark"
        songTestButton.isEnabled = true
        songTestButton.addTarget(self, action: #selector(showSongTest), for: .touchUpInside)
        autoplay.accessibilityIdentifier = "launcher.autoplay"
        autoplay.showsMenuAsPrimaryAction = true
        autoplay.isHidden = !AutoPlaySession.supported
        updateAutoplayMenu()
        #if !targetEnvironment(macCatalyst)
        if #available(iOS 27.1, *) {
            view.addInteraction(UIHingeInteraction { [weak self] _, update in
                switch update.hinge?.status {
                case .closed: self?.launchDuoProfile = "duo.folded"
                case .partiallyOpen: self?.launchDuoProfile = "duo.tabletop"
                case .fullyOpen: self?.launchDuoProfile = "duo.expanded"
                default: self?.launchDuoProfile = "phone"
                }
            })
        }
        #endif
        inboxStatus.accessibilityIdentifier = "launcher.inboxStatus"
        updates.setTitle(L("正在检查 GitHub 更新…"), for: .normal)
        updates.accessibilityIdentifier = "launcher.updates"
        updates.addTarget(self, action: #selector(updatePressed), for: .touchUpInside)
        let interface = LauncherInterface(message: message, start: start, resources: resources, mods: mods,
            quality: quality, visualStyle: visualStyle, language: language, gameTextFont: gameTextFont, sticks: sticks, autoplay: autoplay, songTest: songTestButton, experiments: experiments,
            resourceStatus: resourceStatus, inboxStatus: inboxStatus, updates: updates)
        interface.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(interface); launcherInterface = interface
        NSLayoutConstraint.activate([interface.leadingAnchor.constraint(equalTo: view.leadingAnchor), interface.trailingAnchor.constraint(equalTo: view.trailingAnchor), interface.topAnchor.constraint(equalTo: view.topAnchor), interface.bottomAnchor.constraint(equalTo: view.bottomAnchor)])

    }
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated);updateQualityMenu();updateExperimentMenu()
        showPendingBenchmarkReport()
        refreshResources(); checkUpdates()
        inboxTimer?.invalidate()
        let timer=Timer(timeInterval:2,repeats:true){[weak self] _ in self?.checkImportInbox()}
        inboxTimer=timer;RunLoop.main.add(timer,forMode:.common);checkImportInbox()
        if !startedExperiment, let key = ProcessInfo.processInfo.environment["PJDV_GRAPHICS_EXPERIMENT"],
           let mode = GraphicsExperimentMode(rawValue: key) { startedExperiment = true;showExperiment(mode) }
    }

    override func viewWillDisappear(_ animated:Bool) {
        super.viewWillDisappear(animated);inboxTimer?.invalidate();inboxTimer=nil
        #if targetEnvironment(macCatalyst)
        inboxGeneration &+= 1
        #endif
    }
    #if targetEnvironment(macCatalyst)
    private var inboxScanning = false
    private var inboxGeneration: UInt64 = 0
    #endif
    private func checkImportInbox() {
        guard viewIfLoaded?.window != nil,presentedViewController==nil,UIApplication.shared.applicationState == .active else{return}
        #if targetEnvironment(macCatalyst)
        // Removable-volume consent and directory enumeration may block indefinitely.
        guard !inboxScanning, inboxTimer != nil else { return }
        inboxScanning = true
        let generation = inboxGeneration
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let result = Result { try Self.scanInbox() }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.inboxScanning = false
                guard self.inboxTimer != nil, self.inboxGeneration == generation,
                      self.viewIfLoaded?.window != nil, self.presentedViewController == nil,
                      UIApplication.shared.applicationState == .active else { return }
                self.showInbox(result)
            }
        }
        #else
        showInbox(Result { try Self.scanInbox() })
        #endif
    }
    nonisolated private static func scanInbox() throws -> AppImportInbox.Snapshot {
        try FileManager.default.createDirectory(at:ResourceLibrary.appDataRoot,withIntermediateDirectories:true)
        return try AppImportInbox.Snapshot.readAppRoot()
    }
    private func showInbox(_ result: Result<AppImportInbox.Snapshot, Error>) {
        do {
            let snapshot = try result.get()
            inboxStatus.isHidden = snapshot.isEmpty && start.isEnabled
            inboxStatus.text=snapshot.isEmpty ? L("将 XCI 和密钥拷入 PJDVM39 根目录，可自动识别导入。") : inbox.isHandled(snapshot) ? L("根目录文件已检测；可在资源管理查看或重试。") : L("已检测到根目录文件，等待复制稳定后自动导入。")
            guard inbox.ready(snapshot) else{return}
            inbox.markAttempted(snapshot.signature)
            let panel=ResourceImportController();panel.automaticInbox=snapshot;panel.modalPresentationStyle = .formSheet
            panel.onClose={[weak self] in self?.refreshResources()};present(panel,animated:true)
        } catch {inboxStatus.text=L("自动检测：")+error.localizedDescription}
    }
    deinit {inboxTimer?.invalidate()}
    @objc private func editSticks() {
        let editor = StickLayoutController(profile: UIDevice.current.userInterfaceIdiom == .phone ? launchDuoProfile : "tablet")
        editor.modalPresentationStyle = .fullScreen; present(editor, animated: true)
    }
    private func updateAutoplayMenu() {
        autoplay.setTitle(L(AutoPlaySession.enabled ? "实验性 AutoPlay：开（不记录成绩）" : "实验性 AutoPlay：关"), for: .normal)
        autoplay.menu = UIMenu(title: L("仅在开始游戏前设置；自动 COOL，使用临时存档。"), children: [false, true].map { enabled in
            UIAction(title: L(enabled ? "开启 AutoPlay（不记录成绩）" : "关闭 AutoPlay"), state: AutoPlaySession.enabled == enabled ? .on : .off) { [weak self] _ in
                guard LabController.sessions.current == nil, guestSessionPhase() == 0 else { return }
                AutoPlaySession.enabled = enabled; self?.updateAutoplayMenu()
            }
        })
    }
    private func showExperiment(_ mode: GraphicsExperimentMode) {
        guard mode != .hdr || DeviceGraphicsProfile.policy.allowsHDR,
              mode != .fg120 || DeviceGraphicsProfile.policy.allows120(phone: UIDevice.current.userInterfaceIdiom == .phone) else { return }
        if #available(iOS 16.0, macCatalyst 16.0, *) {
            let panel = GraphicsExperimentController(mode: mode); panel.modalPresentationStyle = .fullScreen
            present(panel, animated: true)
        } else {
            let alert = UIAlertController(title: L("实验功能"), message: L("帧生成实验需要 iOS 26 或更新系统；游戏仍可正常运行。"), preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: SessionText.ok, style: .default)); present(alert, animated: true)
        }
    }
    private func checkUpdates(force: Bool = false) {
        #if targetEnvironment(macCatalyst)
        if let plugin = MacDisplay.plugin as? MacUpdatesPlugin.Type,
           plugin.startUpdater(withInstallPermission: {
               guard LabController.sessions.current == nil, guestSessionPhase() == 0 else { return false }
               let launchers = UIApplication.shared.connectedScenes.compactMap { ($0.delegate as? SceneDelegate)?.window?.rootViewController }
               return !launchers.isEmpty && launchers.allSatisfy { $0 is HostLaunchController && $0.presentedViewController == nil }
           }) {
            macUpdates = plugin
            updates.isEnabled = true
            updates.setTitle(L("检查 Mac 更新…"), for: .normal)
            return
        }
        #endif
        updates.isEnabled = false
        updates.setTitle(L("正在检查 GitHub 更新…"), for: .normal)
        ReleaseUpdateChecker.shared.check(force: force) { [weak self] result in
            guard let self else { return }
            self.updates.isEnabled = true; self.availableUpdate = nil
            switch result {
            case .available(let release):
                self.availableUpdate = release
                self.updates.setTitle(LF("发现新版本 %@（当前 %@）", release.tag, AppReleaseVersion.current.label), for: .normal)
                guard self.view.window != nil, self.presentedViewController == nil,
                      !ReleaseUpdateChecker.promptedTags.contains(release.tag) else { return }
                ReleaseUpdateChecker.promptedTags.insert(release.tag)
                var message = LF("GitHub 已发布 %@，当前版本为 %@。", release.tag, AppReleaseVersion.current.label)
                #if !targetEnvironment(macCatalyst)
                message += "\n" + L("请用原签名身份覆盖安装新版 IPA，以保留游戏数据。")
                #endif
                let alert = UIAlertController(title: L("发现新版本"), message: message, preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: L("稍后"), style: .cancel))
                let title = release.installer == nil ? L("查看更新") : L("下载完整安装包")
                alert.addAction(UIAlertAction(title: title, style: .default) { _ in UIApplication.shared.open(release.installer ?? release.page) })
                self.present(alert, animated: true)
            case .current: self.updates.setTitle(LF("未发现更新版本：%@ · 点击重新检查", AppReleaseVersion.current.label), for: .normal)
            case .unavailable: self.updates.setTitle(L("暂时无法检查更新 · 点击重试；游戏可正常启动"), for: .normal)
            case .rateLimited: self.updates.setTitle(L("GitHub 暂时限制请求，请稍后检查；游戏可正常启动"), for: .normal)
            }
        }
    }
    @objc private func updatePressed() {
        #if targetEnvironment(macCatalyst)
        if let plugin = macUpdates {
            if !plugin.checkForUpdates(), let releasePage = URL(string: "https://github.com/" + ReleaseUpdatePolicy.repository + "/releases/latest") {
                UIApplication.shared.open(releasePage)
            }
            return
        }
        #endif
        if let release = availableUpdate, ReleaseUpdatePolicy.releasePage(release.page) { UIApplication.shared.open(release.installer ?? release.page) }
        else { checkUpdates(force: true) }
    }
    private func refreshResources() {
        resourceGeneration += 1; let generation = resourceGeneration
        resourceStatus.text = L("正在检查游戏资源…"); start.isEnabled = false
        refreshBenchmarkActions()
        launcherInterface?.resourceState(ready: nil)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let began = ProcessInfo.processInfo.systemUptime
            let result = Result { () -> (languages: [String], version: String?, legacy: Bool, dlc: Int, verified: Bool, mods: [String]) in
                let access = try ResourceLibrary.open(); let layout = try ResourceLayout.locate(access.root)
                try GameRenderingAssets.validate(layout)
                let mods = try RuntimeModCatalog.current.selectedMods()
                return (layout.languages, layout.content?.display_version, layout.content == nil, layout.dlcContents.count, layout.resourceVersionVerified, mods.map(\.name))
            }
            NSLog("PJDV launcher preflight %.2f ms", (ProcessInfo.processInfo.systemUptime-began)*1000)
            DispatchQueue.main.async { [weak self] in
                guard let self, self.resourceGeneration == generation else { return }
                switch result {
                case .success(let info):
                    let oldLanguage = AppLanguage.current; AppLanguage.configure(available: info.languages)
                    if oldLanguage != AppLanguage.current, let window = self.view.window { window.rootViewController = HostLaunchController(benchmark: self.benchmarkReport); return }
                    self.updateLanguageMenu()
                    self.resourceStatus.text = LF("资源就绪 · %@ · %d DLC", info.version ?? (info.legacy ? "1.0.9" : L("包内版本未标注")), info.dlc)
                    if info.mods.count == 1 { self.resourceStatus.text! += "\nMOD: " + info.mods[0] }
                    else if !info.mods.isEmpty { self.resourceStatus.text! += "\n" + LF("已启用 %d 个 MOD", info.mods.count) }
                    if !info.verified { self.resourceStatus.text! += "\n" + L("资源版本待验证，使用已适配的运行程序") }
                    self.start.isEnabled = true
                    self.launcherInterface?.resourceState(ready: true)
                case .failure(let error):
                    self.resourceStatus.text = error.localizedDescription; self.start.isEnabled = false
                    self.launcherInterface?.resourceState(ready: nil, error: true)
                }
                self.refreshBenchmarkActions()
            }
        }
    }
    private func updateLanguageMenu() {
        language.setTitle(L("语言")+" / "+(AppLanguage.available.first{$0.0==AppLanguage.current}?.1 ?? "日本語"),for:.normal)
        language.menu=UIMenu(children:AppLanguage.available.map {key,label in
            UIAction(title:label,state:AppLanguage.current==key ? .on:.off) {[weak self] _ in
                AppLanguage.select(key);self?.view.window?.rootViewController=HostLaunchController()
            }
        })
    }
    private func updateGameTextFontMenu() {
        let selected = GameTextFontSelection.usesGoogleSans
        let original = L("原版字体")
        let scope = L("下次开始游戏时，用于歌词、服装名和曲名。")
        gameTextFont.setTitle(LF("游戏字体 · %@", selected ? "Google Sans" : original), for: .normal)
        gameTextFont.accessibilityHint = scope
        gameTextFont.menu = UIMenu(title: scope, children: [false, true].map { useGoogleSans in
            let action = UIAction(title: useGoogleSans ? "Google Sans" : original, state: useGoogleSans == selected ? .on : .off) { [weak self] _ in
                GameTextFontSelection.usesGoogleSans = useGoogleSans
                self?.updateGameTextFontMenu()
            }
            if #available(iOS 15.0, macCatalyst 16.0, *), useGoogleSans {
                action.subtitle = L("中日韩文字使用 Noto Sans CJK 补字")
            }
            return action
        })
    }
    @objc private func manageMods() {
        guard LabController.sessions.current == nil, guestSessionPhase() == 0 else{return}
        let controller=ModImportController(style:.insetGrouped)
        controller.onClose={ [weak self] in self?.refreshResources() }
        let panel=UINavigationController(rootViewController:controller)
        panel.modalPresentationStyle = .formSheet;present(panel,animated:true)
    }
    @objc private func manageResources() {
        let panel = ResourceImportController();panel.modalPresentationStyle = .formSheet
        panel.onClose = { [weak self] in self?.refreshResources() }
        present(panel, animated: true)
    }
    private func updateExperimentMenu() {
        let preferences = GameGraphicsPreferences(defaults: .standard, conservative: DeviceGraphicsProfile.policy.conservative)
        let canScale = MTLCreateSystemDefaultDevice().map { metalFXSupported(Unmanaged.passUnretained($0 as AnyObject).toOpaque()) != 0 } ?? false
        let display = GameOutputDisplay(for: view)
        #if targetEnvironment(macCatalyst)
        let scene = GameRenderProfile.internalResolution.effective(upTo: GameRenderProfile.maximum(for: view))
        let allowUHD = GameDisplayPolicy.allowsMacUHD(panel: display.panel, internalHeight: scene.rawValue,
            supportedFX: canScale && !preferences.conservative, lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled,
            hdr: UserDefaults.standard.bool(forKey: "gameHDREnabled"), benchmark: false)
        #else
        let allowUHD = false
        #endif
        #if targetEnvironment(simulator)
        let canInterpolate120 = false
        #else
        let canInterpolate120 = GameFrameGenerationPolicy.permits120(hardware: DeviceGraphicsProfile.policy,
            phone: UIDevice.current.userInterfaceIdiom == .phone, maximumRefresh: display.maximumRefresh,
            lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled)
        #endif
        let options = GameExperimentMenu.options(preferences: preferences, supportsFX: canScale, allowUHD: allowUHD, supports120: canInterpolate120, chartHz: display.maximumRefresh,
            activeInterpolation: preferences.interpolation == 2 && !canInterpolate120 ? 0 : preferences.interpolation,
            onUpscale: { [weak self] in self?.updateExperimentMenu() },
            onChart: { [weak self] enabled in
                if enabled { UserDefaults.standard.set(false, forKey: "gameHDREnabled") }
                self?.updateExperimentMenu()
            },
            onInterpolation: { [weak self] mode in
                if mode != 0 { UserDefaults.standard.set(false, forKey: "gameHDREnabled") }
                self?.updateExperimentMenu()
            })
        #if targetEnvironment(simulator)
        let fg60Title = L("30→60 模拟器插帧实验")
        #else
        let fg60Title = L("30→60 MetalFX 测试场景")
        #endif
        let tests = [(GraphicsExperimentMode.hdr, L("HDR / EDR 测试图")), (.fg60, fg60Title), (.fg120, L("60→120 MetalFX 测试场景"))].filter { item in
            if item.0 == .hdr { return DeviceGraphicsProfile.policy.allowsHDR }
            if item.0 == .fg120 { return DeviceGraphicsProfile.policy.allows120(phone: UIDevice.current.userInterfaceIdiom == .phone) }
            return true
        }.map { mode, name in
            UIAction(title: L(name)) { [weak self] _ in self?.showExperiment(mode) }
        }
        experiments.menu = UIMenu(children: options + [UIMenu(title: L("显示链测试"), children: tests)])
    }

    private func updateQualityMenu() {
        func title(_ choice: GameRenderQuality) -> String {
            switch choice {
            case .automatic: return SessionText.autoQuality
            case .standard: return SessionText.standardQuality
            case .high: return SessionText.highQuality
            }
        }
        let selected = GameRenderProfile.choice
        quality.setTitle(SessionText.quality + "：" + title(selected), for: .normal)
        let presets = GameRenderQuality.allCases.map { choice in
            UIAction(title: title(choice), state: selected == choice ? .on : .off) { [weak self] _ in
                GameRenderProfile.select(choice)
                self?.updateQualityMenu()
            }
        }
        let resolution = GameRenderProfile.internalResolution
        let limit = GameRenderProfile.maximum(for: view)
        let selectedMode = resolution.effective(upTo: limit)
        let internalModes = InternalSceneResolution.Mode.allCases.filter { $0 <= limit }.map { mode -> UIAction in
            let label: String
            switch mode {
            case .original: label = SessionText.originalSceneResolution
            case .hd: label = SessionText.internal720
            #if targetEnvironment(macCatalyst)
            case .balanced: label = SessionText.pick("内部 900p 渲染","內部 900p 算繪","Internal 900p Rendering","内部解像度 900p","내부 900p 렌더링")
            #endif
            case .fullHD: label = SessionText.internal1080
            }
            return UIAction(title: label, identifier: UIAction.Identifier("launcher.internal\(mode.rawValue)p"),
                            attributes: resolution.testOverride == nil ? [] : .disabled,
                            state: selectedMode == mode ? .on : .off) { [weak self] _ in
                resolution.select(mode)
                #if targetEnvironment(macCatalyst)
                if mode == .balanced {
                    UserDefaults.standard.set(true, forKey: "gameSpatialUpscaling")
                }
                self?.updateExperimentMenu()
                #endif
                self?.updateQualityMenu()
            }
        }
        var sections = [UIMenu(options: .displayInline, children: presets),
                        UIMenu(options: .displayInline, children: internalModes)]
        let styles = StyleMenu.make { [weak self] choice in
            guard let self else { return }
            #if targetEnvironment(macCatalyst)
            if choice == .hd && !MacStageHD.Selection().configured {
                self.chooseMacStage(activate: true)
                return
            }
            #endif
            choice.select()
            self.updateQualityMenu()
        }
        visualStyle.setTitle(styles.title, for: .normal)
        visualStyle.menu = styles
        #if targetEnvironment(macCatalyst)
        sections.append(macPCMenu(limit: limit))
        if resolution.testOverride == nil {
            sections.insert(macLightweightMenu(limit: limit), at: 0)
        }
        #endif
        quality.menu = UIMenu(children: sections)
    }
    private func benchmarkAction(_ title: String, id: String, style: UIAlertAction.Style = .default,
                                 handler: ((UIAlertAction) -> Void)? = nil) -> UIAlertAction {
        let action = UIAlertAction(title: title, style: style, handler: handler)
        action.accessibilityIdentifier = id
        return action
    }

    private func addRetest(_ last: SongBenchmarkAttempt?, to alert: UIAlertController) {
        guard let last, last.isRated, let r = last.result, r.rating == .reduce, r.hottest < 2,
              let height = SongBenchmarkTiers.lower(measured: r.resolution, maximum: GameRenderProfile.maximum(for: view).rawValue),
              let tier = InternalSceneResolution.Mode(rawValue: height), AutoPlaySession.supported else { return }
        let title = LF("按 %@ 复测", tier == .original ? L("原分辨率") : "720p")
        alert.addAction(benchmarkAction(title, id: "benchmark.retest") { [weak self] _ in self?.launchGame(songTest: true, tier: tier) })
    }

    private func refreshBenchmarkActions() {
        guard let sheet = benchmarkSheet else { return }
        let ready = start.isEnabled && AutoPlaySession.supported
        for action in sheet.actions where action.accessibilityIdentifier == "benchmark.start" || action.accessibilityIdentifier == "benchmark.retest" {
            action.isEnabled = ready
        }
        if sheet.view.accessibilityIdentifier == "benchmark.setup" {
            let hint = !start.isEnabled && AutoPlaySession.supported ? "\n" + L("游戏资源就绪后即可开始") : ""
            sheet.message = benchmarkSetupText + hint
        }
    }

    private func showPendingBenchmarkReport() {
        guard let report = benchmarkReport, presentedViewController == nil else { return }
        benchmarkReport = nil
        let alert = UIAlertController(title: L("性能测试结果"), message: report.summary, preferredStyle: .alert)
        alert.view.accessibilityIdentifier = "benchmark.result"
        addRetest(report, to: alert)
        alert.addAction(benchmarkAction(L("完成"), id: "benchmark.resultDone", style: .cancel))
        benchmarkSheet = alert
        refreshBenchmarkActions()
        present(alert, animated: true)
    }

    @objc private func showSongTest() {
        let previous = SongBenchmarkAttempt.load()
        let lastRated = SongBenchmarkAttempt.lastRated()
        #if targetEnvironment(macCatalyst)
        let highest = GameRenderProfile.internalResolution.effective(upTo: GameRenderProfile.maximum(for: view))
        #else
        let highest = GameRenderProfile.maximum(for: view)
        #endif
        let mode = highest == .original ? L("原分辨率") : "\(highest.rawValue)p"
        var detail = LF("自动以 %@ 和原生 60 FPS 演奏《ゴーストルール》的最高可用难度。请保持前台。此次使用临时存档，画质设置在退出后恢复。", mode)
        if !AutoPlaySession.supported { detail += "\n" + benchFailureText(1) }
        if let previous {
            let lastTitle = previous.date.map {
                LF("上次测试 · %@", DateFormatter.localizedString(from: $0, dateStyle: .short, timeStyle: .short))
            } ?? L("上次测试")
            detail += "\n\n" + lastTitle + "\n" + previous.summary
        }
        if previous?.isRated != true, let lastRated, let result = lastRated.result {
            let size = result.resolution == 0 ? L("原分辨率") : "\(result.resolution)p"
            detail += "\n\n" + LF("最近有效评级 · %@", size) + "\n" + result.tierAdvice
        }
        let alert = UIAlertController(title: L("性能测试"), message: detail, preferredStyle: .alert)
        alert.view.accessibilityIdentifier = "benchmark.setup"
        let run = benchmarkAction(L("开始测试"), id: "benchmark.start") { [weak self] _ in self?.launchGame(songTest: true, tier: highest) }
        alert.addAction(run)
        addRetest(previous?.isRated == true ? previous : lastRated, to: alert)
        alert.addAction(benchmarkAction(L("取消"), id: "benchmark.cancel", style: .cancel))
        alert.preferredAction = run
        benchmarkSetupText = detail
        benchmarkSheet = alert
        refreshBenchmarkActions()
        present(alert, animated: true)
    }
    @objc private func startGame() { launchGame(songTest: false) }
    private func launchGame(songTest: Bool, tier: InternalSceneResolution.Mode? = nil) {
        guard let window = view.window else { return }
        if LabController.restoreDetachedGame(in: window) { return }
        if let running = LabController.sessions.current {
            resourceStatus.text = SessionText.otherWindow
            running.activateWindow()
            return
        }
        guard guestSessionPhase() == 0 else { return }
        do {let access = try ResourceLibrary.open();let layout = try ResourceLayout.locate(access.root);try GameRenderingAssets.validate(layout)}
        catch {resourceStatus.text = error.localizedDescription;return}
        let game = LabController()
        guard LabController.sessions.claim(game) else { return }
        game.songTest = songTest
        game.songTestTier = tier
        game.attach(to: window)
    }
}

@_silgen_name("pjdv_session_phase") private func guestSessionPhase() -> Int32
@_silgen_name("pjdv_exit_prompt_pending") private func guestExitPrompt() -> Int32
@_silgen_name("pjdv_exit_answer") private func answerGuestExit(_ yes: Int32)
@_silgen_name("pjdv_exit_last_error") private func guestExitError() -> Int32

// Follow the game language; do not use the Mac's language for a Chinese game.
#if targetEnvironment(macCatalyst)
extension HostLaunchController: UIDocumentPickerDelegate {
    private func macLightweightMenu(limit: InternalSceneResolution.Mode) -> UIMenu {
        let preset = MacLightweightGraphics(defaults: .standard, qualityKey: GameRenderProfile.preferenceKey,
                                            stageKey: MacStageHD.preference)
        var items: [UIMenuElement] = [InternalSceneResolution.Mode.original, .hd].filter { $0 <= limit }.map { mode in
            let label = mode == .original ? SessionText.originalSceneResolution : SessionText.internal720
            return UIAction(title: label, identifier: .init("launcher.mac.light.\(mode.rawValue)")) { [weak self] _ in
                guard let self else { return }
                preset.apply(mode, maximum: GameRenderProfile.maximum(for: self.view))
                self.updateExperimentMenu()
                self.updateQualityMenu()
            }
        }
        if preset.canRestore {
            let restore = SessionText.pick("恢复之前的画质", "恢復之前的畫質", "Restore Previous Graphics",
                                           "以前の画質設定に戻す", "이전 그래픽 설정 복원")
            items.append(UIAction(title: restore, image: UIImage(systemName: "arrow.uturn.backward"),
                                  identifier: .init("launcher.mac.light.restore")) { [weak self] _ in
                preset.restore()
                self?.updateExperimentMenu()
                self?.updateQualityMenu()
            })
        }
        return UIMenu(title: SessionText.pick("轻量画质（移动端）", "輕量畫質（行動版）", "Lightweight Graphics (Mobile)",
                                               "軽量画質（モバイル）", "저부하 그래픽 (모바일)"),
                      image: UIImage(systemName: "iphone"), children: items)
    }

    private func macPCMenu(limit: InternalSceneResolution.Mode) -> UIMenu {
        let selection = MacStageHD.Selection()
        let choose = UIAction(title: SessionText.pick("选取 Steam 舞台文件…","選取 Steam 舞台檔案…",
            "Choose Steam stage file…","Steam ステージファイルを選択…","Steam 스테이지 파일 선택…"),
            image: UIImage(systemName: "folder"), identifier: UIAction.Identifier("launcher.mac.chooseStage")) {
            [weak self] _ in self?.chooseMacStage()
        }
        var actions: [UIMenuElement] = []
        if limit >= .balanced {
            let algorithm = UserDefaults.standard.integer(forKey: "macSceneAlgorithm")
            let menuTitle = SessionText.pick("900p 超分策略","900p 超分策略","900p upscaling","900p 超解像","900p 업스케일링")
            var methods = ["MetalFX Spatial",
                SessionText.pick("Temporal · 估算运动（实验）","Temporal · 估算運動（實驗）","Temporal · Estimated motion (experimental)","Temporal · 動き推定（実験）","Temporal · 모션 추정 (실험)"),
                SessionText.pick("动态 810–900p（实验）","動態 810–900p（實驗）","Adaptive 810–900p (experimental)","動的 810–900p（実験）","동적 810–900p (실험)")]
            if #unavailable(macCatalyst 17.4) { methods[1] += " · macOS 14.4+" }
            let options = methods.enumerated().map { index, title in
                var enabled = true
                if #unavailable(macCatalyst 17.4) { enabled = index != 1 }
                return UIAction(title: title, identifier: .init("launcher.mac.fx.\(index)"),
                    attributes: enabled ? [] : .disabled, state: algorithm == index ? .on : .off) { [weak self] _ in
                    UserDefaults.standard.set(index, forKey: "macSceneAlgorithm")
                    UserDefaults.standard.set(true, forKey: "gameSpatialUpscaling")
                    GameRenderProfile.internalResolution.select(.balanced)
                    self?.updateExperimentMenu()
                    self?.updateQualityMenu()
                }
            }
            actions.append(UIMenu(title: menuTitle, children: options))
        }
        actions.append(choose)
        if selection.bookmarkData != nil {
            actions.append(UIAction(title: SessionText.pick("忘记已选文件","忘記已選檔案","Forget selected file",
                "選択を解除","선택한 파일 지우기")) { [weak self] _ in
                MacStageHD.select(bookmarkData: nil)
                UserDefaults.standard.set(false, forKey: MacStageHD.preference)
                self?.updateQualityMenu()
            })
        }
        return UIMenu(title: SessionText.pick("PC 画质（实验）","PC 畫質（實驗）","PC graphics (experimental)",
            "PC 画質（実験）","PC 그래픽 (실험)"), image: UIImage(systemName: "desktopcomputer"), children: actions)
    }

    private func chooseMacStage(activate: Bool = false) {
        let detail = SessionText.pick("选择 Steam 版已解包的 stgpv266.farc。仅影响《ゴーストルール》，舞台 MOD 优先。",
            "選擇 Steam 版已解包的 stgpv266.farc。僅影響《ゴーストルール》，舞台 MOD 優先。",
            "Select the extracted Steam file stgpv266.farc. Only Ghost Rule is affected. Stage mods take priority.",
            "Steam 版の展開済み stgpv266.farc を選択してください。対象はゴーストルールのみです。ステージ MOD を優先します。",
            "Steam에서 추출한 stgpv266.farc를 선택하세요. 고스트 룰에만 적용되며 스테이지 모드가 우선합니다.")
        let alert = UIAlertController(title: "Ghost Rule HD", message: detail, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: L("取消"), style: .cancel))
        alert.addAction(UIAlertAction(title: SessionText.pick("选择文件","選擇檔案","Choose File","ファイルを選択","파일 선택"),
            style: .default) { [weak self] _ in
            let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.data], asCopy: false)
            picker.view.accessibilityIdentifier = activate ? "stage.activate" : "stage.select"
            picker.delegate = self
            self?.present(picker, animated: true)
        })
        present(alert, animated: true)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first else { return }
        let activate = controller.view.accessibilityIdentifier == "stage.activate"
        resourceStatus.text = SessionText.pick("正在验证高清贴图…","正在驗證高畫質貼圖…","Checking HD textures…",
            "HD テクスチャを検証中…","HD 텍스처 확인 중…")
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let data = try? MacStageHD.validatedBookmark(url)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                guard let data else {
                    self.resourceStatus.text = SessionText.pick("文件不匹配或不可读。请选取 Steam 版 stgpv266.farc。",
                        "檔案不符或無法讀取。請選擇 Steam 版 stgpv266.farc。",
                        "File unavailable or incompatible. Select Steam’s stgpv266.farc.",
                        "ファイルを使用できません。Steam 版の stgpv266.farc を選択してください。",
                        "파일을 사용할 수 없습니다. Steam 버전의 stgpv266.farc를 선택하세요.")
                    return
                }
                MacStageHD.select(bookmarkData: data)
                if activate { GameVisualStyle.hd.select() }
                self.updateQualityMenu()
                self.resourceStatus.text = SessionText.pick("高清舞台已就绪 · ゴーストルール","高畫質舞台已就緒 · ゴーストルール",
                    "Ghost Rule HD stage ready","ゴーストルール HD ステージ準備完了","고스트 룰 HD 스테이지 준비 완료")
            }
        }
    }
}
#endif

@MainActor private enum StyleMenu {
    private static func name(_ style: GameVisualStyle) -> String {
        switch style {
        case .original: return "MEGA39’s"
        case .pc: return "Future Tone"
        #if targetEnvironment(macCatalyst)
        case .hd: return "Future Tone HD"
        #endif
        }
    }

    static func make(current: GameVisualStyle? = nil, select: @escaping (GameVisualStyle) -> Void) -> UIMenu {
        let next = GameVisualStyle.selected()
        let label = SessionText.pick("画风", "畫風", "Visual style", "描画スタイル", "그래픽 스타일")
        var title = label + " · " + name(current ?? next)
        if let current, current != next {
            title += " → " + name(next)
        }
        var items: [UIMenuElement] = []
        if current != nil {
            let pending = SessionText.pick("下次进入游戏生效", "下次進入遊戲生效", "Applies next game launch",
                "次回のゲーム起動時に適用", "다음 게임 시작 시 적용")
            items.append(UIAction(title: pending, attributes: .disabled) { _ in })
        }
        for style in GameVisualStyle.allCases {
            var option = name(style)
            var disabled = false
            #if targetEnvironment(macCatalyst)
            if style == .hd {
                option += " · ゴーストルール"
                if !MacStageHD.Selection().configured {
                    disabled = current != nil
                    option += disabled ? SessionText.pick("（请在启动页选取文件）", "（請在啟動頁選取檔案）",
                        " (choose file in launcher)", "（起動時にファイルを選択）", " (시작 화면에서 파일 선택)") : "…"
                }
            }
            #endif
            let prefix = current == nil ? "launcher." : "game."
            items.append(UIAction(title: option, identifier: .init(prefix + "characterMaterial." + style.rawValue),
                attributes: disabled ? .disabled : [], state: style == next ? .on : .off) { _ in select(style) })
        }
        return UIMenu(title: title, image: UIImage(systemName: "paintpalette"), children: items)
    }
}

private enum SessionText {
    static var language: String { AppLanguage.current }
    static func pick(_ cn: String, _ tw: String, _ en: String, _ jp: String, _ kr: String) -> String {
        let l = language.lowercased()
        if l.contains("hant") || l == "tw" { return tw }
        if l.hasPrefix("zh") || l == "cn" { return cn }
        if l.hasPrefix("ja") || l == "jp" { return jp }
        if l.hasPrefix("ko") || l == "kr" { return kr }
        return en
    }
    static var exit: String { pick("退出游戏", "結束遊戲", "Exit Game", "ゲームを終了", "게임 종료") }
    static var cancel: String { pick("取消", "取消", "Cancel", "キャンセル", "취소") }
    static var ok: String { pick("好", "好", "OK", "OK", "확인") }
    static var quality: String { pick("画质", "畫質", "Quality", "画質", "화질") }
    static var autoQuality: String { pick("自动（按设备）", "自動（依裝置）", "Auto (by device)", "自動（端末に合わせる）", "자동 (기기별)") }
    static var standardQuality: String { pick("标准", "標準", "Standard", "標準", "표준") }
    static var highQuality: String { pick("高画质（试验）", "高畫質（試驗）", "High (Experimental)", "高画質（試験）", "고화질 (실험)") }
    static var originalSceneResolution: String { pick("原始内部分辨率", "原始內部解析度", "Original internal resolution", "ゲーム本来の内部解像度", "원본 내부 해상도") }
    static var internal720: String { pick("内部 720p 渲染", "內部 720p 算繪", "Internal 720p Rendering", "内部解像度 720p", "내부 720p 렌더링") }
    static var internal1080: String { pick("内部 1080p 渲染（实验）", "內部 1080p 算繪（實驗）", "Internal 1080p Rendering (Experimental)", "内部解像度 1080p（試験）", "내부 1080p 렌더링 (실험)") }
    static var start: String { pick("启动游戏", "啟動遊戲", "Start Game", "ゲームを開始", "게임 시작") }
    static var otherWindow: String { pick("游戏已在另一个窗口启动", "遊戲已在另一個視窗啟動", "The game is open in another window.", "ゲームは別のウインドウで起動しています", "게임이 다른 창에서 실행 중입니다") }
    static var confirm: String { pick("保存进度并退出游戏？", "儲存進度並結束遊戲？", "Save your progress and exit the game?", "進行状況を保存してゲームを終了しますか？", "진행 상황을 저장하고 게임을 종료하시겠습니까?") }
    static var saving: String { pick("正在保存并结束游戏…", "正在儲存並結束遊戲…", "Saving and closing the game…", "保存して終了しています…", "저장하고 종료하는 중…") }
    static var saved: String { pick("进度已保存，游戏会话已结束", "進度已儲存，遊戲已結束", "Progress saved. Game session closed.", "保存してゲームを終了しました", "저장 후 게임을 종료했습니다") }
    static var exitFailed: String { pick("未能退出游戏", "未能結束遊戲", "Unable to Exit", "終了できませんでした", "종료할 수 없습니다") }
    static var benchmarkExitFailed: String { pick("性能测试暂时无法结束。请重试以返回启动页。", "效能測試暫時無法結束。請重試以返回啟動畫面。", "The performance test could not close. Retry to return to the launcher.", "ベンチマークを終了できませんでした。再試行して起動画面に戻ってください。", "성능 테스트를 종료하지 못했습니다. 다시 시도하여 시작 화면으로 돌아가세요.") }
    static var retryExit: String { pick("重试退出", "重試結束", "Retry Exit", "終了を再試行", "종료 다시 시도") }
    static var saveFailed: String { pick("存档或暂停检查未完成，已恢复游戏。请稍后重试。", "存檔或暫停檢查未完成，已恢復遊戲。請稍後重試。", "The save or pause check did not finish. The game has resumed; please try again.", "保存または停止の確認が完了しませんでした。ゲームに戻りました。", "저장 또는 일시 정지 확인이 완료되지 않아 게임을 재개했습니다.") }
    static var stopFailed: String { pick("会话清理未能完成。为保护存档，暂时无法重新启动；请关闭并重新打开 App。", "遊戲清理未能完成，請關閉並重新開啟 App。", "Session cleanup did not finish. Please close and reopen the app.", "終了処理が完了しませんでした。アプリを開き直してください。", "종료 처리가 완료되지 않았습니다. 앱을 다시 열어 주세요.") }
}

#if targetEnvironment(macCatalyst)
@objc(PJDVMacTermination) private protocol MacTerminationPlugin { static func terminateApplication() }
private enum MacHostTermination {
    static func terminate() -> Bool {
        guard let url = Bundle.main.builtInPlugInsURL?.appendingPathComponent("PJDVMacLifecycle.bundle"),
              let plugin = Bundle(url: url), plugin.load(),
              let entry = plugin.principalClass as? MacTerminationPlugin.Type else {
            NSLog("PJDV normal Mac termination helper unavailable");return false
        }
        entry.terminateApplication();return true
    }
}
#endif
