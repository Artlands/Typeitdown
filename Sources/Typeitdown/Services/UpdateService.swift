#if !APP_STORE
import Foundation
import Observation

// MARK: - Semantic Version

struct SemVer: Comparable, Sendable, Equatable {
    let major: Int
    let minor: Int
    let patch: Int
    let prerelease: String?

    init?(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let stripped = trimmed.hasPrefix("v") || trimmed.hasPrefix("V")
            ? String(trimmed.dropFirst())
            : trimmed

        let parts = stripped.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        guard let core = parts.first else { return nil }
        let coreParts = core.split(separator: ".", omittingEmptySubsequences: false)
        let numbers = coreParts.compactMap { Int($0) }
        guard (1...3).contains(numbers.count), numbers.count == coreParts.count,
              numbers.allSatisfy({ $0 >= 0 }) else { return nil }

        self.major = numbers[0]
        self.minor = numbers.count > 1 ? numbers[1] : 0
        self.patch = numbers.count > 2 ? numbers[2] : 0
        self.prerelease = parts.count > 1 ? String(parts[1]) : nil
    }

    static func < (lhs: SemVer, rhs: SemVer) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        if lhs.patch != rhs.patch { return lhs.patch < rhs.patch }

        // A stable release is newer than a pre-release of the same version
        switch (lhs.prerelease, rhs.prerelease) {
        case (nil, nil): return false
        case (nil, .some): return false
        case (.some, nil): return true
        case let (.some(l), .some(r)): return l.localizedStandardCompare(r) == .orderedAscending
        }
    }
}

// MARK: - Release Metadata

struct UpdateReleaseInfo: Sendable, Equatable {
    let version: String
    let title: String
    let releaseNotes: String
    let publishedAt: Date?
}

private struct GitHubReleaseResponse: Decodable, Sendable {
    let tagName: String
    let name: String?
    let body: String?
    let publishedAt: String?

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case name
        case body
        case publishedAt = "published_at"
    }
}

// MARK: - Update State

enum UpdateState: Equatable {
    case idle
    case checking
    case upToDate(latestVersion: String)
    case updateAvailable(UpdateReleaseInfo)
    case error(String)

    var availableRelease: UpdateReleaseInfo? {
        if case .updateAvailable(let release) = self { return release }
        return nil
    }
}

// MARK: - Update Service

@MainActor
@Observable
final class UpdateService {
    static let latestReleaseAPIURL = URL(string: "https://api.github.com/repos/Artlands/Typeitdown/releases/latest")!
    static let releasesPageURL = URL(string: "https://github.com/Artlands/Typeitdown/releases")!
    static let homebrewUpgradeCommand = "brew upgrade --cask typeitdown"

    private static let autoCheckKey = "typeitdown.updates.autoCheck"
    private static let lastCheckDateKey = "typeitdown.updates.lastCheckDate"
    private static let skippedVersionKey = "typeitdown.updates.skippedVersion"
    private static let autoCheckInterval: TimeInterval = 24 * 60 * 60

    private(set) var state: UpdateState = .idle
    private(set) var lastCheckedDate: Date?

    var automaticallyCheckForUpdates: Bool {
        didSet {
            UserDefaults.standard.set(automaticallyCheckForUpdates, forKey: Self.autoCheckKey)
        }
    }

    private(set) var skippedVersion: String? {
        didSet {
            if let skippedVersion {
                UserDefaults.standard.set(skippedVersion, forKey: Self.skippedVersionKey)
            } else {
                UserDefaults.standard.removeObject(forKey: Self.skippedVersionKey)
            }
        }
    }

    private let fetch: @MainActor (URLRequest) async throws -> (Data, URLResponse)

    init(fetch: @escaping @MainActor (URLRequest) async throws -> (Data, URLResponse) = {
        try await URLSession.shared.data(for: $0)
    }) {
        self.fetch = fetch
        let defaults = UserDefaults.standard
        if defaults.object(forKey: Self.autoCheckKey) != nil {
            self.automaticallyCheckForUpdates = defaults.bool(forKey: Self.autoCheckKey)
        } else {
            self.automaticallyCheckForUpdates = true
        }
        self.lastCheckedDate = defaults.object(forKey: Self.lastCheckDateKey) as? Date
        self.skippedVersion = defaults.string(forKey: Self.skippedVersionKey)
    }

