import SwiftUI

struct AnnotationToolbarView: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        HStack(spacing: AppSpacing.medium) {
            HStack(spacing: AppSpacing.small) {
                ForEach(AnnotationKind.allCases, id: \.self) { kind in
                    Button {
                        appState.selectAnnotationTool(kind)
                    } label: {
                        Image(systemName: kind.symbolName)
                            .font(.system(size: 14, weight: .medium))
                            .frame(width: 28, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .appPill(selected: appState.selectedAnnotationKind == kind)
                    .help(kind.rawValue)
                }
            }

            AppDivider()
                .frame(width: 1, height: 24)

            HStack(spacing: AppSpacing.small) {
                ForEach(AnnotationColor.allCases, id: \.self) { color in
                    Button {
                        appState.selectAnnotationColor(color)
                    } label: {
                        Circle()
                            .fill(color.swatchColor)
                            .frame(width: 16, height: 16)
                            .overlay {
                                Circle()
                                    .stroke(
                                        appState.selectedAnnotationColor == color
                                            ? Color.primary
                                            : AppColor.border,
                                        lineWidth: appState.selectedAnnotationColor == color ? 2 : 1
                                    )
                            }
                            .frame(width: 28, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .appPill(selected: appState.selectedAnnotationColor == color)
                    .help(color.rawValue)
                }
            }

            Spacer()

            HStack(spacing: AppSpacing.xsmall) {
                Text(appState.selectedAnnotationKind.rawValue)
                    .font(AppText.monoCaption)
                    .padding(.horizontal, AppSpacing.small)
                    .padding(.vertical, 4)
                    .background(AppColor.subtleFill)
                    .clipShape(RoundedRectangle(cornerRadius: AppRadius.small))

                HStack(spacing: 6) {
                    Circle()
                        .fill(appState.selectedAnnotationColor.swatchColor)
                        .frame(width: 8, height: 8)
                    Text(appState.selectedAnnotationColor.rawValue)
                        .font(AppText.monoCaption)
                }
                .padding(.horizontal, AppSpacing.small)
                .padding(.vertical, 4)
                .background(AppColor.subtleFill)
                .clipShape(RoundedRectangle(cornerRadius: AppRadius.small))
            }

            Text("Ann mode: select text to annotate")
                .font(AppText.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(.horizontal, AppSpacing.large)
        .padding(.vertical, AppSpacing.small)
        .background(AppColor.panelBackground)
    }
}
