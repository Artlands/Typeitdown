import SwiftUI

struct FindReplaceBar: View {
    @Bindable var appState: AppState
    @FocusState private var findFieldFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // Find Row
            HStack(spacing: 6) {
                Button {
                    withAnimation(.easeInOut(duration: 0.14)) {
                        appState.isReplaceVisible.toggle()
                    }
                } label: {
                    Image(systemName: appState.isReplaceVisible ? "chevron.down" : "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 14)
                }
                .buttonStyle(.plain)
                .help("Toggle Replace")

                HStack(spacing: 4) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    TextField("Find…", text: $appState.findQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5))
                        .focused($findFieldFocused)
                        .onChange(of: appState.findQuery) { _, _ in
                            appState.performFind()
                        }
                        .onSubmit {
                            appState.findNext()
                        }
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 5)
                        .fill(Color.primary.opacity(0.06))
                )
                .frame(width: 195)

                // Match Counter
                Text(matchLabel)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(appState.findMatchTotal == 0 && !appState.findQuery.isEmpty ? .red : .secondary)
                    .frame(minWidth: 44, alignment: .center)

                // Case Sensitive toggle
                TogglePill(label: "Aa", isOn: $appState.findCaseSensitive, helpText: "Match Case") {
                    appState.performFind()
                }

                // Regex toggle
                TogglePill(label: ".*", isOn: $appState.findUseRegex, helpText: "Regular Expression") {
                    appState.performFind()
                }

                Divider().frame(height: 14)

                Button {
                    appState.findPrevious()
                } label: {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 11, weight: .medium))
                }
                .buttonStyle(.plain)
                .disabled(appState.findMatchTotal == 0)
                .help("Previous Match (⇧⌘G)")

                Button {
                    appState.findNext()
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 11, weight: .medium))
                }
                .buttonStyle(.plain)
                .disabled(appState.findMatchTotal == 0)
                .help("Next Match (⌘G)")

                Button {
                    appState.closeFind()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Close Find (Esc)")
            }

            // Replace Row
            if appState.isReplaceVisible {
                HStack(spacing: 6) {
                    Spacer().frame(width: 14)

                    HStack(spacing: 4) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                        TextField("Replace with…", text: $appState.replaceQuery)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12.5))
                            .onSubmit {
                                appState.replaceCurrent()
                            }
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 5)
                            .fill(Color.primary.opacity(0.06))
                    )
                    .frame(width: 195)

                    Button("Replace") {
                        appState.replaceCurrent()
                    }
                    .controlSize(.small)
                    .disabled(appState.findMatchTotal == 0)

                    Button("All") {
                        appState.replaceAll()
                    }
                    .controlSize(.small)
                    .disabled(appState.findMatchTotal == 0)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 9))
        .overlay(
            RoundedRectangle(cornerRadius: 9)
                .strokeBorder(Color.primary.opacity(0.14), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.14), radius: 10, y: 4)
        .onAppear {
            findFieldFocused = true
        }
        .onChange(of: appState.findFocusTrigger) { _, _ in
            findFieldFocused = true
        }
        .onExitCommand {
            appState.closeFind()
        }
    }

    private var matchLabel: String {
        if appState.findQuery.isEmpty { return "" }
        if appState.findMatchTotal == 0 { return "0/0" }
        return "\(appState.findMatchCurrent)/\(appState.findMatchTotal)"
    }
}

private struct TogglePill: View {
    let label: String
    @Binding var isOn: Bool
    let helpText: String
    let onChange: () -> Void

    var body: some View {
        Button {
            isOn.toggle()
            onChange()
        } label: {
            Text(label)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(
                    RoundedRectangle(cornerRadius: 4)
                        .fill(isOn ? Color.accentColor.opacity(0.22) : Color.clear)
                )
                .foregroundStyle(isOn ? Color.accentColor : Color.secondary)
        }
        .buttonStyle(.plain)
        .help(helpText)
    }
}