    var currentVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0.2"
    }

    var currentBuildNumber: String {
        (Bundle.main.infoDictionary?["CFBundleVersion"] as? String) ?? "3"
    }

    /// Whether to display a discreet status-bar update badge.
    var shouldShowUpdateBadge: Bool {
        guard let release = state.availableRelease else { return false }
        if skippedVersion == release.version {
            return false
        }
        return true
    }

    // MARK: - Checking for Updates

    func checkOnLaunchIfNeeded() {
        guard automaticallyCheckForUpdates else { return }
        if let last = lastCheckedDate, Date().timeIntervalSince(last) < Self.autoCheckInterval {
            return
        }
        Task { @MainActor [weak self] in
            // Delay slightly so launch stays instantaneous
            try? await Task.sleep(for: .seconds(3))
            guard let self, self.automaticallyCheckForUpdates, self.state == .idle else { return }
            await self.checkForUpdates()
        }
    }

    // Background results stay silent unless the sheet is open. A manual check
    // joining a pending request always sees its final state, even on failure.
    func checkForUpdates() async {
        guard state != .checking else { return }

        state = .checking

        do {
            var request = URLRequest(url: Self.latestReleaseAPIURL)
            request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            request.setValue("Typeitdown/\(currentVersion)", forHTTPHeaderField: "User-Agent")
            request.timeoutInterval = 15

            let (data, response) = try await fetch(request)
            guard let http = response as? HTTPURLResponse else {
                throw UpdateError.invalidResponse
            }

            guard (200...299).contains(http.statusCode) else {
                if http.statusCode == 403 {
                    throw UpdateError.rateLimited
                }
                throw UpdateError.httpStatus(http.statusCode)
            }

            let decoded = try JSONDecoder().decode(GitHubReleaseResponse.self, from: data)
            let release = parseRelease(decoded)
            guard let candidate = SemVer(release.version), let current = SemVer(currentVersion) else {
                throw UpdateError.invalidResponse
            }
            recordCheckDate()
            state = candidate > current ? .updateAvailable(release) : .upToDate(latestVersion: release.version)
        } catch {
            state = .error(friendlyErrorMessage(for: error))
        }
    }

    func skipVersion(_ version: String) {
        skippedVersion = version
        state = .idle
    }

    // MARK: - Helpers

    private func recordCheckDate() {
        let now = Date()
        lastCheckedDate = now
        UserDefaults.standard.set(now, forKey: Self.lastCheckDateKey)
    }

    private func parseRelease(_ decoded: GitHubReleaseResponse) -> UpdateReleaseInfo {
        let rawTag = decoded.tagName.trimmingCharacters(in: .whitespacesAndNewlines)
        let version = rawTag.hasPrefix("v") || rawTag.hasPrefix("V") ? String(rawTag.dropFirst()) : rawTag

        let iso = ISO8601DateFormatter()
        let publishedDate = decoded.publishedAt.flatMap { iso.date(from: $0) }

        let cleanNotes = (decoded.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        let title = decoded.name ?? ""
        return UpdateReleaseInfo(
            version: version,
            title: title.isEmpty ? "Typeitdown \(version)" : title,
            releaseNotes: cleanNotes.isEmpty ? "Bug fixes and improvements." : cleanNotes,
            publishedAt: publishedDate
        )
    }

    private func friendlyErrorMessage(for error: Error) -> String {
        if let updateError = error as? UpdateError {
            return updateError.localizedDescription
        }
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain {
            switch nsError.code {
            case NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost:
                return "No internet connection. Please check your network and try again."
            case NSURLErrorTimedOut:
                return "The update check timed out. Please try again."
            default:
                break
            }
        }
        return error.localizedDescription
    }
}

enum UpdateError: LocalizedError, Sendable {
    case invalidResponse
    case rateLimited
    case httpStatus(Int)

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "Received an unexpected response from GitHub."
        case .rateLimited:
            return "GitHub API rate limit reached. Please try again later or open the Releases page."
        case .httpStatus(let code):
            return "GitHub returned HTTP \(code). Please try again later."
        }
    }
}
#endif
