import SwiftUI

struct TextDocumentView: View {
    let knowledgeObject: KnowledgeObject

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppSpacing.large) {
                VStack(alignment: .leading, spacing: AppSpacing.small) {
                    Text(knowledgeObject.title)
                        .font(AppText.readerTitle)

                    Text(knowledgeObject.detail)
                        .font(AppText.caption)
                        .foregroundStyle(.secondary)

                    if !knowledgeObject.summary.isEmpty {
                        Text(knowledgeObject.summary)
                            .font(AppText.body)
                            .foregroundStyle(.secondary)
                    }
                }

                AppDivider()

                Text(knowledgeObject.extractedText.isEmpty ? "No readable text was extracted for this document." : knowledgeObject.extractedText)
                    .font(AppText.body)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
            .padding(AppSpacing.xlarge)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(AppColor.readerBackground)
    }
}
