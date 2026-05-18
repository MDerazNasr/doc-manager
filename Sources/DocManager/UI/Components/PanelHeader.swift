import SwiftUI

struct PanelHeader: View {
    let title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.xsmall) {
            Text(title)
                .font(AppText.panelTitle)
                .lineLimit(1)

            if let subtitle {
                Text(subtitle)
                    .font(AppText.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }
}
