import PDFKit
import SwiftData
import SwiftUI

struct PDFDocumentView: NSViewRepresentable {
    let url: URL
    let knowledgeObject: KnowledgeObject
    @ObservedObject var appState: AppState
    let modelContext: ModelContext

    func makeCoordinator() -> Coordinator {
        Coordinator(
            url: url,
            knowledgeObject: knowledgeObject,
            appState: appState,
            modelContext: modelContext
        )
    }

    func makeNSView(context: Context) -> PDFView {
        let pdfView = AnnotatingPDFView()
        pdfView.autoScales = true
        pdfView.displayMode = .singlePageContinuous
        pdfView.displayDirection = .vertical
        pdfView.displaysPageBreaks = true
        pdfView.backgroundColor = .textBackgroundColor
        pdfView.onMarkerClick = { markerNumber, markerRect in
            context.coordinator.openStickyNotePopover(markerNumber: markerNumber, in: pdfView, relativeTo: markerRect)
        }
        pdfView.onMouseUp = {
            context.coordinator.handleMouseSelection(from: pdfView)
        }
        return pdfView
    }

    func updateNSView(_ pdfView: PDFView, context: Context) {
        context.coordinator.url = url
        context.coordinator.knowledgeObject = knowledgeObject
        context.coordinator.appState = appState
        context.coordinator.modelContext = modelContext

        if pdfView.document?.documentURL != url {
            pdfView.document = PDFDocument(url: url)
            context.coordinator.resetSearch()
            context.coordinator.scheduleReaderLabelUpdate(from: pdfView)
        }

        context.coordinator.applyPendingSelectionAnnotation(to: pdfView)
        context.coordinator.applyPendingNoteMarker(to: pdfView)
        context.coordinator.applyPendingAnchorNavigation(to: pdfView)
        context.coordinator.applyPendingReaderCommand(to: pdfView)
    }

    final class Coordinator {
        var url: URL
        var knowledgeObject: KnowledgeObject
        var appState: AppState
        var modelContext: ModelContext
        private var handledReaderCommandSerial = 0
        private var handledAnnotationRequestSerial = 0
        private var handledNoteMarkerRequestSerial = 0
        private var handledAnchorNavigationRequestSerial = 0
        private var lastTextSelection: PDFSelection?
        private var searchResults: [PDFSelection] = []
        private var searchQuery = ""
        private var searchIndex = -1

        init(
            url: URL,
            knowledgeObject: KnowledgeObject,
            appState: AppState,
            modelContext: ModelContext
        ) {
            self.url = url
            self.knowledgeObject = knowledgeObject
            self.appState = appState
            self.modelContext = modelContext
        }

        @MainActor
        func applyPendingSelectionAnnotation(to pdfView: PDFView) {
            guard handledAnnotationRequestSerial != appState.pdfAnnotationRequestSerial else {
                return
            }

            handledAnnotationRequestSerial = appState.pdfAnnotationRequestSerial

            guard let selection = pdfView.currentSelection ?? lastTextSelection else {
                appState.statusMessage = "Select text in the PDF first"
                return
            }

            applyAnnotation(
                to: selection,
                in: pdfView,
                kind: appState.pdfAnnotationRequestKind ?? appState.selectedAnnotationKind,
                comment: appState.pdfAnnotationRequestComment
            )
        }

        @MainActor
        func applyPendingNoteMarker(to pdfView: PDFView) {
            guard handledNoteMarkerRequestSerial != appState.pdfNoteMarkerRequestSerial else {
                return
            }

            handledNoteMarkerRequestSerial = appState.pdfNoteMarkerRequestSerial

            guard let markerNumber = appState.pdfNoteMarkerNumber else {
                return
            }

            guard let selection = pdfView.currentSelection ?? lastTextSelection else {
                appState.statusMessage = "Select text in the PDF first"
                return
            }

            addNoteMarker(markerNumber, to: selection, in: pdfView)
        }

