import SwiftUI

struct SectionLabel: View {
    let title: String

    var body: some View {
        Text(title)
            .font(AppText.caption)
            .foregroundStyle(.secondary)
            .textCase(.uppercase)
            .tracking(0.5)
    }
}
