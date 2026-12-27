import AppKit
import Foundation
import UniformTypeIdentifiers

@MainActor
enum FileService {
    nonisolated static let markdownExtensions: Set<String> = ["md", "markdown", "mdown", "mkd", "mkdn", "txt"]
    static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "gif", "webp", "svg", "heic"]
    private nonisolated static let ignoredNames: Set<String> = [
        ".git", ".svn", ".hg", ".DS_Store", "node_modules", ".build", ".swiftpm", "DerivedData"
    ]

    nonisolated static func isMarkdownFile(_ url: URL) -> Bool {
        markdownExtensions.contains(url.pathExtension.lowercased())
    }

    static func isImageFile(_ url: URL) -> Bool {
        imageExtensions.contains(url.pathExtension.lowercased())
    }

    nonisolated static func scanFolder(at rootURL: URL, maxDepth: Int = 5) -> [FileTreeItem] {
        scanDirectory(url: rootURL, depth: 0, maxDepth: maxDepth)
    }

    private nonisolated static func scanDirectory(url: URL, depth: Int, maxDepth: Int) -> [FileTreeItem] {
        guard !Task.isCancelled, depth <= maxDepth else { return [] }
        let fm = FileManager.default
        guard let contents = try? fm.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: [.isDirectoryKey, .isHiddenKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var folders: [FileTreeItem] = []
        var files: [FileTreeItem] = []

        for itemURL in contents {
            if Task.isCancelled { return [] }
            let name = itemURL.lastPathComponent
            if ignoredNames.contains(name) || name.hasPrefix(".") { continue }

            let values = try? itemURL.resourceValues(forKeys: [.isDirectoryKey])
            let isDir = values?.isDirectory ?? false

            if isDir {
                let children = scanDirectory(url: itemURL, depth: depth + 1, maxDepth: maxDepth)
                folders.append(FileTreeItem(url: itemURL, name: name, isDirectory: true, children: children))
            } else if isMarkdownFile(itemURL) {
                files.append(FileTreeItem(url: itemURL, name: name, isDirectory: false, children: nil))
            }
        }

        folders.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        files.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        return folders + files
    }

    static func readText(at url: URL) throws -> String {
        try String(contentsOf: url, encoding: .utf8)
    }

    static func writeText(_ text: String, to url: URL) throws {
        try text.write(to: url, atomically: true, encoding: .utf8)
    }

    static func showOpenFilePanel() -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [
            UTType(filenameExtension: "md") ?? .plainText,
            UTType(filenameExtension: "markdown") ?? .plainText,
            .plainText
        ]
        panel.title = "Open Markdown File"
        return panel.runModal() == .OK ? panel.url : nil
    }

    static func showOpenFolderPanel() -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.title = "Open Workspace Folder"
        panel.prompt = "Open Folder"
        return panel.runModal() == .OK ? panel.url : nil
    }

    static func showOpenImagePanel() -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.image]
        panel.title = "Insert Image"
        panel.prompt = "Insert"
        return panel.runModal() == .OK ? panel.url : nil
    }

    static func showSaveMarkdownPanel(suggestedName: String, directory: URL?) -> URL? {
        let panel = NSSavePanel()
        panel.title = "Save Markdown Document"
        panel.nameFieldStringValue = suggestedName.hasSuffix(".md") ? suggestedName : "\(suggestedName).md"
        panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
        panel.canCreateDirectories = true
        if let directory {
            panel.directoryURL = directory
        }
        return panel.runModal() == .OK ? panel.url : nil
    }

    static func showExportPanel(suggestedBaseName: String, ext: String, contentType: UTType, title: String) -> URL? {
        let panel = NSSavePanel()
        panel.title = title
        panel.nameFieldStringValue = "\(suggestedBaseName).\(ext)"
        panel.allowedContentTypes = [contentType]
        panel.canCreateDirectories = true
        return panel.runModal() == .OK ? panel.url : nil
    }

    static func relativePath(from baseDir: URL?, to target: URL) -> String {
        guard let baseDir else { return target.path }
        let baseComponents = baseDir.standardizedFileURL.pathComponents
        let targetComponents = target.standardizedFileURL.pathComponents
        var commonCount = 0
        while commonCount < min(baseComponents.count, targetComponents.count),
              baseComponents[commonCount] == targetComponents[commonCount] {
            commonCount += 1
        }
        if commonCount == 0 { return target.path }
        let upCount = baseComponents.count - commonCount
        let upParts = Array(repeating: "..", count: upCount)
        let downParts = Array(targetComponents[commonCount...])
        return (upParts + downParts).joined(separator: "/")
    }

    static func revealInFinder(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    static func trashItem(_ url: URL) throws {
        try FileManager.default.trashItem(at: url, resultingItemURL: nil)
    }

    static func promptForText(title: String, message: String, defaultValue: String, confirmTitle: String = "Create") -> String? {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: confirmTitle)
        alert.addButton(withTitle: "Cancel")

        let input = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        input.stringValue = defaultValue
        alert.accessoryView = input
        alert.window.initialFirstResponder = input

        let response = alert.runModal()
        guard response == .alertFirstButtonReturn else { return nil }
        let value = input.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    static func showError(title: String, message: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    /// Prompts user if current document has unsaved changes. Returns `true` if safe to continue.
    static func confirmDiscardUnsaved(documentName: String, onSave: () async -> Bool) async -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Do you want to save the changes made to \"\(documentName)\"?"
        alert.informativeText = "Your changes will be lost if you don't save them."
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Don't Save")
        alert.addButton(withTitle: "Cancel")

        let response = alert.runModal()
        switch response {
        case .alertFirstButtonReturn:
            return await onSave()
        case .alertSecondButtonReturn:
            return true
        default:
            return false
        }
    }
}