        @MainActor
        func applyPendingReaderCommand(to pdfView: PDFView) {
            guard handledReaderCommandSerial != appState.pdfReaderCommandSerial else {
                return
            }

            handledReaderCommandSerial = appState.pdfReaderCommandSerial

            switch appState.pdfReaderCommand {
            case .zoomIn:
                pdfView.scaleFactor = min(pdfView.scaleFactor * 1.15, pdfView.maxScaleFactor)
            case .zoomOut:
                pdfView.scaleFactor = max(pdfView.scaleFactor / 1.15, pdfView.minScaleFactor)
            case .fitWidth:
                pdfView.autoScales = true
            case .previousPage:
                pdfView.goToPreviousPage(nil)
            case .nextPage:
                pdfView.goToNextPage(nil)
            case .searchNext:
                findNext(in: pdfView)
            }

            scheduleReaderLabelUpdate(from: pdfView)
        }

        @MainActor
        func applyPendingAnchorNavigation(to pdfView: PDFView) {
            guard handledAnchorNavigationRequestSerial != appState.pdfAnchorNavigationRequestSerial else {
                return
            }

            handledAnchorNavigationRequestSerial = appState.pdfAnchorNavigationRequestSerial

            guard let anchor = appState.pdfAnchorNavigationTarget,
                  let pdfAnchor = pdfAnchor(from: anchor),
                  let page = pdfView.document?.page(at: pdfAnchor.pageIndex) else {
                appState.statusMessage = "Could not open PDF reference"
                return
            }

            if let point = pdfAnchor.point {
                let destination = PDFDestination(page: page, at: point)
                pdfView.go(to: destination)
            } else {
                pdfView.go(to: page)
            }

            scheduleReaderLabelUpdate(from: pdfView)
            appState.statusMessage = "Opened \(anchor)"
        }

        @MainActor
        func scheduleReaderLabelUpdate(from pdfView: PDFView) {
            let pageCount = pdfView.document?.pageCount ?? 0
            let pageLabel: String
            let currentPageNumber: Int?
            if let currentPage = pdfView.currentPage,
               let pageIndex = pdfView.document?.index(for: currentPage),
               pageCount > 0 {
                pageLabel = "Page \(pageIndex + 1) / \(pageCount)"
                currentPageNumber = pageIndex + 1
            } else {
                pageLabel = pageCount > 0 ? "Page - / \(pageCount)" : "No document"
                currentPageNumber = nil
            }

            let zoomLabel = "\(Int((pdfView.scaleFactor * 100).rounded()))%"
            DispatchQueue.main.async { [appState] in
                if appState.pdfPageLabel != pageLabel {
                    appState.pdfPageLabel = pageLabel
                }

                 if appState.pdfCurrentPageNumber != currentPageNumber {
                    appState.pdfCurrentPageNumber = currentPageNumber
                }

                if appState.pdfZoomLabel != zoomLabel {
                    appState.pdfZoomLabel = zoomLabel
                }
            }
        }

        func resetSearch() {
            searchResults = []
            searchQuery = ""
            searchIndex = -1
        }

        @MainActor
        fileprivate func openStickyNotePopover(markerNumber: Int, in pdfView: AnnotatingPDFView, relativeTo markerRect: CGRect) {
            guard let item = appState.selectionWorkItems.first(where: { $0.markerNumber == markerNumber && $0.kind == .stickyNote }),
                  let noteID = item.relatedID,
                  let note = knowledgeObject.notes.first(where: { $0.id == noteID }) else {
                appState.statusMessage = "No sticky note for marker \(markerNumber)"
                return
            }

            pdfView.showStickyNotePopover(
                note: note,
                markerNumber: markerNumber,
                relativeTo: markerRect,
                save: { [modelContext, appState] in
                    do {
                        try modelContext.save()
                        appState.statusMessage = "Saved sticky note \(markerNumber)"
                    } catch {
                        appState.statusMessage = "Failed to save sticky note: \(error.localizedDescription)"
                    }
                },
                close: { [appState] in
                    appState.statusMessage = "Closed sticky note \(markerNumber)"
                }
            )
            appState.statusMessage = "Opened sticky note \(markerNumber)"
        }

