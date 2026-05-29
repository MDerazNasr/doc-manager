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
          <script type="module">
            import {EditorState} from "https://esm.sh/@codemirror/state@6.4.1";
            import {EditorView, keymap, lineNumbers, highlightActiveLine, drawSelection, highlightActiveLineGutter} from "https://esm.sh/@codemirror/view@6.27.0";
            import {defaultHighlightStyle, syntaxHighlighting, indentOnInput, bracketMatching} from "https://esm.sh/@codemirror/language@6.11.0";
            import {history, defaultKeymap, historyKeymap, indentWithTab, undo, redo} from "https://esm.sh/@codemirror/commands@6.8.0";
            import {markdown} from "https://esm.sh/@codemirror/lang-markdown@6.3.0";
            import {vim, Vim, getCM} from "https://esm.sh/@replit/codemirror-vim@6.2.1";

            const bridge = (type, payload = {}) => {
              window.webkit?.messageHandlers?.editorBridge?.postMessage({type, ...payload});
            };

            let suppress = false;
            const searchState = {query: ""};

            const state = EditorState.create({
              doc: \(initial),
              extensions: [
                lineNumbers(),
                highlightActiveLineGutter(),
                drawSelection(),
                history(),
                indentOnInput(),
                bracketMatching(),
                highlightActiveLine(),
                syntaxHighlighting(defaultHighlightStyle, {fallback: true}),
                markdown(),
                vim(),
                EditorView.lineWrapping,
                keymap.of([...defaultKeymap, ...historyKeymap, indentWithTab]),
                EditorView.updateListener.of((update) => {
                  if (update.docChanged && !suppress) {
                    bridge("change", {text: update.state.doc.toString()});
                  }
                  if (update.docChanged || update.selectionSet) {
                    updateCursor(update.view);
                  }
                  if (update.focusChanged) {
                    bridge(update.view.hasFocus ? "focus" : "blur");
                  }
                })
              ]
            });

            const view = new EditorView({
              state,
              parent: document.getElementById("editor")
            });
            const cm = getCM(view);

            function currentMode() {
              if (cm?.state?.vim?.insertMode) return "insert";
              if (cm?.state?.vim?.visualMode) return "visual";
              return "normal";
            }

            function notifyMode() {
              document.body.dataset.vimMode = currentMode();
              bridge("mode", {mode: currentMode()});
            }

            function updateCursor(view) {
              const pos = view.state.selection.main.head;
              const line = view.state.doc.lineAt(pos);
              bridge("cursor", {line: line.number, column: pos - line.from + 1});
            }

            function selectedRange() {
              const sel = view.state.selection.main;
              return {from: sel.from, to: sel.to, empty: sel.empty};
            }

            function setSelection(from, to) {
              view.dispatch({selection: {anchor: from, head: to}});
            }

            function replaceRange(from, to, insert) {
              view.dispatch({changes: {from, to, insert}});
            }

            function replaceSelectionWith(before, after, placeholder = "") {
              const sel = selectedRange();
              const content = sel.empty ? placeholder : view.state.sliceDoc(sel.from, sel.to);
              replaceRange(sel.from, sel.to, before + content + after);
              if (sel.empty && placeholder.length > 0) {
                setSelection(sel.from + before.length, sel.from + before.length + placeholder.length);
              }
            }

            function lineRangeForSelection() {
              const sel = selectedRange();
              const fromLine = view.state.doc.lineAt(sel.from);
              const toLine = view.state.doc.lineAt(sel.to);
              return {fromLine, toLine, from: fromLine.from, to: toLine.to};
            }

            function transformSelectedLines(transform) {
              const range = lineRangeForSelection();
              const lines = [];
              for (let number = range.fromLine.number; number <= range.toLine.number; number++) {
                lines.push(view.state.doc.line(number).text);
              }
              replaceRange(range.from, range.to, transform(lines).join("\\n"));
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
              const sel = selectedRange();
              const source = sel.empty ? view.state.doc.lineAt(sel.from).text : view.state.sliceDoc(sel.from, sel.to);
              const cleaned = source
                .replace(/\\*\\*(.*?)\\*\\*/g, "$1")
                .replace(/\\*(.*?)\\*/g, "$1")
                .replace(/<u>(.*?)<\\/u>/g, "$1")
                .replace(/<div[^>]*>(.*?)<\\/div>/g, "$1")
                .replace(/\\[(.*?)\\]\\((.*?)\\)/g, "$1")
                .replace(/^([-*]\\s|\\d+\\.\\s|\\[ \\]\\s)/gm, "");
              if (sel.empty) {
                const line = view.state.doc.lineAt(sel.from);
                replaceRange(line.from, line.to, cleaned);
              } else {
                replaceRange(sel.from, sel.to, cleaned);
              }
            }

            function insertLink() {
              const sel = selectedRange();
              const selectedText = sel.empty ? "link text" : view.state.sliceDoc(sel.from, sel.to);
              const url = window.prompt("Link URL", "https://");
              if (!url) return;
              replaceRange(sel.from, sel.to, `[${selectedText}](${url})`);
            }

            function findNext() {
              const query = window.prompt("Find", searchState.query || "");
              if (!query) return;
              searchState.query = query;
              const doc = view.state.doc.toString().toLowerCase();
              const start = view.state.selection.main.to;
              let index = doc.indexOf(query.toLowerCase(), start);
              if (index === -1) index = doc.indexOf(query.toLowerCase(), 0);
              if (index === -1) return;
              setSelection(index, index + query.length);
              view.focus();
            }

            function alignBlock(value) {
              const sel = selectedRange();
              const content = sel.empty ? view.state.doc.lineAt(sel.from).text : view.state.sliceDoc(sel.from, sel.to);
              replaceRange(sel.from, sel.to, `<div align="${value}">${content}</div>`);
            }

            function runCommand(name, payload = {}) {
              switch (name) {
                case "undo": undo(view); break;
                case "redo": redo(view); break;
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
              updateCursor(view);
              notifyMode();
            }

            function focusEditor(mode = "normal") {
              view.focus();
              if (!cm) return;
              if (mode === "insert") {
                if (currentMode() !== "insert") {
                  Vim.handleKey(cm, "i");
                }
              } else if (currentMode() === "insert") {
                Vim.exitInsertMode(cm);
              }
              notifyMode();
            }

            if (cm) {
              cm.on("vim-mode-change", () => notifyMode());
            }

            updateCursor(view);
            notifyMode();
            bridge("ready");

            window.marginaliaSetText = (text) => {
              if (view.state.doc.toString() === text) return;
              suppress = true;
              view.dispatch({changes: {from: 0, to: view.state.doc.length, insert: text}});
              suppress = false;
              updateCursor(view);
            };

            window.marginaliaFocusEditor = (mode = "normal") => focusEditor(mode);
            window.marginaliaSetZoom = (scale) => { view.dom.style.zoom = scale; };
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
