import AppKit
import Carbon.HIToolbox

enum PanelInput: Equatable {
    case arrow(Direction), undo, cancel

    init(keyCode: Int) {
        switch keyCode {
        case kVK_UpArrow: self = .arrow(.up)
        case kVK_DownArrow: self = .arrow(.down)
        case kVK_LeftArrow: self = .arrow(.left)
        case kVK_RightArrow: self = .arrow(.right)
        case kVK_Delete, kVK_ForwardDelete: self = .undo
        default: self = .cancel
        }
    }
}

/// The app stays inactive. Only this temporary key window gets the arrow events.
final class InputPanel: NSPanel {
    var receive: ((PanelInput) -> Void)?
    var lostFocus: (() -> Void)?
    private let shortcutFlags: NSEvent.ModifierFlags = [.command, .option, .control, .shift]
    private var rollingModifiers: NSEvent.ModifierFlags = []
    override var canBecomeKey: Bool { receive != nil }
    override var canBecomeMain: Bool { false }

    init() {
        super.init(contentRect: .zero, styleMask: [.nonactivatingPanel, .borderless],
                   backing: .buffered, defer: true)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isFloatingPanel = true
        becomesKeyOnlyIfNeeded = false
        isMovable = false
        ignoresMouseEvents = true
        level = .floating
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .canJoinAllApplications, .transient, .ignoresCycle]
    }

    override func becomeKey() {
        super.becomeKey()
        // Fast typists may press the first arrow before releasing the summon chord.
        rollingModifiers = NSEvent.modifierFlags.intersection(shortcutFlags)
    }

    override func resignKey() {
        super.resignKey()
        lostFocus?()
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .flagsChanged || event.type == .keyDown {
            rollingModifiers.formIntersection(event.modifierFlags)
        }
        guard event.type == .keyDown, let receive else {
            super.sendEvent(event)
            return
        }
        guard !event.isARepeat else { return }
        guard event.modifierFlags.intersection(shortcutFlags).isSubset(of: rollingModifiers) else {
            receive(.cancel)
            return
        }
        receive(PanelInput(keyCode: Int(event.keyCode)))
    }
}