        @MainActor
        private func findNext(in pdfView: PDFView) {
            let query = appState.pdfSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !query.isEmpty, let document = pdfView.document else {
                appState.statusMessage = "Enter search text"
                return
            }

            if query != searchQuery {
                searchQuery = query
                searchResults = document.findString(query, withOptions: [.caseInsensitive])
                searchIndex = -1
            }

            guard !searchResults.isEmpty else {
                appState.statusMessage = "No PDF matches for \(query)"
                return
            }

            searchIndex = (searchIndex + 1) % searchResults.count
            let selection = searchResults[searchIndex]
            pdfView.setCurrentSelection(selection, animate: true)
            pdfView.go(to: selection)
            appState.statusMessage = "Match \(searchIndex + 1) of \(searchResults.count)"
        }

        @MainActor
        func handleMouseSelection(from pdfView: PDFView) {
            guard let selection = pdfView.currentSelection,
                  let selectedText = selection.string?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !selectedText.isEmpty else {
                appState.updatePDFSelection(nil)
                return
            }

            let pages = selection.pages
            guard !pages.isEmpty else {
                return
            }

            let anchor = sourceAnchor(for: selection)
            lastTextSelection = selection

            if appState.activeMode != .annotation {
                appState.updatePDFSelection(
                    PDFSelectionContext(
                        text: selectedText,
                        sourceAnchor: anchor
                    )
                )
                return
            }

            applyAnnotation(
                to: selection,
                in: pdfView,
                kind: appState.selectedAnnotationKind,
                comment: ""
            )
        }

        @MainActor
        private func applyAnnotation(
            to selection: PDFSelection,
            in pdfView: PDFView,
            kind: AnnotationKind,
            comment: String
        ) {
            guard let selectedText = selection.string?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !selectedText.isEmpty else {
                appState.statusMessage = "Select text in the PDF first"
                return
            }

            let pages = selection.pages
            guard !pages.isEmpty else {
                appState.statusMessage = "Selection has no PDF page"
                return
            }

            let anchor = sourceAnchor(for: selection)

            for page in pages {
                let bounds = selection.bounds(for: page)
                guard !bounds.isEmpty else {
                    continue
                }

                let pdfAnnotation = PDFAnnotation(
                    bounds: annotationBounds(for: kind, selectionBounds: bounds, on: page, in: pdfView),
                    forType: pdfAnnotationSubtype(for: kind),
                    withProperties: nil
                )
                pdfAnnotation.color = appState.selectedAnnotationColor.nsColor.withAlphaComponent(kind == .comment ? 0.95 : 0.45)
                pdfAnnotation.contents = kind == .comment ? comment : selectedText
                page.addAnnotation(pdfAnnotation)
            }

            let storedAnnotation = Annotation(
                kind: kind,
                color: appState.selectedAnnotationColor,
                selectedText: selectedText,
                comment: kind == .comment ? comment : "",
                sourceAnchor: anchor,
                knowledgeObject: knowledgeObject
            )
            modelContext.insert(storedAnnotation)
            knowledgeObject.annotations.append(storedAnnotation)

            do {
                try modelContext.save()
                _ = pdfView.document?.write(to: url)
                pdfView.clearSelection()
                lastTextSelection = nil
                appState.updatePDFSelection(nil)
                appState.statusMessage = kind == .comment
                    ? "Added comment annotation"
                    : "Applied \(kind.rawValue.lowercased()) annotation"
            } catch {
                appState.statusMessage = "Failed to save annotation: \(error.localizedDescription)"
            }
        }

