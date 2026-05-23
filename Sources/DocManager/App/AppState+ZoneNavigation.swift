import AppKit
import Foundation

@MainActor
extension AppState {
    func toggleReaderDetailPane() {
        readerDetailVisible.toggle()
        if readerDetailVisible {
            rightZoneSection = nil
            rightZoneLauncherVisible = false
            focusZone(.right)
        } else {
            focusZone(.left)
        }
        statusMessage = readerDetailVisible ? "Detail pane shown" : "Focus mode"
    }

    func hideReaderDetailPane() {
        readerDetailVisible = false
        focusZone(.left)
        statusMessage = "Focus mode"
    }

    func armZoneNavigation() {
        zoneNavigationArmed = true
        statusMessage = "Zone navigation armed"
    }

    func disarmZoneNavigation() {
        zoneNavigationArmed = false
    }

    func focusZone(_ zone: AppZone) {
        if zoneTypingContext != nil {
            exitTypingContext()
            AppKitResponderBridge.clearFirstResponder()
        }
        if expandedSelectionWorkItemID != nil {
            if zoneExpansion == .leftExpanded, zone == .right {
                statusMessage = "Use the collapsed right handle to return to split view"
                return
            }
            if zoneExpansion == .rightExpanded, zone == .left {
                statusMessage = "Use the collapsed left handle to return to split view"
                return
            }
        }
        if zone == .left, zoneExpansion == .rightExpanded {
            zoneExpansion = .balanced
        } else if zone == .right, zoneExpansion == .leftExpanded {
            zoneExpansion = .balanced
        }
        focusedZone = zone
        zoneNavigationArmed = false
        if zone != .top {
            closeTopBarPopup()
        }
        if zone == .left || zone == .right {
            lastLowerFocusedZone = zone
        } else if zone == .top {
            topBarSelection = normalizedTopBarSelection(topBarSelection)
        }
        enterFocusedZone(zone)
        statusMessage = "\(zone.title) zone focused"
    }

    func handleZoneNavigation(_ key: String) -> Bool {
        switch key {
        case "h":
            focusZone(.left)
            return true
        case "k":
            focusZone(.top)
            return true
        case "l":
            focusZone(.right)
            return true
        case "j":
            if focusedZone == .top {
                focusZone(lastLowerFocusedZone)
            }
            return true
        case "\u{1b}":
            disarmZoneNavigation()
            return true
        default:
            return false
        }
    }

    func toggleFocusedSideZoneExpansion() {
        switch focusedZone {
        case .left:
            zoneExpansion = zoneExpansion == .leftExpanded ? .balanced : .leftExpanded
            statusMessage = zoneExpansion == .leftExpanded ? "Left zone expanded" : "Side zones balanced"
        case .right:
            zoneExpansion = zoneExpansion == .rightExpanded ? .balanced : .rightExpanded
            statusMessage = zoneExpansion == .rightExpanded ? "Right zone expanded" : "Side zones balanced"
        case .top:
            statusMessage = "Top zone cannot expand"
        }
    }

    func resizeFocusedSideZone(using keyCode: UInt16) -> Bool {
        let step: CGFloat = 0.03
        switch keyCode {
        case 123:
            guard focusedZone == .left || focusedZone == .right else {
                return false
            }
            if focusedZone == .left {
                sideZoneSplit = max(0.30, sideZoneSplit - step)
            } else {
                sideZoneSplit = min(0.70, sideZoneSplit + step)
            }
        case 124:
            guard focusedZone == .left || focusedZone == .right else {
                return false
            }
            if focusedZone == .left {
                sideZoneSplit = min(0.70, sideZoneSplit + step)
            } else {
                sideZoneSplit = max(0.30, sideZoneSplit - step)
            }
        case 126:
            toggleFocusedSideZoneExpansion()
        case 125:
            zoneExpansion = .balanced
            statusMessage = "Side zones balanced"
        default:
            return false
        }

        if keyCode == 123 || keyCode == 124 {
            statusMessage = "Zone width adjusted"
        }
        return true
    }

