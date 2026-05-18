import SwiftUI
import SwiftData

struct CommandPaletteView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \KnowledgeObject.createdAt, order: .reverse) private var knowledgeObjects: [KnowledgeObject]
    @FocusState private var searchFocused: Bool

    private var commands: [CommandPaletteCommand] {
        CommandPaletteCommands.build(
            appState: appState,
            modelContext: modelContext,
            knowledgeObjects: knowledgeObjects
        )
    }

    private var filteredCommands: [CommandPaletteCommand] {
        commands.filter { $0.matches(appState.commandPaletteQuery) }
    }

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.opacity(0.20)
                .ignoresSafeArea()
                .onTapGesture {
                    appState.closeCommandPalette()
                }

            VStack(spacing: 0) {
                HStack(spacing: AppSpacing.small) {
                    Image(systemName: "command")
                        .foregroundStyle(.secondary)

                    TextField("Search commands", text: $appState.commandPaletteQuery)
                        .textFieldStyle(.plain)
                        .focused($searchFocused)
                        .onSubmit {
                            executeFirstCommand()
                        }

                    Text("Esc")
                        .font(AppText.monoCaption)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, AppSpacing.large)
                .padding(.vertical, AppSpacing.medium)

                AppDivider()

                ScrollView {
                    LazyVStack(spacing: 2) {
                        if filteredCommands.isEmpty {
                            Text("No matching commands")
                                .font(AppText.body)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(AppSpacing.large)
                        } else {
                            ForEach(filteredCommands) { command in
                                Button {
                                    execute(command)
                                } label: {
                                    CommandPaletteRow(command: command)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(AppSpacing.small)
                }
                .frame(maxHeight: 360)
            }
            .frame(width: 640)
            .background(AppColor.panelBackground)
            .clipShape(RoundedRectangle(cornerRadius: AppRadius.medium))
            .overlay {
                RoundedRectangle(cornerRadius: AppRadius.medium)
                    .stroke(AppColor.border, lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.22), radius: 28, y: 18)
            .padding(.top, 72)
        }
        .onAppear {
            searchFocused = true
        }
        .onChange(of: searchFocused) { _, isFocused in
            appState.commandPaletteFocused = isFocused
        }
        .onChange(of: appState.commandPaletteFocusRequestID) { _, _ in
            searchFocused = true
        }
        .onDisappear {
            appState.commandPaletteFocused = false
        }
    }

    private func executeFirstCommand() {
        guard let command = filteredCommands.first else {
            return
        }

        execute(command)
    }

    private func execute(_ command: CommandPaletteCommand) {
        command.action()
        appState.closeCommandPalette()
        appState.statusMessage = "Ran command: \(command.title)"
    }
}

private struct CommandPaletteRow: View {
    let command: CommandPaletteCommand

    var body: some View {
        HStack(spacing: AppSpacing.medium) {
            Image(systemName: command.symbolName)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 22)

            VStack(alignment: .leading, spacing: 2) {
                Text(command.title)
                    .font(AppText.row)
                    .lineLimit(1)

                Text(command.subtitle)
                    .font(AppText.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()
        }
        .padding(.horizontal, AppSpacing.medium)
        .padding(.vertical, 9)
        .contentShape(Rectangle())
        .background(AppColor.rowHover)
        .clipShape(RoundedRectangle(cornerRadius: AppRadius.small))
    }
}
