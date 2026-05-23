import AppKit
import Foundation

@MainActor
extension AppState {
    var selectedRightNoteTab: SelectionWorkItem? {
        let tabs = selectionWorkItems.filter { item in
            item.kind == .documentNote || item.kind == .explanation || item.kind == .documentChat
        }
        if let selectedSelectionWorkItemID,
           let selected = tabs.first(where: { $0.id == selectedSelectionWorkItemID }) {
            return selected
        }
        return tabs.first
    }

    var availableRightDetailActions: [RightDetailActionSelection] {
        guard let item = selectedRightNoteTab else { return [] }
        switch item.kind {
        case .documentChat:
            return [.history, .newChat, .regenerate, .fullScreen, .delete]
        case .documentNote:
            return [.copy, .export, .fullScreen]
        case .explanation:
            return [.fullScreen]
        default:
            return []
        }
    }

    func moveRightZoneHorizontal(_ direction: Int) {
        if documentToolbarPopup != nil {
            return
        }

        if rightZoneLauncherVisible {
            cycle(&rightWorkspaceSelection, within: RightWorkspaceSelection.allCases, direction: direction)
            return
        }

        if let rightZoneSection {
            if rightZoneSection == .imports {
                cycle(&importsWorkspaceSelection, within: ImportsWorkspaceSelection.allCases, direction: direction)
            }
            return
        }

        switch rightZoneLayer {
        case .workspace:
            break
        case .tabs:
            let tabs = keyboardNavigableTabs
            guard !tabs.isEmpty else { return }
            let currentIndex = tabs.firstIndex { $0.id == selectedSelectionWorkItemID } ?? 0
            let nextIndex = wrappedIndex(currentIndex + direction, count: tabs.count)
            selectedSelectionWorkItemID = tabs[nextIndex].id
            statusMessage = "Opened \(tabs[nextIndex].title)"
        case .actions:
            cycle(&rightDetailActionSelection, within: availableRightDetailActions, direction: direction)
        case .content:
            if selectedRightNoteTab?.kind == .documentNote, rightDocumentLayer == .toolbar {
                cycle(&documentToolbarSelection, within: keyboardNavigableDocumentToolbarSelections, direction: direction)
            }
        }
    }

    func moveRightZoneVertical(_ direction: Int, knowledgeObjects: [KnowledgeObject]) {
        if let popup = documentToolbarPopup {
            let count: Int
            switch popup {
            case .zoom:
                count = 9
            case .style:
                count = DocumentNoteTextStyle.allCases.count
            case .fontFamily:
                count = DocumentNoteFontFamily.allCases.count
            case .fontSize:
                count = DocumentNoteTextStyle.availableSizes.count
            case .more:
                count = 9
            }
            documentToolbarPopupSelectionIndex = wrappedIndex(documentToolbarPopupSelectionIndex + direction, count: count)
            return
        }

        if let rightZoneSection {
            if direction != 0, rightZoneSection == .library || rightZoneSection == .search {
                if direction > 0 {
                    selectNextKnowledgeObject(in: knowledgeObjects)
                } else {
                    selectPreviousKnowledgeObject(in: knowledgeObjects)
                }
            } else if direction != 0, rightZoneSection == .notes {
                guard !rightWorkspaceNoteIDs.isEmpty else { return }
                let currentIndex = rightWorkspaceNoteIDs.firstIndex(of: rightWorkspaceSelectedNoteID ?? rightWorkspaceNoteIDs.first!) ?? 0
                let nextIndex = wrappedIndex(currentIndex + direction, count: rightWorkspaceNoteIDs.count)
                rightWorkspaceSelectedNoteID = rightWorkspaceNoteIDs[nextIndex]
            }
            return
        }

        if selectedRightNoteTab?.kind == .documentNote, rightZoneLayer == .content {
            switch rightDocumentLayer {
            case .toolbar:
                if direction < 0 {
                    rightZoneLayer = availableRightDetailActions.isEmpty ? .tabs : .actions
                } else {
                    rightDocumentLayer = .editor
                    requestDocumentNoteFocus(mode: .normal)
                }
            case .editor:
                if direction < 0 {
                    rightDocumentLayer = .toolbar
                    documentToolbarPopup = nil
                    documentToolbarPopupSelectionIndex = 0
                    AppKitResponderBridge.clearFirstResponder()
                }
            }
            return
        }

        switch rightZoneLayer {
        case .tabs:
            if direction > 0 {
                if availableRightDetailActions.isEmpty {
                    rightZoneLayer = .content
                    if selectedRightNoteTab?.kind == .documentNote {
                        rightDocumentLayer = .toolbar
                    }
                } else {
                    rightZoneLayer = .actions
                }
            }
        case .actions:
            if direction < 0 {
                rightZoneLayer = .tabs
            } else {
                rightZoneLayer = .content
                if selectedRightNoteTab?.kind == .documentNote {
                    rightDocumentLayer = .toolbar
                }
            }
        case .content:
            if direction < 0 {
                rightZoneLayer = availableRightDetailActions.isEmpty ? .tabs : .actions
            }
        case .workspace:
            break
        }
    }

    func activateRightZoneSelection() {
        if rightZoneLauncherVisible {
            rightWorkspaceActivationSerial += 1
            return
        }

        if let rightZoneSection {
            switch rightZoneSection {
            case .library, .search:
                if selectedKnowledgeObjectID != nil {
                    selectedSection = .reader
                    self.rightZoneSection = nil
                    focusZone(.left)
                    statusMessage = "Opened document"
                }
            case .notes, .imports:
                rightWorkspaceActivationSerial += 1
            default:
                break
            }
            return
        }

        switch rightZoneLayer {
        case .tabs:
            if availableRightDetailActions.isEmpty {
                rightZoneLayer = .content
                if selectedRightNoteTab?.kind == .documentNote {
                    rightDocumentLayer = .toolbar
                }
            } else {
                normalizeRightActionSelection()
                rightZoneLayer = .actions
            }
        case .actions:
            rightDetailActivationSerial += 1
        case .content:
            if selectedRightNoteTab?.kind == .documentNote {
                if documentToolbarPopup != nil || rightDocumentLayer == .toolbar {
                    documentToolbarActivationSerial += 1
                } else {
                    requestDocumentNoteFocus(mode: .normal)
                }
            } else if selectedRightNoteTab?.kind == .documentChat,
                      let noteID = selectedRightNoteTab?.relatedID {
                requestDocumentChatUICommand(.focusComposer(noteID: noteID))
            }
        case .workspace:
            if rightZoneLauncherVisible {
                rightWorkspaceActivationSerial += 1
            }
        }
    }

    func closeCurrentRightTab() {
        guard let item = selectedRightNoteTab else { return }
        closeSelectionWorkItem(item)
        if selectedRightNoteTab == nil {
            rightZoneLayer = .workspace
            rightZoneLauncherVisible = true
        } else {
            rightZoneLayer = .tabs
        }
    }

    func openRightZoneLauncher() {
        rightZoneSection = nil
        rightZoneLauncherVisible = true
        rightZoneLayer = .workspace
        focusZone(.right)
        statusMessage = "New tab"
    }
}
