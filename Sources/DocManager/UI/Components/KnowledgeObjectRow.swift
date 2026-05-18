import SwiftUI

struct KnowledgeObjectRow: View {
    let title: String
    let detail: String
    var symbolName: String = "doc.text"
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: AppSpacing.small) {
                Image(systemName: symbolName)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                    .frame(width: 16, height: 16)

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(AppText.row)
                        .lineLimit(1)

                    Text(detail)
                        .font(AppText.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .appPill(selected: isSelected)
        }
        .buttonStyle(.plain)
    }
}
