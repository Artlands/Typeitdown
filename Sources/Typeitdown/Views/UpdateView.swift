#if !APP_STORE
import AppKit
import SwiftUI

struct UpdateView: View {
    @Bindable var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var copiedBrewCommand = false

    private var updater: UpdateService {
        appState.updater
    }

    var body: some View {
        VStack(spacing: 16) {
            headerSection

            contentSection

            Divider().opacity(0.6)

            footerSection
        }
        .padding(22)
        .frame(width: 444)
    }

    // MARK: - Header

    private var headerSection: some View {
        VStack(spacing: 8) {
            ZStack {
                Circle()
                    .fill(headerTint.opacity(0.14))
                    .frame(width: 50, height: 50)
                if case .checking = updater.state {
                    ProgressView()
                        .controlSize(.regular)
                } else {
                    Image(systemName: headerIcon)
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(headerTint)
                }
            }

            Text(headerTitle)
                .font(.system(size: 18, weight: .bold))

            Text(headerSubtitle)
                .font(.system(size: 12.5))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var headerIcon: String {
        switch updater.state {
        case .idle, .checking:
            return "arrow.triangle.2.circlepath"
        case .upToDate:
            return "checkmark.seal.fill"
        case .updateAvailable:
            return "arrow.down.circle.fill"
        case .error:
            return "exclamationmark.triangle.fill"
        }
    }

    private var headerTint: Color {
        switch updater.state {
        case .upToDate:
            return .green
        case .error:
            return .orange
        default:
            return .accentColor
        }
    }

    private var headerTitle: String {
        switch updater.state {
        case .idle, .checking:
            return "Checking for Updates…"
        case .upToDate:
            return "Typeitdown is Up to Date"
        case .updateAvailable(let release):
            return "Version \(release.version) Available"
        case .error:
            return "Update Check Failed"
        }
    }

    private var headerSubtitle: String {
        switch updater.state {
        case .idle, .checking:
            return "Contacting GitHub Releases for the latest version of Typeitdown."
        case .upToDate:
            return "You are running Typeitdown v\(updater.currentVersion) (build \(updater.currentBuildNumber)), the latest available release."
        case .updateAvailable(let release):
            let dateSuffix = release.publishedAt.map { " · Released \(formatDate($0))" } ?? ""
            return "Installed: v\(updater.currentVersion) → Latest: v\(release.version)\(dateSuffix)"
        case .error(let message):
            return message
        }
    }

    // MARK: - Main Content

    @ViewBuilder
    private var contentSection: some View {
        switch updater.state {
        case .idle, .checking:
            EmptyView()

        case .upToDate:
            VStack(spacing: 10) {
                if let checked = updater.lastCheckedDate {
                    Text("Last checked \(checked.formatted(date: .abbreviated, time: .shortened))")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.tertiary)
                }

                HStack(spacing: 8) {
                    Button {
                        Task { await updater.checkForUpdates() }
                    } label: {
                        Label("Check Again", systemImage: "arrow.clockwise")
                            .font(.system(size: 12.5, weight: .medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.regular)

                    Button {
                        NSWorkspace.shared.open(UpdateService.releasesPageURL)
                    } label: {
                        Label("Release History", systemImage: "arrow.up.right")
                            .font(.system(size: 12.5, weight: .medium))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.regular)
                }
            }

        case .updateAvailable(let release):
            VStack(spacing: 12) {
                releaseNotesBox(for: release)

                Button {
                    NSWorkspace.shared.open(UpdateService.releasesPageURL)
                } label: {
                    Label("Download from GitHub Releases", systemImage: "arrow.up.right")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                Button("Skip This Version") {
                    updater.skipVersion(release.version)
                    dismiss()
                }

                homebrewTipRow
            }

        case .error:
            HStack(spacing: 8) {
                Button {
                    Task { await updater.checkForUpdates() }
                } label: {
                    Label("Retry", systemImage: "arrow.clockwise")
                        .font(.system(size: 12.5, weight: .medium))
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)

                Button {
                    NSWorkspace.shared.open(UpdateService.releasesPageURL)
                } label: {
                    Label("Open Releases Page", systemImage: "arrow.up.right")
                        .font(.system(size: 12.5, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.regular)
            }
        }
    }

    private func releaseNotesBox(for release: UpdateReleaseInfo) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("What's New in \(release.title)")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
            }

            ScrollView {
                Text(release.releaseNotes)
                    .font(.system(size: 12))
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .padding(10)
            }
            .frame(height: 124)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.primary.opacity(0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(Color.primary.opacity(0.09), lineWidth: 1)
            )
        }
    }

    private var homebrewTipRow: some View {
        HStack(spacing: 6) {
            Text("Homebrew:")
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)
            Text(UpdateService.homebrewUpgradeCommand)
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.primary.opacity(0.05))
                )
            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(UpdateService.homebrewUpgradeCommand, forType: .string)
                copiedBrewCommand = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
                    copiedBrewCommand = false
                }
            } label: {
                Image(systemName: copiedBrewCommand ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 10.5))
                    .foregroundStyle(copiedBrewCommand ? Color.green : Color.secondary)
            }
            .buttonStyle(.plain)
            .help("Copy Homebrew upgrade command")
        }
    }

    // MARK: - Footer

    private var footerSection: some View {
        HStack(spacing: 10) {
            Toggle(isOn: Binding(
                get: { updater.automaticallyCheckForUpdates },
                set: { updater.automaticallyCheckForUpdates = $0 }
            )) {
                Text("Check automatically")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }
            .toggleStyle(.checkbox)

            Spacer()

            Button(closeButtonTitle) {
                dismiss()
            }
            .keyboardShortcut(.cancelAction)
            .controlSize(.small)
        }
    }

    private var closeButtonTitle: String {
        switch updater.state {
        case .updateAvailable:
            return "Later"
        default:
            return "Done"
        }
    }

    private func formatDate(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .omitted)
    }
}
#endif
