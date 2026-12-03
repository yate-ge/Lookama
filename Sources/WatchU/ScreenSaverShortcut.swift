import AppKit
import Carbon.HIToolbox

struct ScreenSaverShortcut: Codable, Equatable {
    var keyCode: UInt32
    var modifiers: UInt
    var key: String

    static let allowedModifiers: NSEvent.ModifierFlags = [.control, .option, .shift, .command]

    var flags: NSEvent.ModifierFlags { NSEvent.ModifierFlags(rawValue: modifiers) }

    var symbols: [String] {
        var result: [String] = []
        if flags.contains(.control) { result.append("⌃") }
        if flags.contains(.option) { result.append("⌥") }
        if flags.contains(.shift) { result.append("⇧") }
        if flags.contains(.command) { result.append("⌘") }
        return result + [key]
    }

    var carbonModifiers: UInt32 {
        var result: UInt32 = 0
        if flags.contains(.control) { result |= UInt32(controlKey) }
        if flags.contains(.option) { result |= UInt32(optionKey) }
        if flags.contains(.shift) { result |= UInt32(shiftKey) }
        if flags.contains(.command) { result |= UInt32(cmdKey) }
        return result
    }

    static func isAcceptable(_ flags: NSEvent.ModifierFlags, keyCode: Int) -> Bool {
        !flags.intersection([.command, .control, .option]).isEmpty || functionKeys.contains(keyCode)
    }

    static let functionKeys: Set<Int> = [
        kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
        kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20,
    ]

    init(keyCode: UInt32, modifiers: NSEvent.ModifierFlags, key: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers.intersection(Self.allowedModifiers).rawValue
        self.key = key
    }

    init?(event: NSEvent) {
        let flags = event.modifierFlags.intersection(Self.allowedModifiers)
        guard Self.isAcceptable(flags, keyCode: Int(event.keyCode)), let key = Self.keyName(for: event) else { return nil }
        self.init(keyCode: UInt32(event.keyCode), modifiers: flags, key: key)
    }

    private static let specialKeys: [Int: String] = [
        kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦",
        kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
        kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟",
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6",
        kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12",
        kVK_F13: "F13", kVK_F14: "F14", kVK_F15: "F15", kVK_F16: "F16", kVK_F17: "F17", kVK_F18: "F18",
        kVK_F19: "F19", kVK_F20: "F20",
    ]

    private static func keyName(for event: NSEvent) -> String? {
        let code = Int(event.keyCode)
        if code == kVK_Escape { return nil }
        if let name = specialKeys[code] { return name }
        guard let characters = event.characters(byApplyingModifiers: []),
              let first = characters.first, !first.isWhitespace, !first.isNewline else { return nil }
        return String(first).uppercased()
    }
}

extension ScreenSaverShortcut {
    private static let carbonModifierMask = UInt32(cmdKey | shiftKey | optionKey | controlKey)

    func isTaken(bySystem hotKeys: [(keyCode: UInt32, modifiers: UInt32)]) -> Bool {
        hotKeys.contains { $0.keyCode == keyCode && $0.modifiers & Self.carbonModifierMask == carbonModifiers }
    }

    static func systemHotKeys() -> [(keyCode: UInt32, modifiers: UInt32)] {
        var unmanaged: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&unmanaged) == noErr,
              let entries = unmanaged?.takeRetainedValue() as? [[String: Any]] else { return [] }
        return entries.compactMap { entry in
            guard (entry[kHISymbolicHotKeyEnabled as String] as? Bool) == true,
                  let code = entry[kHISymbolicHotKeyCode as String] as? Int,
                  let modifiers = entry[kHISymbolicHotKeyModifiers as String] as? Int else { return nil }
            return (UInt32(code), UInt32(modifiers))
        }
    }

    func menuItemTitle(in menu: NSMenu?) -> String? {
        guard let menu else { return nil }
        for item in menu.items {
            if let title = menuItemTitle(in: item.submenu) { return title }
            let equivalent = item.keyEquivalent
            guard !equivalent.isEmpty else { continue }
            var mask = item.keyEquivalentModifierMask.intersection(Self.allowedModifiers)
            if equivalent != equivalent.lowercased() { mask.insert(.shift) }
            if equivalent.lowercased() == key.lowercased(), mask == flags { return item.title }
        }
        return nil
    }
}

