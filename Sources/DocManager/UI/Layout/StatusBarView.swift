import SwiftUI

struct StatusBarView: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        HStack(spacing: AppSpacing.medium) {
            Label(appState.selectedSection.title, systemImage: appState.selectedSection.symbolName)
                .font(AppText.caption)
                .foregroundStyle(.secondary)

            Text(appState.statusMessage)
                .font(AppText.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Spacer()

            Text(appState.activeMode.title)
                .font(AppText.monoCaption)
                .foregroundStyle(.secondary)

            Text("Local-first")
                .font(AppText.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(AppColor.appBackground)
    }
}