        @MainActor
        private func addNoteMarker(_ markerNumber: Int, to selection: PDFSelection, in pdfView: PDFView) {
            let pages = selection.pages
            guard let page = pages.first else {
                appState.statusMessage = "Selection has no PDF page"
                return
            }

            let selectionBounds = selection.bounds(for: page)
            guard !selectionBounds.isEmpty else {
                appState.statusMessage = "Selection marker could not be placed"
                return
            }

            let pageBounds = page.bounds(for: pdfView.displayBox)
            let markerSize: CGFloat = 16
            let markerX = min(selectionBounds.maxX + 4, pageBounds.maxX - markerSize)
            let markerY = max(selectionBounds.maxY - markerSize, pageBounds.minY)
            let markerBounds = CGRect(x: markerX, y: markerY, width: markerSize, height: markerSize)

            let marker = PDFAnnotation(
                bounds: markerBounds,
                forType: .freeText,
                withProperties: nil
            )
            marker.contents = "\(markerNumber)"
            marker.color = .controlAccentColor
            marker.font = .systemFont(ofSize: 9, weight: .semibold)
            marker.fontColor = .white
            marker.alignment = .center
            page.addAnnotation(marker)

            if pdfView.document?.write(to: url) == true {
                appState.statusMessage = "Added note marker \(markerNumber)"
            } else {
                appState.statusMessage = "Note saved, but PDF marker could not be written"
            }

            if let annotatingPDFView = pdfView as? AnnotatingPDFView {
                let markerViewRect = annotatingPDFView.convert(markerBounds, from: page)
                openStickyNotePopover(markerNumber: markerNumber, in: annotatingPDFView, relativeTo: markerViewRect)
            }
        }

        private func pdfAnnotationSubtype(for kind: AnnotationKind) -> PDFAnnotationSubtype {
            switch kind {
            case .highlight:
                .highlight
            case .underline:
                .underline
            case .strikethrough:
                .strikeOut
            case .comment:
                .text
            }
        }

        @MainActor
        private func annotationBounds(
            for kind: AnnotationKind,
            selectionBounds: CGRect,
            on page: PDFPage,
            in pdfView: PDFView
        ) -> CGRect {
            guard kind == .comment else {
                return selectionBounds
            }

            let pageBounds = page.bounds(for: pdfView.displayBox)
            let markerSize = CGSize(width: 18, height: 18)
            let originX = min(selectionBounds.maxX + 4, pageBounds.maxX - markerSize.width)
            let originY = max(selectionBounds.maxY - markerSize.height, pageBounds.minY)
            return CGRect(origin: CGPoint(x: originX, y: originY), size: markerSize)
        }

        private func sourceAnchor(for selection: PDFSelection) -> String {
            guard let page = selection.pages.first,
                  let pageIndex = page.document?.index(for: page) else {
                return "pdf-selection"
            }

            let selectionBounds = selection.bounds(for: page)
            guard !selectionBounds.isEmpty else {
                return "page:\(pageIndex + 1)"
            }

            let pageBounds = page.bounds(for: .cropBox)
            let x = max(Int(selectionBounds.minX.rounded()), Int(pageBounds.minX.rounded()))
            let y = min(Int((selectionBounds.maxY + 24).rounded()), Int(pageBounds.maxY.rounded()))

            return "page:\(pageIndex + 1);x:\(x);y:\(y)"
        }

        private func pdfAnchor(from anchor: String) -> PDFAnchor? {
            if anchor.hasPrefix("page:") {
                return precisePDFAnchor(from: anchor)
            }

            if anchor.hasPrefix("pages:") {
                return legacyPageAnchor(from: anchor)
            }

            return nil
        }

        private func precisePDFAnchor(from anchor: String) -> PDFAnchor? {
            let parts = anchor.split(separator: ";").map(String.init)
            guard let pagePart = parts.first,
                  let pageNumber = Int(pagePart.replacingOccurrences(of: "page:", with: "")),
                  pageNumber > 0 else {
                return nil
            }

            var x: CGFloat?
            var y: CGFloat?

            for part in parts.dropFirst() {
                let keyValue = part.split(separator: ":", maxSplits: 1).map(String.init)
                guard keyValue.count == 2,
                      let value = Double(keyValue[1]) else {
                    continue
                }

                switch keyValue[0] {
                case "x":
                    x = CGFloat(value)
                case "y":
                    y = CGFloat(value)
                default:
                    continue
                }
            }

            let point: CGPoint?
            if let x, let y {
                point = CGPoint(x: x, y: y)
            } else {
                point = nil
            }

            return PDFAnchor(pageIndex: pageNumber - 1, point: point)
        }

        private func legacyPageAnchor(from anchor: String) -> PDFAnchor? {
            let pageText = anchor
                .replacingOccurrences(of: "pages:", with: "")
                .split(separator: ",")
                .first

            guard let pageText,
                  let pageNumber = Int(pageText.trimmingCharacters(in: .whitespacesAndNewlines)),
                  pageNumber > 0 else {
                return nil
            }

            return PDFAnchor(pageIndex: pageNumber - 1, point: nil)
        }
    }
}

