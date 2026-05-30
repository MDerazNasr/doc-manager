import SwiftUI
import WebKit

struct ObsidianDocumentNoteWebViewV2: NSViewRepresentable {
    @Binding var text: String
    @Binding var zoomScale: CGFloat
    @Binding var fontFamily: ObsidianEditorFontFamilyV2
    @Binding var fontSize: CGFloat
    let focusRequestID: Int
    let focusMode: DocumentEditorFocusMode
    let command: ObsidianEditorCommandV2?
    let commandSerial: Int
    let onCursorChange: (Int, Int) -> Void
    let onModeChange: (DocumentEditorMode) -> Void
    let onFocusChanged: (Bool) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(
            text: $text,
            onCursorChange: onCursorChange,
            onModeChange: onModeChange,
            onFocusChanged: onFocusChanged
        )
    }

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        let controller = WKUserContentController()
        controller.add(context.coordinator, name: "editorBridge")
        configuration.userContentController = controller
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.setValue(false, forKey: "drawsBackground")
        webView.navigationDelegate = context.coordinator
        context.coordinator.webView = webView
        webView.loadHTMLString(
            ObsidianDocumentNoteEditorHTMLV2.makeDocument(initialText: text),
            baseURL: Bundle.module.resourceURL
        )
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        context.coordinator.webView = webView
        context.coordinator.apply(text: text, zoomScale: zoomScale, fontFamily: fontFamily, fontSize: fontSize)

        if context.coordinator.lastFocusRequestID != focusRequestID {
            context.coordinator.lastFocusRequestID = focusRequestID
            context.coordinator.pendingFocusMode = focusMode
            context.coordinator.applyPendingFocus()
        }

        if let command, context.coordinator.lastCommandSerial != commandSerial {
            context.coordinator.lastCommandSerial = commandSerial
            context.coordinator.run(command: command)
        }
    }

    static func dismantleNSView(_ nsView: WKWebView, coordinator: Coordinator) {
        nsView.configuration.userContentController.removeScriptMessageHandler(forName: "editorBridge")
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        @Binding var text: String
        let onCursorChange: (Int, Int) -> Void
        let onModeChange: (DocumentEditorMode) -> Void
        let onFocusChanged: (Bool) -> Void
        weak var webView: WKWebView?
        var lastFocusRequestID = 0
        var lastCommandSerial = 0
        var lastRenderedText: String
        var lastZoomScale: CGFloat = 1.0
        var lastFontFamily: ObsidianEditorFontFamilyV2 = .system
        var lastFontSize: CGFloat = 15
        var isReady = false
        var pendingFocusMode: DocumentEditorFocusMode?

        init(
            text: Binding<String>,
            onCursorChange: @escaping (Int, Int) -> Void,
            onModeChange: @escaping (DocumentEditorMode) -> Void,
            onFocusChanged: @escaping (Bool) -> Void
        ) {
            _text = text
            self.onCursorChange = onCursorChange
            self.onModeChange = onModeChange
            self.onFocusChanged = onFocusChanged
            self.lastRenderedText = text.wrappedValue
        }

        func apply(text: String, zoomScale: CGFloat, fontFamily: ObsidianEditorFontFamilyV2, fontSize: CGFloat) {
            guard isReady else {
                lastRenderedText = text
                lastZoomScale = zoomScale
                lastFontFamily = fontFamily
                lastFontSize = fontSize
                return
            }

            if lastRenderedText != text {
                lastRenderedText = text
                evaluate("window.marginaliaSetText(\(ObsidianDocumentNoteEditorHTMLV2.jsStringLiteral(text)));")
            }

            if lastZoomScale != zoomScale {
                lastZoomScale = zoomScale
                evaluate("window.marginaliaSetZoom(\(zoomScale));")
            }

            if lastFontFamily != fontFamily || lastFontSize != fontSize {
                lastFontFamily = fontFamily
                lastFontSize = fontSize
                evaluate("window.marginaliaSetEditorFont(\(ObsidianDocumentNoteEditorHTMLV2.jsStringLiteral(fontFamily.cssValue)), \(fontSize));")
            }
        }

        func applyPendingFocus() {
            guard isReady, let pendingFocusMode else { return }
            let mode = pendingFocusMode == .insert ? "insert" : "normal"
            evaluate("window.marginaliaFocusEditor('\(mode)');")
            self.pendingFocusMode = nil
        }

        func run(command: ObsidianEditorCommandV2) {
            guard isReady else { return }
            evaluate(command.javaScript)
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.name == "editorBridge",
                  let payload = message.body as? [String: Any],
                  let type = payload["type"] as? String else {
                return
            }

            switch type {
            case "ready":
                isReady = true
                apply(text: text, zoomScale: lastZoomScale, fontFamily: lastFontFamily, fontSize: lastFontSize)
                applyPendingFocus()
            case "change":
                if let value = payload["text"] as? String, value != text {
                    text = value
                    lastRenderedText = value
                }
            case "cursor":
                onCursorChange(payload["line"] as? Int ?? 1, payload["column"] as? Int ?? 1)
            case "focus":
                onFocusChanged(true)
            case "blur":
                onFocusChanged(false)
            case "mode":
                switch payload["mode"] as? String ?? "normal" {
                case "insert": onModeChange(.insert)
                case "visual": onModeChange(.visual)
                default: onModeChange(.normal)
                }
            default:
                break
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            isReady = true
            apply(text: text, zoomScale: lastZoomScale, fontFamily: lastFontFamily, fontSize: lastFontSize)
            applyPendingFocus()
        }

        private func evaluate(_ script: String) {
            webView?.evaluateJavaScript(script)
        }
    }
}
