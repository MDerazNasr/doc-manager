import AppKit

@MainActor
protocol KeyboardInputModeAware: AnyObject {
    var countsAsTextInput: Bool { get }
}

@MainActor
enum TextInputFocusDetector {
    static var isTextInputActive: Bool {
        guard let firstResponder = AppKitResponderBridge.firstResponder else {
            return false
        }

        if let aware = firstResponder as? KeyboardInputModeAware {
            return aware.countsAsTextInput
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
