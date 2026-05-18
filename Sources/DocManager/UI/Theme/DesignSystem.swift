import SwiftUI

enum AppSpacing {
    static let xsmall: CGFloat = 4
    static let small: CGFloat = 8
    static let medium: CGFloat = 12
    static let large: CGFloat = 16
    static let xlarge: CGFloat = 24
}

enum AppRadius {
    static let small: CGFloat = 6
    static let medium: CGFloat = 8
    static let large: CGFloat = 12
}

enum AppLayout {
    static let minWindowWidth: CGFloat = 920
    static let minWindowHeight: CGFloat = 720
    static let sidebarMinWidth: CGFloat = 220
    static let sidebarIdealWidth: CGFloat = 260
    static let sidebarMaxWidth: CGFloat = 340
    static let readerMinWidth: CGFloat = 460
    static let contextPanelMinWidth: CGFloat = 300
    static let contextPanelIdealWidth: CGFloat = 360
    static let contextPanelMaxWidth: CGFloat = 520
    static let commandTitleWidth: CGFloat = 180
    static let modePickerWidth: CGFloat = 220
    static let statusModeWidth: CGFloat = 38
}

enum AppColor {
    static let appBackground = Color(nsColor: .windowBackgroundColor)
    static let sidebarBackground = panelBackground
    static let panelBackground = Color(nsColor: .controlBackgroundColor)
    static let readerBackground = Color(nsColor: .textBackgroundColor)
    static let fieldBackground = Color(nsColor: .textBackgroundColor).opacity(0.76)
    static let subtleFill = Color(nsColor: .selectedContentBackgroundColor).opacity(0.08)
    static let rowHover = Color(nsColor: .selectedContentBackgroundColor).opacity(0.10)
    static let rowSelected = Color.accentColor.opacity(0.16)
    static let objectSelected = Color(nsColor: .selectedContentBackgroundColor).opacity(0.18)
    static let border = Color(nsColor: .separatorColor)
    static let borderMuted = Color(nsColor: .separatorColor).opacity(0.55)
}

enum AppText {
    static let appTitle = Font.headline.weight(.semibold)
    static let panelTitle = Font.headline
    static let readerTitle = Font.title3.weight(.semibold)
    static let emptyTitle = Font.title2.weight(.medium)
    static let body = Font.callout
    static let row = Font.callout
    static let caption = Font.caption
    static let monoCaption = Font.caption.monospaced()
    static let mode = Font.caption.monospaced().weight(.semibold)
}

struct AppDivider: View {
    var body: some View {
        Rectangle()
            .fill(AppColor.border)
            .frame(height: 1)
    }
}

extension View {
    func panelBackground(_ color: Color) -> some View {
        background(color)
    }

    func roundedSelection(_ isSelected: Bool, selectedColor: Color = AppColor.rowSelected) -> some View {
        background(isSelected ? selectedColor : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: AppRadius.small))
    }

    func appCard(selected: Bool = false, radius: CGFloat = AppRadius.large) -> some View {
        background(selected ? AppColor.objectSelected : AppColor.panelBackground)
            .overlay(
                RoundedRectangle(cornerRadius: radius)
                    .stroke(selected ? Color.accentColor.opacity(0.24) : AppColor.borderMuted, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: radius))
    }

    func appPill(selected: Bool = false) -> some View {
        background(selected ? AppColor.objectSelected : AppColor.subtleFill)
            .overlay(
                RoundedRectangle(cornerRadius: AppRadius.medium)
                    .stroke(selected ? Color.accentColor.opacity(0.24) : AppColor.borderMuted, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: AppRadius.medium))
    }
}
