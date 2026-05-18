import PDFKit
import SwiftData
import SwiftUI

struct AnnotationPanelView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var modelContext
    let knowledgeObject: KnowledgeObject?

    @State private var selectedText = ""
    @State private var comment = ""
    @State private var filterKind: AnnotationKind?

    private var annotations: [Annotation] {
        knowledgeObject?.annotations.sorted { $0.updatedAt > $1.updatedAt } ?? []
    }

    private var filteredAnnotations: [Annotation] {
        guard let filterKind else {
            return annotations
        }

        return annotations.filter { $0.kind == filterKind }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.medium) {
            HStack {
                SectionLabel(title: "Annotations")

                Spacer()

                Text("\(annotations.count)")
                    .font(AppText.caption)
                    .foregroundStyle(.secondary)
            }

            summaryCard
            composerCard

            if annotations.isEmpty {
                Text("No annotations yet.")
                    .font(AppText.caption)
                    .foregroundStyle(.secondary)
            } else {
                ScrollView {
                    LazyVStack(spacing: AppSpacing.small) {
                        ForEach(filteredAnnotations) { annotation in
                            AnnotationRow(
                                annotation: annotation,
                                jumpToPDF: {
                                    jumpTo(annotation)
                                },
                                updateComment: { newComment in
                                    updateComment(for: annotation, comment: newComment)
                                },
                                delete: {
                                    delete(annotation)
                                }
                            )
                        }
                    }
                }
                .frame(maxHeight: 360)
            }
        }
        .onChange(of: appState.pdfSelectionContext?.sourceAnchor) { _, _ in
            syncFromCurrentSelection()
        }
        .onAppear {
            syncFromCurrentSelection()
        }
    }

    private var canCreateAnnotation: Bool {
        knowledgeObject != nil &&
            (!selectedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
             !comment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    private func createAnnotation() {
        guard let knowledgeObject else {
            return
        }

        let trimmedSelectedText = selectedText.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedComment = comment.trimmingCharacters(in: .whitespacesAndNewlines)
        let sourceAnchor = currentSelectionAnchorIfMatchingText(trimmedSelectedText)

        let annotation = Annotation(
            kind: appState.selectedAnnotationKind,
            color: appState.selectedAnnotationColor,
            selectedText: trimmedSelectedText,
            comment: trimmedComment,
            sourceAnchor: sourceAnchor,
            knowledgeObject: knowledgeObject
        )

        modelContext.insert(annotation)
        knowledgeObject.annotations.append(annotation)

        do {
            try modelContext.save()
            selectedText = ""
            comment = ""
            appState.statusMessage = "Added \(appState.selectedAnnotationKind.rawValue.lowercased()) annotation"
        } catch {
            appState.statusMessage = "Failed to save annotation: \(error.localizedDescription)"
        }
    }

    @ViewBuilder
    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: AppSpacing.small) {
            HStack(spacing: AppSpacing.small) {
                Image(systemName: appState.selectedAnnotationKind.symbolName)
                    .frame(width: 18)
                Text(appState.selectedAnnotationKind.rawValue)
                    .font(AppText.caption.weight(.semibold))

                Circle()
                    .fill(appState.selectedAnnotationColor.swatchColor)
                    .frame(width: 10, height: 10)

                Text(appState.selectedAnnotationColor.rawValue)
                    .font(AppText.caption)
                    .foregroundStyle(.secondary)

                Spacer()

                Button {
                    appState.setMode(.annotation)
                } label: {
                    Label("Ann", systemImage: "paintpalette")
                        .font(AppText.monoCaption)
                        .padding(.horizontal, AppSpacing.small)
                        .padding(.vertical, 4)
                        .appPill()
                }
                .buttonStyle(.plain)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: AppSpacing.xsmall) {
                    filterChip(title: "All", count: annotations.count, selected: filterKind == nil) {
                        filterKind = nil
                    }

                    ForEach(AnnotationKind.allCases, id: \.self) { kind in
                        filterChip(
                            title: kind.rawValue,
                            count: annotations.filter { $0.kind == kind }.count,
                            selected: filterKind == kind
                        ) {
                            filterKind = kind
                        }
                    }
                }
            }
        }
        .padding(AppSpacing.medium)
        .appCard()
    }

    @ViewBuilder
    private var composerCard: some View {
        VStack(alignment: .leading, spacing: AppSpacing.small) {
            if let selection = appState.pdfSelectionContext {
                HStack(alignment: .top, spacing: AppSpacing.small) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Current Selection")
                            .font(AppText.caption.weight(.semibold))
                        Text(selection.sourceAnchor)
                            .font(AppText.monoCaption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Button("Use") {
                        selectedText = selection.text
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, AppSpacing.small)
                    .padding(.vertical, 4)
                    .appPill()
                }
            }

            TextField("Selected text or reference", text: $selectedText, axis: .vertical)
                .textFieldStyle(.roundedBorder)
                .lineLimit(2...4)
                .disabled(knowledgeObject == nil)

            TextField("Comment", text: $comment, axis: .vertical)
                .textFieldStyle(.roundedBorder)
                .lineLimit(2...4)
                .disabled(knowledgeObject == nil)

            HStack(spacing: AppSpacing.small) {
                Button {
                    createAnnotation()
                } label: {
                    Label(addButtonTitle, systemImage: "plus")
                        .padding(.horizontal, AppSpacing.small)
                        .padding(.vertical, 6)
                        .appPill()
                }
                .buttonStyle(.plain)
                .disabled(!canCreateAnnotation)

                if !selectedText.isEmpty || !comment.isEmpty {
                    Button("Clear") {
                        selectedText = ""
                        comment = ""
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, AppSpacing.small)
                    .padding(.vertical, 6)
                    .appPill()
                }
            }
        }
        .padding(AppSpacing.medium)
        .appCard()
    }

    private func filterChip(
        title: String,
        count: Int,
        selected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(title)
                Text("\(count)")
                    .foregroundStyle(.secondary)
            }
            .font(AppText.monoCaption)
            .padding(.horizontal, AppSpacing.small)
            .padding(.vertical, 4)
            .appPill(selected: selected)
        }
        .buttonStyle(.plain)
    }

    private var addButtonTitle: String {
        if appState.pdfSelectionContext != nil {
            return "Save Annotation"
        }

        return "Add Annotation"
    }

    private func syncFromCurrentSelection() {
        guard let selection = appState.pdfSelectionContext,
              selectedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return
        }

        selectedText = selection.text
    }

    private func currentSelectionAnchorIfMatchingText(_ text: String) -> String? {
        guard let selection = appState.pdfSelectionContext else {
            return nil
        }

        let selectionText = selection.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !selectionText.isEmpty,
              selectionText == text else {
            return nil
        }

        return selection.sourceAnchor
    }

    private func updateComment(for annotation: Annotation, comment: String) {
        annotation.comment = comment
        annotation.updatedAt = .now

        do {
            try modelContext.save()
            appState.statusMessage = "Updated annotation"
        } catch {
            appState.statusMessage = "Failed to save annotation: \(error.localizedDescription)"
        }
    }

    private func jumpTo(_ annotation: Annotation) {
        guard let object = annotation.knowledgeObject,
              let anchor = annotation.sourceAnchor else {
            return
        }

        appState.openInReader(object)
        appState.navigateToPDFAnchor(anchor)
    }

    private func delete(_ annotation: Annotation) {
        removePDFAppearance(for: annotation)
        modelContext.delete(annotation)

        do {
            try modelContext.save()
            appState.statusMessage = "Deleted annotation"
        } catch {
            appState.statusMessage = "Failed to delete annotation: \(error.localizedDescription)"
        }
    }

    private func removePDFAppearance(for annotation: Annotation) {
        guard let localPath = annotation.knowledgeObject?.localFilePath else {
            return
        }

        let url = URL(fileURLWithPath: localPath)
        guard let document = PDFDocument(url: url),
              let pageIndex = pageIndex(from: annotation.sourceAnchor),
              let page = document.page(at: pageIndex) else {
            return
        }

        let matches = page.annotations.filter { pdfAnnotation in
            let expectedContents = annotation.kind == .comment ? annotation.comment : annotation.selectedText
            guard pdfAnnotation.contents == expectedContents else {
                return false
            }

            return pdfAnnotationSubtypeMatches(pdfAnnotation, kind: annotation.kind)
        }

        for match in matches {
            page.removeAnnotation(match)
        }

        _ = document.write(to: url)
    }

    private func pageIndex(from sourceAnchor: String?) -> Int? {
        guard let sourceAnchor else {
            return nil
        }

        if sourceAnchor.hasPrefix("page:") {
            let pagePart = sourceAnchor.split(separator: ";").first.map(String.init) ?? ""
            guard let pageNumber = Int(pagePart.replacingOccurrences(of: "page:", with: "")),
                  pageNumber > 0 else {
                return nil
            }

            return pageNumber - 1
        }

        if sourceAnchor.hasPrefix("pages:") {
            let pageText = sourceAnchor
                .replacingOccurrences(of: "pages:", with: "")
                .split(separator: ",")
                .first

            guard let pageText,
                  let pageNumber = Int(pageText.trimmingCharacters(in: .whitespacesAndNewlines)),
                  pageNumber > 0 else {
                return nil
            }

            return pageNumber - 1
        }

        return nil
    }

    private func pdfAnnotationSubtypeMatches(_ annotation: PDFAnnotation, kind: AnnotationKind) -> Bool {
        switch kind {
        case .highlight:
            annotation.type == PDFAnnotationSubtype.highlight.rawValue
        case .underline:
            annotation.type == PDFAnnotationSubtype.underline.rawValue
        case .strikethrough:
            annotation.type == PDFAnnotationSubtype.strikeOut.rawValue
        case .comment:
            annotation.type == PDFAnnotationSubtype.text.rawValue
        }
    }
}

