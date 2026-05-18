import AppKit

@MainActor
enum TextInputFocusDetector {
    static var isTextInputActive: Bool {
        guard let firstResponder = NSApp.keyWindow?.firstResponder else {
            return false
        }

        if firstResponder is NSTextView ||
            firstResponder is NSTextField ||
            firstResponder is NSSearchField {
            return true
        }

        let responderType = String(describing: type(of: firstResponder))
        return responderType.contains("FieldEditor") ||
            responderType.contains("TextInput") ||
            responderType.contains("TextField")
    }
}
