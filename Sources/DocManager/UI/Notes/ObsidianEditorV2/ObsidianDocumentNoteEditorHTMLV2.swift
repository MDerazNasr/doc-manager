import Foundation

enum ObsidianDocumentNoteEditorHTMLV2 {
    static func makeDocument(initialText: String) -> String {
        let initial = jsStringLiteral(initialText)
        return """
        <!doctype html>
        <html>
        <head>
          <meta charset="utf-8" />
          <meta name="viewport" content="width=device-width, initial-scale=1" />
          <link rel="stylesheet" href="codemirror.min.css" />
          <style>
            :root {
              color-scheme: light dark;
              --bg: #ffffff;
              --text: #1f2328;
              --border: rgba(60, 64, 67, 0.22);
              --line: #8c9098;
              --active: rgba(64, 123, 255, 0.08);
              --selection: rgba(64, 123, 255, 0.18);
              --normal-cursor: rgba(64, 123, 255, 0.34);
              --editor-font-family: Inter, ui-sans-serif, system-ui, -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif;
              --editor-font-size: 15px;
            }
            @media (prefers-color-scheme: dark) {
              :root {
                --bg: #16171b;
                --text: #eceef3;
                --border: rgba(255, 255, 255, 0.12);
                --line: #81889a;
                --active: rgba(124, 156, 245, 0.12);
                --selection: rgba(124, 156, 245, 0.24);
                --normal-cursor: rgba(124, 156, 245, 0.38);
              }
            }
            html, body, #editor {
              height: 100%;
              margin: 0;
              background: var(--bg);
            }
            body {
              overflow: hidden;
              color: var(--text);
            }
            .cm-editor {
              height: 100%;
              background: var(--bg);
              color: var(--text);
              font-size: var(--editor-font-size);
            }
            .cm-scroller {
              font-family: var(--editor-font-family);
              line-height: 1.65;
              padding: 18px 0;
            }
            .cm-content {
              padding: 0 32px 40px 24px;
              caret-color: var(--text);
            }
            .cm-focused { outline: none; }
            .cm-gutters {
              background: var(--bg);
              color: var(--line);
              border-right: 1px solid var(--border);
              padding-right: 6px;
            }
            .cm-activeLineGutter {
              background: transparent;
              color: var(--text);
            }
            .cm-activeLine { background: var(--active); }
            .cm-selectionBackground, .cm-content ::selection {
              background: var(--selection) !important;
            }
            .cm-cursor { border-left-color: var(--text) !important; }
            .cm-editor.cm-focused.cm-fat-cursor .cm-cursor,
            body[data-vim-mode="normal"] .cm-cursor,
            body[data-vim-mode="visual"] .cm-cursor {
              border-left-width: 0 !important;
              background: var(--normal-cursor) !important;
              width: 0.72em !important;
            }
            body[data-vim-mode="insert"] .cm-cursor {
              background: transparent !important;
              width: 0 !important;
              border-left-width: 2px !important;
            }
            .cm-vim-panel { display: none !important; }
          </style>
        </head>
        <body>
          <div id="editor"></div>
          <script src="codemirror.min.js"></script>
          <script src="markdown.min.js"></script>
          <script src="searchcursor.min.js"></script>
          <script src="vim.min.js"></script>
          <script>

            const bridge = (type, payload = {}) => {
              window.webkit?.messageHandlers?.editorBridge?.postMessage({type, ...payload});
            };

            let suppress = false;
            const searchState = {query: ""};
            const editorHost = document.getElementById("editor");
            const cm = CodeMirror(editorHost, {
              value: \(initial),
              mode: "markdown",
              lineNumbers: true,
              lineWrapping: true,
              keyMap: "vim",
              theme: "default",
              indentUnit: 2,
              smartIndent: true,
              autofocus: false,
              matchBrackets: true
            });

            function currentMode() {
              if (cm.state.vim?.insertMode) return "insert";
              if (cm.state.vim?.visualMode) return "visual";
              return "normal";
            }

            function notifyMode() {
              document.body.dataset.vimMode = currentMode();
              bridge("mode", {mode: currentMode()});
            }

            function updateCursor() {
              const cursor = cm.getCursor();
              bridge("cursor", {line: cursor.line + 1, column: cursor.ch + 1});
            }

            function selectedRange() {
              const from = cm.indexFromPos(cm.getCursor("from"));
              const to = cm.indexFromPos(cm.getCursor("to"));
              return {from, to, empty: from === to};
            }

            function replaceSelectionWith(before, after, placeholder = "") {
              const sel = selectedRange();
              const content = sel.empty ? placeholder : cm.getSelection();
              cm.replaceSelection(before + content + after, "around");
              if (sel.empty && placeholder.length > 0) {
                const cursor = cm.getCursor();
                cm.setSelection(
                  {line: cursor.line, ch: cursor.ch - after.length - placeholder.length},
                  {line: cursor.line, ch: cursor.ch - after.length}
                );
              }
            }

            function lineRangeForSelection() {
              const from = cm.getCursor("from");
              const to = cm.getCursor("to");
              return {fromLine: from.line, toLine: to.line};
            }

            function transformSelectedLines(transform) {
              const range = lineRangeForSelection();
              const lines = [];
              for (let number = range.fromLine; number <= range.toLine; number++) {
                lines.push(cm.getLine(number));
              }
              const replacement = transform(lines).join("\\n");
              const fromPos = {line: range.fromLine, ch: 0};
              const toPos = {line: range.toLine, ch: cm.getLine(range.toLine).length};
              cm.replaceRange(replacement, fromPos, toPos);
            }

            function setHeading(style) {
              const prefix = style === "heading" ? "# " : style === "subheading" ? "## " : style === "title" ? "# " : "";
              transformSelectedLines(lines => lines.map(line => {
                const bare = line.replace(/^#{1,6}\\s+/, "");
                return prefix ? prefix + bare : bare;
              }));
            }

            function makeList(kind) {
              transformSelectedLines(lines => lines.map((line, index) => {
                const bare = line.replace(/^([-*]\\s|\\d+\\.\\s|\\[ \\]\\s)/, "");
                switch (kind) {
                  case "bulletedList": return "- " + bare;
                  case "numberedList": return `${index + 1}. ` + bare;
                  case "checklist": return "[ ] " + bare;
                  default: return line;
                }
              }));
            }

            function indentLines(amount) {
              transformSelectedLines(lines => lines.map(line => amount > 0 ? "  " + line : line.replace(/^ {1,2}/, "")));
            }

            function clearFormatting() {
              const selection = cm.somethingSelected();
              const source = selection ? cm.getSelection() : cm.getLine(cm.getCursor().line);
              const cleaned = source
                .replace(/\\*\\*(.*?)\\*\\*/g, "$1")
                .replace(/\\*(.*?)\\*/g, "$1")
                .replace(/<u>(.*?)<\\/u>/g, "$1")
                .replace(/<div[^>]*>(.*?)<\\/div>/g, "$1")
                .replace(/\\[(.*?)\\]\\((.*?)\\)/g, "$1")
                .replace(/^([-*]\\s|\\d+\\.\\s|\\[ \\]\\s)/gm, "");
              if (!selection) {
                const line = cm.getCursor().line;
                cm.replaceRange(cleaned, {line, ch: 0}, {line, ch: cm.getLine(line).length});
              } else {
                cm.replaceSelection(cleaned);
              }
            }

            function insertLink() {
              const selectedText = cm.somethingSelected() ? cm.getSelection() : "link text";
              const url = window.prompt("Link URL", "https://");
              if (!url) return;
              cm.replaceSelection(`[${selectedText}](${url})`, "around");
            }

            function findNext() {
              const query = window.prompt("Find", searchState.query || "");
              if (!query) return;
              searchState.query = query;
              const cursor = cm.getSearchCursor(query, cm.getCursor());
              if (cursor.findNext() || cursor.findNext()) {
                cm.setSelection(cursor.from(), cursor.to());
                cm.focus();
              }
            }

            function alignBlock(value) {
              const content = cm.somethingSelected() ? cm.getSelection() : cm.getLine(cm.getCursor().line);
              cm.replaceSelection(`<div align="${value}">${content}</div>`, "around");
            }

            function runCommand(name, payload = {}) {
              switch (name) {
                case "undo": cm.undo(); break;
                case "redo": cm.redo(); break;
                case "find": findNext(); break;
                case "bold": replaceSelectionWith("**", "**", "bold"); break;
                case "italic": replaceSelectionWith("*", "*", "italic"); break;
                case "underline": replaceSelectionWith("<u>", "</u>", "underline"); break;
                case "link": insertLink(); break;
                case "style": setHeading(payload.value || "body"); break;
                case "bulletedList":
                case "numberedList":
                case "checklist": makeList(name); break;
                case "indent": indentLines(1); break;
                case "outdent": indentLines(-1); break;
                case "clearFormatting": clearFormatting(); break;
                case "align": alignBlock(payload.value || "left"); break;
              }
              updateCursor();
              notifyMode();
            }

            function focusEditor(mode = "normal") {
              cm.focus();
              if (mode === "insert") {
                if (currentMode() !== "insert") {
                  CodeMirror.Vim.handleKey(cm, "i");
                }
              } else if (currentMode() === "insert") {
                CodeMirror.Vim.exitInsertMode(cm);
              }
              notifyMode();
            }

            cm.on("vim-mode-change", () => notifyMode());
            cm.on("cursorActivity", () => updateCursor());
            cm.on("changes", () => {
              if (!suppress) {
                bridge("change", {text: cm.getValue()});
              }
              updateCursor();
            });
            cm.on("focus", () => bridge("focus"));
            cm.on("blur", () => bridge("blur"));

            updateCursor();
            notifyMode();
            bridge("ready");

            window.marginaliaSetText = (text) => {
              if (cm.getValue() === text) return;
              suppress = true;
              const cursor = cm.getCursor();
              cm.setValue(text);
              cm.setCursor(cursor);
              suppress = false;
              updateCursor();
            };

            window.marginaliaFocusEditor = (mode = "normal") => focusEditor(mode);
            window.marginaliaSetZoom = (scale) => { editorHost.style.zoom = scale; };
            window.marginaliaSetEditorFont = (family, size) => {
              if (family) document.documentElement.style.setProperty("--editor-font-family", family);
              if (size) document.documentElement.style.setProperty("--editor-font-size", `${size}px`);
            };
            window.marginaliaRunCommand = runCommand;
          </script>
        </body>
        </html>
        """
    }

    static func jsStringLiteral(_ value: String) -> String {
        let escaped = value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "")
            .replacingOccurrences(of: "\u{2028}", with: "\\u2028")
            .replacingOccurrences(of: "\u{2029}", with: "\\u2029")
        return "\"\(escaped)\""
    }
}
