import SwiftData
import SwiftUI

struct PDFReaderToolbarView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \KnowledgeObject.createdAt, order: .reverse) private var knowledgeObjects: [KnowledgeObject]

    private var selectedKnowledgeObject: KnowledgeObject? {
        guard let selectedID = appState.selectedKnowledgeObjectID else {
            return nil
        }

        return knowledgeObjects.first { $0.id == selectedID }
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            toolbarContent(compact: false, searchWidth: 220)
            toolbarContent(compact: true, searchWidth: 150)
        }
        .padding(.horizontal, AppSpacing.large)
        .padding(.vertical, AppSpacing.small)
        .background(AppColor.panelBackground)
    }

    private func toolbarContent(compact: Bool, searchWidth: CGFloat) -> some View {
        HStack(spacing: AppSpacing.medium) {
            HStack(spacing: AppSpacing.small) {
                readerButton("chevron.left", compact ? nil : "Previous", "Previous page") {
                    appState.sendPDFReaderCommand(.previousPage)
                }

                Text(appState.pdfPageLabel)
                    .font(AppText.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .frame(minWidth: compact ? 72 : 92)

                readerButton("chevron.right", compact ? nil : "Next", "Next page") {
                    appState.sendPDFReaderCommand(.nextPage)
                }
            }

            AppDivider()
                .frame(width: 1, height: 24)

            HStack(spacing: AppSpacing.small) {
                readerButton("minus.magnifyingglass", compact ? nil : "Out", "Zoom out") {
                    appState.sendPDFReaderCommand(.zoomOut)
                }

                Text(appState.pdfZoomLabel)
                    .font(AppText.caption)
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 42)

                readerButton("plus.magnifyingglass", compact ? nil : "In", "Zoom in") {
                    appState.sendPDFReaderCommand(.zoomIn)
                }

                if !compact {
                    AdaptiveToolbarButton(title: "Fit", symbolName: "arrow.left.and.right.text.vertical", helpText: "Fit width") {
                        appState.sendPDFReaderCommand(.fitWidth)
                    }
                } else {
                    IconControlButton(symbolName: "arrow.left.and.right.text.vertical", helpText: "Fit width") {
                        appState.sendPDFReaderCommand(.fitWidth)
                    }
                }
            }

            HStack(spacing: AppSpacing.small) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)

                TextField("Find in document", text: $appState.pdfSearchText)
                    .textFieldStyle(.plain)
                    .frame(minWidth: 96, idealWidth: searchWidth, maxWidth: searchWidth)
                    .onSubmit {
                        appState.sendPDFReaderCommand(.searchNext)
                    }

                readerButton("arrow.down", nil, "Find next") {
                    appState.sendPDFReaderCommand(.searchNext)
                }
            }
            .padding(.horizontal, AppSpacing.small)
            .padding(.vertical, 6)
            .background(AppColor.fieldBackground)
            .overlay(
                RoundedRectangle(cornerRadius: AppRadius.medium)
                    .stroke(AppColor.borderMuted, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: AppRadius.medium))
            .layoutPriority(1)

            Spacer(minLength: 0)

            HStack(spacing: AppSpacing.small) {
                AdaptiveToolbarButton(title: "Ask Doc", symbolName: "message", helpText: "Open document chat") {
                    guard let selectedKnowledgeObject else {
                        return
                    }

                    DocumentChatCoordinator.openTab(
                        for: selectedKnowledgeObject,
                        modelContext: modelContext,
                        appState: appState
                    )
                }
                .disabled(selectedKnowledgeObject == nil)

                AdaptiveToolbarButton(
                    title: appState.readerDetailVisible ? "Focus Doc" : "Show Tabs",
                    symbolName: appState.readerDetailVisible ? "arrow.right.to.line.compact" : "sidebar.trailing",
                    helpText: "Toggle detail pane"
                ) {
                    appState.toggleReaderDetailPane()
                }
            }
        }
    }

    private func readerButton(
        _ symbolName: String,
        _ title: String?,
        _ helpText: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            if let title {
                Label(title, systemImage: symbolName)
                    .font(AppText.caption)
                    .padding(.horizontal, AppSpacing.small)
                    .padding(.vertical, 7)
                    .appPill()
            } else {
                Image(systemName: symbolName)
                    .font(.system(size: 13, weight: .medium))
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
                    .appPill()
            }
        }
        .buttonStyle(.plain)
        .help(helpText)
    }
}
