import Foundation

@MainActor
extension AppState {
    var visibleReaderToolbarSelections: [LeftToolbarSelection] {
        var items: [LeftToolbarSelection] = [
            .previousPage, .nextPage, .zoomOut, .zoomIn, .search, .searchNext
        ]
        if expandedSelectionWorkItemID == nil {
            items.append(.askDocument)
            items.append(.createDocumentNote)
        }
        return items
    }

    func moveLeftZoneHorizontal(_ direction: Int) {
        switch leftZoneLayer {
        case .header, .document:
            break
        case .toolbar:
            cycle(&leftToolbarSelection, within: visibleReaderToolbarSelections, direction: direction)
        case .selectionActions:
            cycle(&leftSelectionActionSelection, within: LeftSelectionActionSelection.allCases, direction: direction)
        }
    }

    func moveLeftZoneVertical(_ direction: Int) {
        switch leftZoneLayer {
        case .header:
            if direction > 0 { leftZoneLayer = .toolbar }
        case .toolbar:
            if direction < 0 {
                leftZoneLayer = .header
            } else {
                leftZoneLayer = pdfSelectionContext == nil ? .document : .selectionActions
            }
        case .selectionActions:
            if direction < 0 {
                leftZoneLayer = .toolbar
            } else {
                leftZoneLayer = .document
            }
        case .document:
            if direction < 0 {
                if readerDocumentAtTop {
                    leftZoneLayer = pdfSelectionContext == nil ? .toolbar : .selectionActions
                } else {
                    sendPDFReaderCommand(.scrollUp)
                }
            } else if direction > 0 {
                sendPDFReaderCommand(.scrollDown)
            }
        }
    }

    func activateLeftZoneSelection() {
        switch leftZoneLayer {
        case .header:
            toggleFocusedSideZoneExpansion()
        case .toolbar:
            readerToolbarActivationSerial += 1
        case .selectionActions:
            readerSelectionActionActivationSerial += 1
        case .document:
            break
        }
    }
}
