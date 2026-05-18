import SwiftUI

struct ReaderEmptyState: View {
    let title: String
    let message: String
    let symbolName: String

    var body: some View {
        VStack(spacing: AppSpacing.medium) {
            Image(systemName: symbolName)
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(.secondary)

            Text(title)
                .font(AppText.emptyTitle)

            Text(message)
                .font(AppText.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 460)
        }
        .padding(AppSpacing.xlarge)
    }
}
