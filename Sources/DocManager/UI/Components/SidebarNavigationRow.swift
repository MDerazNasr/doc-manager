import SwiftUI

struct SidebarNavigationRow: View {
    let title: String
    let symbolName: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbolName)
                .font(AppText.row)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .appPill(selected: isSelected)
        }
        .buttonStyle(.plain)
    }
}
