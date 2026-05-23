import AppKit

@MainActor
enum AppKitResponderBridge {
    static var firstResponder: NSResponder? {
        NSApplication.shared.keyWindow?.firstResponder
    }

    static func clearFirstResponder() {
        NSApplication.shared.keyWindow?.makeFirstResponder(nil)
    }
}