private struct PDFAnchor {
    let pageIndex: Int
    let point: CGPoint?
}

private final class AnnotatingPDFView: PDFView {
    var onMarkerClick: ((Int, CGRect) -> Void)?
    var onMouseUp: (() -> Void)?
    private var stickyNotePopover: NSPopover?

    override func mouseDown(with event: NSEvent) {
        if let markerHit = markerHit(at: event) {
            onMarkerClick?(markerHit.number, markerHit.viewRect)
            return
        }

        super.mouseDown(with: event)
    }

    override func mouseUp(with event: NSEvent) {
        super.mouseUp(with: event)
        DispatchQueue.main.async { [weak self] in
            self?.onMouseUp?()
        }
    }

    func showStickyNotePopover(
        note: ResearchNote,
        markerNumber: Int,
        relativeTo markerRect: CGRect,
        save: @escaping () -> Void,
        close: @escaping () -> Void
    ) {
        stickyNotePopover?.close()

        let popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        popover.contentSize = NSSize(width: 280, height: 210)
        popover.contentViewController = NSHostingController(
            rootView: StickyNotePopoverView(
                note: note,
                markerNumber: markerNumber,
                save: save,
                close: {
                    popover.close()
                    close()
                }
            )
        )

        stickyNotePopover = popover
        popover.show(relativeTo: markerRect, of: self, preferredEdge: .maxX)
    }

    private func markerHit(at event: NSEvent) -> MarkerHit? {
        let viewPoint = convert(event.locationInWindow, from: nil)
        guard let page = page(for: viewPoint, nearest: false) else {
            return nil
        }

        let pagePoint = convert(viewPoint, to: page)
        return page.annotations.compactMap { annotation -> Int? in
            guard annotation.bounds.contains(pagePoint),
                  annotation.type == "FreeText",
                  let contents = annotation.contents,
                  let number = Int(contents) else {
                return nil
            }

            return number
        }.compactMap { number in
            page.annotations.first { annotation in
                annotation.contents == "\(number)" && annotation.type == "FreeText"
            }.map { annotation in
                MarkerHit(number: number, viewRect: convert(annotation.bounds, from: page))
            }
        }.first
    }
}

private struct MarkerHit {
    let number: Int
    let viewRect: CGRect
}

private struct StickyNotePopoverView: View {
    @Bindable var note: ResearchNote
    let markerNumber: Int
    let save: () -> Void
    let close: () -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            StickyNoteTextView(
                text: Binding(
                    get: { note.markdown },
                    set: { newValue in
                        note.markdown = newValue
                        note.updatedAt = .now
                        save()
                    }
                )
            )
            .padding(AppSpacing.medium)
            .background(Color.yellow.opacity(0.24))

            HStack(spacing: AppSpacing.xsmall) {
                Text("\(markerNumber)")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)

                Button(action: close) {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.borderless)
                .help("Close sticky note")
            }
            .padding(AppSpacing.small)
        }
        .frame(width: 280, height: 210)
        .background(Color.yellow.opacity(0.24))
    }
}

private struct StickyNoteTextView: NSViewRepresentable {
    @Binding var text: String

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = false
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder

        let textView = NSTextView()
        textView.delegate = context.coordinator
        textView.drawsBackground = false
        textView.isRichText = false
        textView.isEditable = true
        textView.isSelectable = true
        textView.font = NSFont.preferredFont(forTextStyle: .body)
        textView.textColor = .labelColor
        textView.textContainerInset = NSSize(width: 0, height: 0)
        textView.textContainer?.lineFragmentPadding = 0
        textView.textContainer?.widthTracksTextView = true
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.string = text

        scrollView.documentView = textView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        scrollView.hasVerticalScroller = false
        scrollView.hasHorizontalScroller = false

        guard let textView = scrollView.documentView as? NSTextView,
              textView.string != text else {
            return
        }

        textView.string = text
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        @Binding var text: String

        init(text: Binding<String>) {
            _text = text
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else {
                return
            }

            text = textView.string
        }
    }
}
