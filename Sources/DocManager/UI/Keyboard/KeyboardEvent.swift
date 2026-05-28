import AppKit

struct KeyboardEvent {
    let characters: String
    let rawCharacters: String
    let keyCode: UInt16
    let modifiers: NSEvent.ModifierFlags

    init(nsEvent: NSEvent) {
        characters = nsEvent.charactersIgnoringModifiers?.lowercased() ?? ""
        rawCharacters = nsEvent.characters ?? ""
        keyCode = nsEvent.keyCode
        modifiers = nsEvent.modifierFlags.intersection(.deviceIndependentFlagsMask)
    }

    init(
        characters: String,
        rawCharacters: String,
        keyCode: UInt16,
        modifiers: NSEvent.ModifierFlags
    ) {
        self.characters = characters
        self.rawCharacters = rawCharacters
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    static func test(
        _ characters: String = "",
        keyCode: UInt16,
        modifiers: NSEvent.ModifierFlags = []
    ) -> KeyboardEvent {
        KeyboardEvent(
            characters: characters.lowercased(),
            rawCharacters: characters,
            keyCode: keyCode,
            modifiers: modifiers
        )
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
