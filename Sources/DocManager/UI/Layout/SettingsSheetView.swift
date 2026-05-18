import SwiftUI

struct SettingsSheetView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.large) {
            PanelHeader(title: "Settings", subtitle: "App appearance and workspace preferences")

            VStack(alignment: .leading, spacing: AppSpacing.small) {
                SectionLabel(title: "Appearance")

                Picker("Appearance", selection: $appState.preferredAppearance) {
                    ForEach(AppAppearance.allCases) { appearance in
                        Label(appearance.title, systemImage: appearance.symbolName)
                            .tag(appearance)
                    }
                }
                .pickerStyle(.segmented)
            }

            VStack(alignment: .leading, spacing: AppSpacing.small) {
                SectionLabel(title: "Library")

                Picker("Presentation", selection: $appState.libraryPresentation) {
                    ForEach(LibraryPresentation.allCases) { presentation in
                        Label(presentation.title, systemImage: presentation.symbolName)
                            .tag(presentation)
                    }
                }
                .pickerStyle(.segmented)
            }

            Spacer()

            HStack {
                Spacer()

                Button("Done") {
                    appState.closeSettings()
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(AppSpacing.xlarge)
        .frame(minWidth: 420, minHeight: 260)
        .background(AppColor.panelBackground)
    }
}
