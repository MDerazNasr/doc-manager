import SwiftData
import SwiftUI

struct TopCommandBar: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \KnowledgeObject.createdAt, order: .reverse) private var knowledgeObjects: [KnowledgeObject]

    private var selectedKnowledgeObject: KnowledgeObject? {
        knowledgeObjects.first { $0.id == appState.selectedKnowledgeObjectID }
    }

    var body: some View {
        HStack(spacing: AppSpacing.medium) {
            titleBlock

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: AppSpacing.small) {
                    ForEach(WorkspaceSection.allCases) { section in
                        sectionButton(section)
                    }
                }
            }
            .frame(maxWidth: 360)

            HStack(spacing: AppSpacing.small) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)

                TextField("Search library, notes, or remembered text", text: $appState.librarySearchText)
                    .textFieldStyle(.plain)
                    .onSubmit {
                        appState.select(.search)
                    }

                Button {
                    appState.openCommandPalette()
                } label: {
                    Text("⌘K")
                        .font(AppText.monoCaption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, AppSpacing.small)
                        .padding(.vertical, 4)
                        .appPill()
                }
                .buttonStyle(.plain)
                .help("Open command palette")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AppColor.fieldBackground)
            .overlay(
                RoundedRectangle(cornerRadius: AppRadius.large)
                    .stroke(AppColor.borderMuted, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: AppRadius.large))

            HStack(spacing: AppSpacing.small) {
                AdaptiveToolbarButton(
                    title: "Import PDF",
                    symbolName: "doc.badge.plus",
                    helpText: "Import PDF"
                ) {
                    PDFImportService.importPDFs(modelContext: modelContext, appState: appState)
                }

                AdaptiveToolbarButton(
                    title: "Import Link",
                    symbolName: "link.badge.plus",
                    helpText: "Import link"
                ) {
                    LinkImportService.importLink(modelContext: modelContext, appState: appState)
                }

                Menu {
                    ForEach(DocumentExportService.ExportFormat.allCases) { format in
                        Button {
                            DocumentExportService.export(selectedKnowledgeObject, format: format, appState: appState)
                        } label: {
                            Label(format.title, systemImage: format.symbolName)
                        }
                    }
                } label: {
                    ViewThatFits(in: .horizontal) {
                        Label("Export", systemImage: "square.and.arrow.up")
                            .font(AppText.caption)
                            .padding(.horizontal, AppSpacing.small)
                            .padding(.vertical, 7)
                            .appPill()

                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 14, weight: .medium))
                            .frame(width: 30, height: 30)
                            .contentShape(Rectangle())
                            .appPill()
                    }
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .disabled(selectedKnowledgeObject == nil)
                .help("Export document")

                AdaptiveToolbarButton(
                    title: appState.readerDetailVisible ? "Focus" : "Show Tabs",
                    symbolName: appState.readerDetailVisible ? "arrow.left.and.right.righttriangle.left.righttriangle.right" : "sidebar.trailing",
                    helpText: "Toggle document work pane"
                ) {
                    appState.toggleReaderDetailPane()
                }
                .disabled(appState.selectedSection != .reader)

                AdaptiveToolbarButton(
                    title: "Settings",
                    symbolName: "gearshape",
                    helpText: "Open settings"
                ) {
                    appState.openSettings()
                }
            }
        }
        .padding(.horizontal, AppSpacing.large)
        .padding(.vertical, 10)
        .background(AppColor.panelBackground)
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Marginalia")
                .font(AppText.readerTitle)
            Text("Keyboard-first research workspace")
                .font(AppText.monoCaption)
                .foregroundStyle(.secondary)
        }
        .frame(minWidth: 160, alignment: .leading)
    }

    private func sectionButton(_ section: WorkspaceSection) -> some View {
        Button {
            appState.select(section)
        } label: {
            ViewThatFits(in: .horizontal) {
                Label(section.title, systemImage: section.symbolName)
                    .font(AppText.caption)
                    .padding(.horizontal, AppSpacing.small)
                    .padding(.vertical, 7)
                    .appPill(selected: isSectionActive(section))

                Image(systemName: section.symbolName)
                    .font(.system(size: 14, weight: .medium))
                    .frame(width: 30, height: 30)
                    .contentShape(Rectangle())
                    .appPill(selected: isSectionActive(section))
            }
        }
        .buttonStyle(.plain)
        .help(section.title)
    }

    private func isSectionActive(_ section: WorkspaceSection) -> Bool {
        if section == .reader {
            return appState.focusedZone == .left || appState.selectedSection == .reader
        }

        return appState.rightZoneSection == section
    }
}
