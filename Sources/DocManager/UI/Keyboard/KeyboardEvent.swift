import AppKit

struct KeyboardEvent {
    let characters: String
    let keyCode: UInt16
    let modifiers: NSEvent.ModifierFlags

    init(nsEvent: NSEvent) {
        characters = nsEvent.charactersIgnoringModifiers?.lowercased() ?? ""
        keyCode = nsEvent.keyCode
        modifiers = nsEvent.modifierFlags.intersection(.deviceIndependentFlagsMask)
    }

    var hasCommand: Bool {
        modifiers.contains(.command)
    }

    var hasOption: Bool {
        modifiers.contains(.option)
    }

    var hasControl: Bool {
        modifiers.contains(.control)
    }

    var hasShift: Bool {
        modifiers.contains(.shift)
    }

    var hasOnlyShiftOrNoModifiers: Bool {
        modifiers.subtracting(.shift).isEmpty
    }
}
