# Marginalia
AI-native research workspace for immersive reading, linked notes, semantic knowledge management, and contextual AI-assisted research synthesis.

## Current Status

The project is now a buildable native macOS SwiftUI MVP for a local-first research workspace.

Implemented:

- Swift Package executable target: `Marginalia`
- App entry point and shared app state
- Main workspace layout:
  - top command/search bar
  - sidebar
  - reader workspace
  - context panel
  - status bar
- Basic navigation state and placeholder knowledge objects
- Workspace menu commands for toggling panels
- Design tokens for layout, spacing, colors, radii, and typography
- Reusable shell components for icon controls, panel headers, sidebar rows, object rows, section labels, and reader empty states
- Keyboard event monitor and shortcut router
- Searchable command palette via `Cmd+K`
- Vim-style mode switching: `n`, `v`, `a`, `i`, `Esc`
- Navigation shortcuts: `h`/`l` for sections, `j`/`k` for pinned objects
- App shortcuts: `Cmd+1`-`Cmd+4`, `Cmd+Option+S`, `Cmd+Option+0`
- Command palette actions for navigation, pinned documents, panel toggles, mode switching, import placeholder, and AI placeholder
- SwiftData model container
- Persistent models for knowledge objects, collections, tags, notes, annotations, and import records
- Development seeding for the initial local library
- Sidebar, reader header, context panel, command palette, and keyboard navigation wired to persisted knowledge objects
- App-managed local document storage in Application Support
- PDF import via toolbar, command palette, and `Cmd+Shift+I`
- Basic PDFKit reader for imported PDFs
- PDF text extraction during import
- Manual text extraction/re-extraction for selected PDFs
- Local metadata and extracted-text search
- Linked markdown notes for selected knowledge objects
- Markdown export for selected knowledge object metadata, summary, extracted text, and linked notes

## Run Locally

Build:

```sh
swift build
```

Run:

```sh
swift run Marginalia
```

Useful commands:

```text
Cmd+K        Open command palette
Cmd+Shift+I  Import PDF
Cmd+1..5     Navigate Library/Reader/Notes/Search/Imports
j/k          Next/previous library item
h/l          Previous/next workspace section
```

After importing a PDF, open Search and query terms from the document body. Existing imported PDFs can be processed with `Cmd+K` -> `Extract Text From Selected PDF`.
