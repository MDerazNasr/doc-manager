import SwiftUI
import SwiftData

struct SidebarView: View {
    @EnvironmentObject private var appState: AppState
    @Query(sort: \KnowledgeObject.createdAt, order: .reverse) private var knowledgeObjects: [KnowledgeObject]

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.large) {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(WorkspaceSection.allCases) { section in
                    SidebarNavigationRow(
                        title: section.title,
                        symbolName: section.symbolName,
                        isSelected: section == appState.selectedSection
                    ) {
                        appState.select(section)
                    }
                }
            }

            AppDivider()

            VStack(alignment: .leading, spacing: AppSpacing.small) {
                HStack {
                    SectionLabel(title: "Library")
                    Spacer()
                    Text("\(knowledgeObjects.count)")
                        .font(AppText.caption)
                        .foregroundStyle(.secondary)
                }

                ScrollView {
                    LazyVStack(spacing: AppSpacing.small) {
                        ForEach(knowledgeObjects) { object in
                            KnowledgeObjectRow(
                                title: object.title,
                                detail: object.detail,
                                symbolName: object.hasLocalPDF ? "doc.richtext" : "doc.text",
                                isSelected: object.id == appState.selectedKnowledgeObjectID
                            ) {
                                appState.openInReader(object)
                            }
                        }
                    }
                }
            }

            Spacer()
        }
        .padding(AppSpacing.medium)
        .background(AppColor.sidebarBackground)
    }
}