private struct AnnotationRow: View {
    let annotation: Annotation
    let jumpToPDF: () -> Void
    let updateComment: (String) -> Void
    let delete: () -> Void

    @State private var draftComment: String

    init(
        annotation: Annotation,
        jumpToPDF: @escaping () -> Void,
        updateComment: @escaping (String) -> Void,
        delete: @escaping () -> Void
    ) {
        self.annotation = annotation
        self.jumpToPDF = jumpToPDF
        self.updateComment = updateComment
        self.delete = delete
        _draftComment = State(initialValue: annotation.comment)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.small) {
            HStack {
                rowChip(annotation.kind.rawValue, symbolName: symbolName, tint: .secondary)
                rowColorChip(annotation.color)

                if let pageLabel {
                    rowChip(pageLabel, symbolName: "arrow.up.forward.square", tint: .secondary)
                }

                Spacer()

                Button(action: jumpToPDF) {
                    Image(systemName: "arrow.up.forward.square")
                }
                .buttonStyle(.plain)
                .padding(.horizontal, AppSpacing.small)
                .padding(.vertical, 4)
                .appPill()
                .help("Jump to PDF")

                Button(role: .destructive, action: delete) {
                    Image(systemName: "trash")
                }
                .buttonStyle(.plain)
                .padding(.horizontal, AppSpacing.small)
                .padding(.vertical, 4)
                .appPill()
                .help("Delete annotation")
            }

            if !annotation.selectedText.isEmpty {
                Text(annotation.selectedText)
                    .font(AppText.caption)
                    .lineLimit(4)
            }

            TextField("Comment", text: $draftComment, axis: .vertical)
                .textFieldStyle(.roundedBorder)
                .lineLimit(2...5)
                .onChange(of: draftComment) { _, newValue in
                    updateComment(newValue)
                }

            if let sourceAnchor = annotation.sourceAnchor {
                Text(sourceAnchor)
                    .font(AppText.monoCaption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AppSpacing.medium)
        .appCard()
    }

    private var symbolName: String {
        annotation.kind.symbolName
    }

    private var pageLabel: String? {
        guard let sourceAnchor = annotation.sourceAnchor else {
            return nil
        }

        if sourceAnchor.hasPrefix("page:") {
            let pagePart = sourceAnchor.split(separator: ";").first.map(String.init) ?? ""
            if let pageNumber = Int(pagePart.replacingOccurrences(of: "page:", with: "")), pageNumber > 0 {
                return "Page \(pageNumber)"
            }
        }

        if sourceAnchor.hasPrefix("pages:") {
            let pageText = sourceAnchor
                .replacingOccurrences(of: "pages:", with: "")
                .split(separator: ",")
                .first
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""
            if let pageNumber = Int(pageText), pageNumber > 0 {
                return "Page \(pageNumber)"
            }
        }

        return nil
    }

    private func rowChip(_ text: String, symbolName: String, tint: Color) -> some View {
        Label(text, systemImage: symbolName)
            .font(AppText.monoCaption)
            .foregroundStyle(tint)
            .padding(.horizontal, AppSpacing.small)
            .padding(.vertical, 4)
            .background(AppColor.subtleFill)
            .clipShape(RoundedRectangle(cornerRadius: AppRadius.small))
    }

    private func rowColorChip(_ color: AnnotationColor) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color.swatchColor)
                .frame(width: 8, height: 8)
            Text(color.rawValue)
        }
        .font(AppText.monoCaption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, AppSpacing.small)
        .padding(.vertical, 4)
        .background(AppColor.subtleFill)
        .clipShape(RoundedRectangle(cornerRadius: AppRadius.small))
    }
}
