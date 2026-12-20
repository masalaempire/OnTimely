import AppKit
import Carbon.HIToolbox
import Foundation
import Observation

enum QuickAddShortcut: String, CaseIterable {
    case controlShiftSpace, controlOptionN, controlOptionT, off

    var label: String {
        switch self {
        case .controlShiftSpace: "⌃⇧Space"
        case .controlOptionN: "⌃⌥N"
        case .controlOptionT: "⌃⌥T"
        case .off: "Off"
        }
    }

    fileprivate var combination: (key: UInt32, modifiers: UInt32)? {
        switch self {
        case .controlShiftSpace: (UInt32(kVK_Space), UInt32(controlKey | shiftKey))
        case .controlOptionN: (UInt32(kVK_ANSI_N), UInt32(controlKey | optionKey))
        case .controlOptionT: (UInt32(kVK_ANSI_T), UInt32(controlKey | optionKey))
        case .off: nil
        }
    }
}

private let quickAddSignature: UInt32 = 0x4F545141 // OTQA

/// Handle only the registered shortcut. No keyboard monitor or global event tap.
private func quickAddKeyPressed(_ next: EventHandlerCallRef?, _ event: EventRef?,
                                _ context: UnsafeMutableRawPointer?) -> OSStatus {
    guard let event else { return OSStatus(eventNotHandledErr) }
    var key = EventHotKeyID()
    let result = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                   EventParamType(typeEventHotKeyID), nil,
                                   numericCast(MemoryLayout<EventHotKeyID>.size), nil, &key)
    guard result == noErr, key.signature == quickAddSignature else { return OSStatus(eventNotHandledErr) }
    let id = key.id
    Task { @MainActor in AppDelegate.runtime?.quickAdd?.handlePress(id) }
    return noErr
}

/// Lives as long as the application, including when the main window is closed.
@MainActor @Observable
final class QuickAddController {
    private static let defaultsKey = "quickAddShortcut"
    private let store: TaskStore
    private(set) var shortcut: QuickAddShortcut
    private(set) var shortcutError: String?
    @ObservationIgnored private var registration: EventHotKeyRef?
    @ObservationIgnored private var eventHandler: EventHandlerRef?
    @ObservationIgnored private var registrationID: UInt32 = 0
    @ObservationIgnored private var panel: QuickAddPanel?

    init(store: TaskStore) {
        self.store = store
        let saved = UserDefaults.standard.string(forKey: Self.defaultsKey)
        shortcut = saved.flatMap(QuickAddShortcut.init(rawValue:)) ?? .controlShiftSpace
    }

    func selectShortcut(_ choice: QuickAddShortcut) {
        shortcut = choice
        UserDefaults.standard.set(choice.rawValue, forKey: Self.defaultsKey)
        registerShortcut()
    }

    func registerShortcut() {
        unregisterShortcut()
        shortcutError = nil
        guard let combination = shortcut.combination else { return }
        let target = GetApplicationEventTarget()
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        guard InstallEventHandler(target, quickAddKeyPressed, 1, &type, nil, &eventHandler) == noErr else {
            shortcutError = "Quick Add couldn’t start. Try again."
            return
        }

        registrationID &+= 1
        let key = EventHotKeyID(signature: quickAddSignature, id: registrationID)
        let result = RegisterEventHotKey(combination.key, combination.modifiers, key, target,
                                         OptionBits(kEventHotKeyExclusive), &registration)
        if result != noErr {
            unregisterShortcut()
            shortcutError = "\(shortcut.label) is unavailable. Choose another shortcut or try again."
        }
    }

    func unregisterShortcut() {
        if let registration { UnregisterEventHotKey(registration) }
        if let eventHandler { RemoveEventHandler(eventHandler) }
        registration = nil
        eventHandler = nil
    }

    fileprivate func handlePress(_ id: UInt32) {
        guard registration != nil, id == registrationID else { return }
        if let panel, panel.isVisible { panel.orderOut(nil) }
        else { show() }
    }

    func show() {
        if panel == nil { panel = QuickAddPanel(store: store) }
        panel?.present()
    }
}