    func performCommandJump() {
        switch focusedZone {
        case .top:
            statusMessage = "Top zone has no deeper layer"
        case .left:
            if leftZoneLayer == .document {
                leftZoneLayer = pdfSelectionContext == nil ? .toolbar : .selectionActions
                statusMessage = "Returned to reader controls"
            } else {
                statusMessage = "Reader controls focused"
            }
        case .right:
            if rightZoneSection != nil || rightZoneLauncherVisible {
                rightZoneLayer = .workspace
                statusMessage = "Right workspace focused"
                return
            }

            if selectedRightNoteTab != nil {
                zoneTypingContext = nil
                documentToolbarPopup = nil
                documentToolbarPopupSelectionIndex = 0
                rightDocumentLayer = .toolbar
                rightZoneLayer = .tabs
                AppKitResponderBridge.clearFirstResponder()
                statusMessage = "Returned to right tabs"
            }
        }
    }

    func moveTopBarSelectionLeft() {
        topBarSelection = normalizedTopBarSelection(topBarSelection.movedLeft)
    }

    func moveTopBarSelectionRight() {
        topBarSelection = normalizedTopBarSelection(topBarSelection.movedRight)
    }

    func moveTopBarSelectionUp() {
        topBarSelection = normalizedTopBarSelection(topBarSelection.movedUp)
    }

    func moveTopBarSelectionDown() {
        topBarSelection = normalizedTopBarSelection(topBarSelection.movedDown)
    }

    func activateTopBarSelection() {
        topBarActivationSerial += 1
    }

    func openTopBarPopup(_ popup: TopBarPopupKind) {
        topBarPopup = popup
        topBarPopupSelectionIndex = 0
        topBarSettingsRow = 0
        if popup == .importLink {
            topBarImportLinkFocusRequestID += 1
            zoneTypingContext = .topBarImportLink
        } else if zoneTypingContext == .topBarImportLink {
            zoneTypingContext = nil
        }
        focusZone(.top)
        statusMessage = "Opened \(popup.title)"
    }

    func closeTopBarPopup() {
        if zoneTypingContext == .topBarImportLink {
            zoneTypingContext = nil
            AppKitResponderBridge.clearFirstResponder()
        }
        topBarPopup = nil
    }

    func moveTopBarPopupHorizontal(_ direction: Int) {
        guard let topBarPopup else { return }
        switch topBarPopup {
        case .importPDF:
            topBarPopupSelectionIndex = wrappedIndex(topBarPopupSelectionIndex + direction, count: 2)
        case .importLink:
            break
        case .export:
            break
        case .settings:
            switch topBarSettingsRow {
            case 0:
                let all = AppAppearance.allCases
                guard let currentIndex = all.firstIndex(of: preferredAppearance) else { return }
                preferredAppearance = all[wrappedIndex(currentIndex + direction, count: all.count)]
            case 1:
                let all = LibraryPresentation.allCases
                guard let currentIndex = all.firstIndex(of: libraryPresentation) else { return }
                libraryPresentation = all[wrappedIndex(currentIndex + direction, count: all.count)]
            default:
                break
            }
        }
    }

    func moveTopBarPopupVertical(_ direction: Int) {
        guard let topBarPopup else { return }
        switch topBarPopup {
        case .importPDF:
            break
        case .importLink:
            break
        case .export:
            let count = DocumentExportService.ExportFormat.allCases.count
            topBarPopupSelectionIndex = wrappedIndex(topBarPopupSelectionIndex + direction, count: count)
        case .settings:
            topBarSettingsRow = wrappedIndex(topBarSettingsRow + direction, count: 3)
        }
    }

    func activateTopBarPopup() {
        topBarPopupActivationSerial += 1
    }

    func requestTopBarSearchFocus() {
        topBarSearchFocusRequestID += 1
    }

    func requestReaderSearchFocus() {
        zoneTypingContext = .readerSearch
        readerSearchFocusRequestID += 1
    }

    func requestDocumentNoteFocus(mode: DocumentEditorFocusMode = .insert) {
        documentNoteFocusMode = mode
        zoneTypingContext = mode == .insert ? .documentNoteEditor : nil
        documentNoteFocusRequestID += 1
    }

    func setDocumentEditorMode(_ mode: DocumentEditorMode) {
        documentEditorMode = mode
        zoneTypingContext = mode == .insert ? .documentNoteEditor : nil
    }

    func exitTypingContext() {
        switch zoneTypingContext {
        case .topBarImportLink:
            closeTopBarPopup()
        case .readerSearch:
            leftZoneLayer = .toolbar
        case .documentNoteEditor:
            rightZoneLayer = .content
        case .documentChatComposer:
            rightZoneLayer = .content
        case .none:
            break
        }
        zoneTypingContext = nil
    }
}
