import SwiftUI

public enum EditorTheme: String, CaseIterable, Identifiable, Sendable {
    case github = "github"
    case light = "light"
    case dark = "dark"
    case newsprint = "newsprint"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .github: return "GitHub"
        case .light: return "Light"
        case .dark: return "Dark"
        case .newsprint: return "Newsprint"
        }
    }

    public var isDark: Bool {
        self == .dark
    }

    public var preferredColorScheme: ColorScheme {
        isDark ? .dark : .light
    }

    public var pageBackground: Color {
        switch self {
        case .github: return Color(red: 1.0, green: 1.0, blue: 1.0)
        case .light: return Color(red: 0.988, green: 0.988, blue: 0.988)
        case .dark: return Color(red: 0.118, green: 0.133, blue: 0.153)
        case .newsprint: return Color(red: 0.953, green: 0.949, blue: 0.933)
        }
    }

    public var chromeBackground: Color {
        switch self {
        case .github: return Color(red: 0.965, green: 0.973, blue: 0.980)
        case .light: return Color(red: 0.955, green: 0.960, blue: 0.968)
        case .dark: return Color(red: 0.145, green: 0.165, blue: 0.192)
        case .newsprint: return Color(red: 0.922, green: 0.914, blue: 0.886)
        }
    }

    public var nsBackgroundColor: NSColor {
        switch self {
        case .github: return NSColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1.0)
        case .light: return NSColor(red: 0.988, green: 0.988, blue: 0.988, alpha: 1.0)
        case .dark: return NSColor(red: 0.118, green: 0.133, blue: 0.153, alpha: 1.0)
        case .newsprint: return NSColor(red: 0.953, green: 0.949, blue: 0.933, alpha: 1.0)
        }
    }
}

public enum SidebarTab: String, CaseIterable, Identifiable, Sendable {
    case files
    case outline

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .files: return "Files"
        case .outline: return "Outline"
        }
    }
}

public enum CheatsheetSide: String, CaseIterable, Identifiable, Sendable {
    case left
    case right

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .left: return "Left"
        case .right: return "Right"
        }
    }
}

public enum TypewriterModel: String, CaseIterable, Identifiable, Sendable {
    case classic = "classic"
    case valentine = "valentine"
    case brass = "brass"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .classic: return "Classic Enamel (1950s)"
        case .valentine: return "Valentine Red (1969)"
        case .brass: return "Royal Brass (1920s)"
        }
    }
}

public struct FileTreeItem: Identifiable, Hashable, Sendable {
    public var id: URL { url }
    public let url: URL
    public let name: String
    public let isDirectory: Bool
    public var children: [FileTreeItem]?

    public init(url: URL, name: String, isDirectory: Bool, children: [FileTreeItem]? = nil) {
        self.url = url
        self.name = name
        self.isDirectory = isDirectory
        self.children = children
    }
}

public struct OutlineHeading: Identifiable, Equatable, Sendable {
    public var id: Int { index }
    public let index: Int
    public let level: Int
    public let text: String
}

public struct DocumentStats: Equatable, Sendable {
    public var words: Int = 0
    public var characters: Int = 0
    public var charactersNoSpaces: Int = 0
    public var lines: Int = 0
    public var readingTimeMinutes: Int = 1
}
