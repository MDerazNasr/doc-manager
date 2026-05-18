import SwiftUI

struct AdaptiveToolbarButton: View {
    let title: String
    let symbolName: String
    let helpText: String
    var role: ButtonRole? = nil
    let action: () -> Void

    var body: some View {
        Button(role: role, action: action) {
            ViewThatFits(in: .horizontal) {
                Label(title, systemImage: symbolName)
                    .font(AppText.caption)
                    .padding(.horizontal, AppSpacing.small)
                    .padding(.vertical, 7)
                    .appPill()

                Image(systemName: symbolName)
                    .font(.system(size: 14, weight: .medium))
                    .frame(width: 30, height: 30)
                    .contentShape(Rectangle())
                    .appPill()
            }
        }
        .buttonStyle(.plain)
        .help(helpText)
    }
}
