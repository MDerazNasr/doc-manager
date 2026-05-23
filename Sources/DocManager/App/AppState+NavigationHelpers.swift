import Foundation

@MainActor
extension AppState {
    func exitToNavigationMode() {
        commandPaletteVisible = false
        commandPaletteFocused = false
        activeMode = .navigation
        statusMessage = "Navigation mode"
    }

    func selectNextSection() {
        selectSection(offset: 1)
    }

    func selectPreviousSection() {
        selectSection(offset: -1)
    }

    func selectNextKnowledgeObject(in objects: [KnowledgeObject]) {
        selectKnowledgeObject(offset: 1, in: objects)
    }

    func selectPreviousKnowledgeObject(in objects: [KnowledgeObject]) {
        selectKnowledgeObject(offset: -1, in: objects)
    }

    var keyboardNavigableTabs: [SelectionWorkItem] {
        selectionWorkItems.filter { item in
            item.kind == .documentNote || item.kind == .explanation || item.kind == .documentChat
        }
    }

    var keyboardNavigableDocumentToolbarSelections: [DocumentToolbarSelection] {
        [
            .find,
            .undo,
            .redo,
            .zoom,
            .style,
            .fontFamily,
            .fontSize,
            .bold,
            .italic,
            .underline,
            .link,
            .more
        ]
    }

    func normalizeRightActionSelection() {
        guard let first = availableRightDetailActions.first else {
            return
        }
        if !availableRightDetailActions.contains(rightDetailActionSelection) {
            rightDetailActionSelection = first
        }
    }

    func cycle<T: Equatable>(_ selection: inout T, within values: [T], direction: Int) {
        guard !values.isEmpty,
              let index = values.firstIndex(of: selection) else {
            if let first = values.first {
                selection = first
            }
            return
        }
        selection = values[wrappedIndex(index + direction, count: values.count)]
    }

    func normalizedTopBarSelection(_ selection: TopBarSelection) -> TopBarSelection {
        switch selection {
        case .section(let index):
            return .section(max(0, min(index, WorkspaceSection.allCases.count - 1)))
        case .searchField:
            if let searchIndex = WorkspaceSection.allCases.firstIndex(of: .search) {
                return .section(searchIndex)
            }
            return .section(0)
        default:
            return selection
        }
    }

    func selectSection(offset: Int) {
        let sections = WorkspaceSection.allCases
        guard let currentIndex = sections.firstIndex(of: selectedSection) else {
            select(.library)
            return
        }

        let nextIndex = wrappedIndex(currentIndex + offset, count: sections.count)
        select(sections[nextIndex])
    }

    func selectKnowledgeObject(offset: Int, in objects: [KnowledgeObject]) {
        guard !objects.isEmpty else {
            return
        }

        let currentIndex = selectedKnowledgeObjectID.flatMap { selectedID in
            objects.firstIndex { $0.id == selectedID }
        } ?? 0

        let nextIndex = wrappedIndex(currentIndex + offset, count: objects.count)
        select(objects[nextIndex])
    }

    func wrappedIndex(_ index: Int, count: Int) -> Int {
        ((index % count) + count) % count
    }

    func enterFocusedZone(_ zone: AppZone) {
        switch zone {
        case .top:
            topBarSelection = normalizedTopBarSelection(topBarSelection)
        case .left:
            leftZoneLayer = pdfSelectionContext == nil ? .toolbar : .selectionActions
        case .right:
            if rightZoneSection != nil || rightZoneLauncherVisible {
                rightZoneLayer = .workspace
                if rightZoneSection == .notes,
                   rightWorkspaceSelectedNoteID == nil {
                    rightWorkspaceSelectedNoteID = rightWorkspaceNoteIDs.first
                }
            } else if selectedRightNoteTab != nil {
                if selectedRightNoteTab?.kind == .documentNote {
                    rightZoneLayer = .content
                    rightDocumentLayer = .toolbar
                } else {
                    rightZoneLayer = .tabs
                    normalizeRightActionSelection()
                }
            } else {
                rightZoneLayer = .workspace
            }
        }
    }
}