@MainActor
final class ScreenSaverShortcutController: ObservableObject {
    private static let defaultsKey = "watchu.screenSaver.shortcut"
    private static let signature: OSType = 0x5743_4855

    @Published private(set) var shortcut: ScreenSaverShortcut?
    @Published private(set) var isRecording = false
    @Published private(set) var error: AppMessage?

    private let defaults: UserDefaults
    private var action: (() -> Void)?
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private var monitor: Any?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        shortcut = StoredJSON.decode(ScreenSaverShortcut.self, forKey: Self.defaultsKey, in: defaults)
    }

    func activate(action: @escaping () -> Void) {
        self.action = action
        installHandler()
        if let shortcut, register(shortcut) != noErr {
            error = AppMessage("saver.shortcut.taken")
        }
    }

    func startRecording() {
        guard !isRecording else { return }
        isRecording = true
        error = nil
        unregister()
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown]) { [weak self] event in
            guard let self, self.isRecording else { return event }
            if event.type == .leftMouseDown {
                self.cancelRecording()
                return event
            }
            self.handleRecording(event)
            return nil
        }
    }

    func cancelRecording() {
        guard isRecording else { return }
        stopMonitoring()
        error = nil
        if let shortcut, action != nil, register(shortcut) != noErr {
            error = AppMessage("saver.shortcut.taken")
        }
    }

    func clear() {
        stopMonitoring()
        unregister()
        shortcut = nil
        error = nil
        defaults.removeObject(forKey: Self.defaultsKey)
    }

    private func handleRecording(_ event: NSEvent) {
        let bare = event.modifierFlags.intersection(ScreenSaverShortcut.allowedModifiers).isEmpty
        switch Int(event.keyCode) {
        case kVK_Escape where bare, kVK_Tab where bare:
            cancelRecording()
            return
        case kVK_Delete where bare, kVK_ForwardDelete where bare:
            clear()
            return
        default:
            break
        }
        guard let candidate = ScreenSaverShortcut(event: event) else {
            NSSound.beep()
            return
        }
        if let title = candidate.menuItemTitle(in: NSApp.mainMenu) {
            error = AppMessage("saver.shortcut.taken_by_menu", title)
            return
        }
        if candidate.isTaken(bySystem: ScreenSaverShortcut.systemHotKeys()) {
            error = AppMessage("saver.shortcut.taken_by_system")
            return
        }
        if action != nil, register(candidate) != noErr {
            error = AppMessage("saver.shortcut.taken")
            return
        }
        stopMonitoring()
        shortcut = candidate
        error = nil
        if let data = try? JSONEncoder().encode(candidate) {
            defaults.set(data, forKey: Self.defaultsKey)
        }
    }

    private func stopMonitoring() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        isRecording = false
    }

    fileprivate func fire() {
        guard !isRecording else { return }
        action?()
    }

    private func installHandler() {
        guard handler == nil else { return }
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let callback: EventHandlerUPP = { _, _, userData in
            guard let userData else { return OSStatus(eventNotHandledErr) }
            let controller = Unmanaged<ScreenSaverShortcutController>.fromOpaque(userData).takeUnretainedValue()
            MainActor.assumeIsolated { controller.fire() }
            return noErr
        }
        InstallEventHandler(GetApplicationEventTarget(), callback, 1, &eventType,
                            Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    @discardableResult
    private func register(_ shortcut: ScreenSaverShortcut) -> OSStatus {
        unregister()
        var reference: EventHotKeyRef?
        let status = RegisterEventHotKey(shortcut.keyCode, shortcut.carbonModifiers,
                                         EventHotKeyID(signature: Self.signature, id: 1),
                                         GetApplicationEventTarget(), 0, &reference)
        if status == noErr { hotKey = reference }
        return status
    }

    private func unregister() {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        hotKey = nil
    }
}
