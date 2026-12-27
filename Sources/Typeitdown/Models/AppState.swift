import AppKit
import Foundation
import Observation
import SwiftUI
import UniformTypeIdentifiers

@MainActor
@Observable
final class AppState {
    // Document state
    var currentFileURL: URL?
    var markdownContent: String = ""
    private(set) var isDirty: Bool = false
    private(set) var documentID = UUID()
    private var revision = 0

    func editorDidChange() {
        revision += 1
        isDirty = true
    }

    @ObservationIgnored
    private var workspaceScan: Task<[FileTreeItem], Never>?

    // Workspace state
    var workspaceFolderURL: URL?
    var fileTree: [FileTreeItem] = []
    var fileSearchFilter: String = ""

    // Outline & Stats
    var outline: [OutlineHeading] = []
    var activeHeadingIndex: Int = -1
    var stats: DocumentStats = DocumentStats()

    // Editor Preferences (persisted)
    var theme: EditorTheme {
        didSet {
            UserDefaults.standard.set(theme.rawValue, forKey: "typeitdown.theme")
            bridge.setTheme(theme)
        }
    }

    var isSourceMode: Bool = false {
        didSet {
            bridge.setSourceMode(isSourceMode)
        }
    }

    var isFocusMode: Bool = false {
        didSet {
            UserDefaults.standard.set(isFocusMode, forKey: "typeitdown.focusMode")
            bridge.setFocusMode(isFocusMode)
        }
    }

    var isTypewriterMode: Bool = false {
        didSet {
            UserDefaults.standard.set(isTypewriterMode, forKey: "typeitdown.typewriterMode")
            bridge.setTypewriterMode(isTypewriterMode)
        }
    }

    var typewriterModel: TypewriterModel = .classic {
        didSet {
            UserDefaults.standard.set(typewriterModel.rawValue, forKey: "typeitdown.typewriterModel")
            bridge.setTypewriterModel(typewriterModel)
        }
    }

    var isSidebarVisible: Bool = true {
        didSet {
            UserDefaults.standard.set(isSidebarVisible, forKey: "typeitdown.sidebarVisible")
        }
    }

    var isCheatsheetVisible: Bool = false {
        didSet {
            UserDefaults.standard.set(isCheatsheetVisible, forKey: "typeitdown.cheatsheetVisible")
            bridge.setCheatsheetLayout(visible: isCheatsheetVisible, side: cheatsheetSide)
        }
    }

    var cheatsheetSide: CheatsheetSide = .right {
        didSet {
            UserDefaults.standard.set(cheatsheetSide.rawValue, forKey: "typeitdown.cheatsheetSide")
            bridge.setCheatsheetLayout(visible: isCheatsheetVisible, side: cheatsheetSide)
        }
    }

    var cheatsheetNoteOffset: CGSize = .zero {
        didSet {
            UserDefaults.standard.set(Double(cheatsheetNoteOffset.width), forKey: "typeitdown.cheatsheetNoteOffsetX")
            UserDefaults.standard.set(Double(cheatsheetNoteOffset.height), forKey: "typeitdown.cheatsheetNoteOffsetY")
        }
    }

    func toggleCheatsheetSide() {
        cheatsheetSide = (cheatsheetSide == .right) ? .left : .right
        cheatsheetNoteOffset = .zero
    }

    func resetCheatsheetNoteOffset() {
        cheatsheetNoteOffset = .zero
    }

    var sidebarTab: SidebarTab = .outline {
        didSet {
            UserDefaults.standard.set(sidebarTab.rawValue, forKey: "typeitdown.sidebarTab")
        }
    }

    var isFullScreen: Bool = false
    #if !APP_STORE
    var isSupportSheetPresented: Bool = false
    var isUpdateSheetPresented: Bool = false

    // Release notifications (GitHub Releases)
    let updater = UpdateService()

    func checkForUpdates() {
        isUpdateSheetPresented = true
        Task { await updater.checkForUpdates() }
    }

    #endif

    func handleFullScreenChanged(_ entered: Bool) {
        if isFullScreen != entered {
            isFullScreen = entered
        }
    }

    var fontScale: Double = 1.0 {
        didSet {
            let rounded = (fontScale * 10).rounded() / 10
            let clamped = max(0.7, min(2.0, rounded))
            if abs(clamped - fontScale) > 0.0001 {
                fontScale = clamped
                return
            }
            UserDefaults.standard.set(fontScale, forKey: "typeitdown.fontScale")
            bridge.setFontScale(fontScale)
        }
    }

    var zoomPercent: Int {
        Int((fontScale * 100).rounded())
    }

    func zoomIn() {
        fontScale = min(2.0, ((fontScale + 0.1) * 10).rounded() / 10)
    }

    func zoomOut() {
        fontScale = max(0.7, ((fontScale - 0.1) * 10).rounded() / 10)
    }

    func resetZoom() {
        fontScale = 1.0
    }

    func toggleFullScreen() {
        if let win = NSApp.keyWindow ?? NSApp.mainWindow ?? NSApp.windows.first(where: { $0.isVisible }) {
            win.toggleFullScreen(nil)
        }
    }

    // Find & Replace UI state
    var isFindBarVisible: Bool = false
    var isReplaceVisible: Bool = false
    var findQuery: String = ""
    var replaceQuery: String = ""
    var findCaseSensitive: Bool = false
    var findUseRegex: Bool = false
    var findMatchCurrent: Int = 0
    var findMatchTotal: Int = 0
    var findFocusTrigger: Int = 0

    // Toast notification
    var toastMessage: String?
    private var toastTask: Task<Void, Never>?

    // Editor WebView bridge (single stable instance owned by AppState)
    @ObservationIgnored
    lazy var bridge: EditorBridgeController = EditorBridgeController(appState: self)

    init() {
        let defaults = UserDefaults.standard
        if let savedTheme = defaults.string(forKey: "typeitdown.theme"),
           let parsed = EditorTheme(rawValue: savedTheme) {
            self.theme = parsed
        } else {
            self.theme = .github
        }

        self.isFocusMode = defaults.bool(forKey: "typeitdown.focusMode")
        self.isTypewriterMode = defaults.bool(forKey: "typeitdown.typewriterMode")
        if let savedModel = defaults.string(forKey: "typeitdown.typewriterModel"),
           let parsedModel = TypewriterModel(rawValue: savedModel) {
            self.typewriterModel = parsedModel
        }

        if defaults.object(forKey: "typeitdown.sidebarVisible") != nil {
            self.isSidebarVisible = defaults.bool(forKey: "typeitdown.sidebarVisible")
        }
        self.isCheatsheetVisible = defaults.bool(forKey: "typeitdown.cheatsheetVisible")
        if let savedSide = defaults.string(forKey: "typeitdown.cheatsheetSide"),
           let parsedSide = CheatsheetSide(rawValue: savedSide) {
            self.cheatsheetSide = parsedSide
        }
        if defaults.object(forKey: "typeitdown.cheatsheetNoteOffsetX") != nil ||
           defaults.object(forKey: "typeitdown.cheatsheetNoteOffsetY") != nil {
            self.cheatsheetNoteOffset = CGSize(
                width: defaults.double(forKey: "typeitdown.cheatsheetNoteOffsetX"),
                height: defaults.double(forKey: "typeitdown.cheatsheetNoteOffsetY")
            )
        }
        if let savedTab = defaults.string(forKey: "typeitdown.sidebarTab"),
           let parsedTab = SidebarTab(rawValue: savedTab) {
            self.sidebarTab = parsedTab
        }
        let savedScale = defaults.double(forKey: "typeitdown.fontScale")
        if savedScale >= 0.7 && savedScale <= 2.0 {
            self.fontScale = savedScale
        }

        // Load sample welcome content initially
        if let welcomeURL = ResourceLocator.sampleWelcomeURL(),
           let content = try? String(contentsOf: welcomeURL, encoding: .utf8) {
            self.markdownContent = content
        } else {
            self.markdownContent = "# Untitled\n\nStart writing in Markdown...\n"
        }

        #if !APP_STORE
        // Restore last opened workspace folder if still present
        if let savedFolderPath = defaults.string(forKey: "typeitdown.lastFolder") {
            let folderURL = URL(fileURLWithPath: savedFolderPath)
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: folderURL.path, isDirectory: &isDir), isDir.boolValue {
                self.workspaceFolderURL = folderURL
                refreshWorkspace()
            }
        }
        #endif
    }

    var documentTitle: String {
        currentFileURL?.lastPathComponent ?? "Untitled.md"
    }

    var documentBaseName: String {
        currentFileURL?.deletingPathExtension().lastPathComponent ?? "Untitled"
    }

    var currentDirectoryURL: URL? {
        currentFileURL?.deletingLastPathComponent() ?? workspaceFolderURL
    }

    var filteredFileTree: [FileTreeItem] {
        let query = fileSearchFilter.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return fileTree }
        return filterItems(fileTree, query: query)
    }

    private func filterItems(_ items: [FileTreeItem], query: String) -> [FileTreeItem] {
        var result: [FileTreeItem] = []
        for item in items {
            if item.isDirectory {
                let nameMatches = item.name.lowercased().contains(query)
                let matchedChildren = filterItems(item.children ?? [], query: query)
                if !matchedChildren.isEmpty || nameMatches {
                    let displayChildren = matchedChildren.isEmpty && nameMatches ? (item.children ?? []) : matchedChildren
                    result.append(FileTreeItem(url: item.url, name: item.name, isDirectory: true, children: displayChildren))
                }
            } else if item.name.lowercased().contains(query) {
                result.append(item)
            }
        }
        return result
    }

    func showToast(_ message: String) {
        toastTask?.cancel()
        toastMessage = message
        toastTask = Task {
            try? await Task.sleep(for: .seconds(2.2))
            if !Task.isCancelled {
                toastMessage = nil
            }
        }
    }

    func onEditorReady() {
        bridge.setTheme(theme)
        bridge.setFocusMode(isFocusMode)
        bridge.setTypewriterModel(typewriterModel)
        bridge.setTypewriterMode(isTypewriterMode)
        bridge.setCheatsheetLayout(visible: isCheatsheetVisible, side: cheatsheetSide)
        bridge.setFontScale(fontScale)
        bridge.setSourceMode(isSourceMode)
        bridge.loadMarkdown(markdownContent)
    }

    // MARK: - Document Actions

    func newDocument() {
        Task {
            if isDirty {
                let canProceed = await FileService.confirmDiscardUnsaved(documentName: documentTitle) {
                    await self.saveDocument()
                }
                guard canProceed else { return }
            }
            documentID = UUID()
            currentFileURL = nil
            markdownContent = ""
            isDirty = false
            outline = []
            activeHeadingIndex = -1
            findMatchCurrent = 0
            findMatchTotal = 0
            bridge.loadMarkdown("")
        }
    }

    func openFilePanel() {
        guard let url = FileService.showOpenFilePanel() else { return }
        openFile(url: url)
    }

    func openFile(url: URL) {
        Task {
            if currentFileURL?.standardizedFileURL == url.standardizedFileURL { return }
            if isDirty {
                let canProceed = await FileService.confirmDiscardUnsaved(documentName: documentTitle) {
                    await self.saveDocument()
                }
                guard canProceed else { return }
            }

            do {
                let text = try FileService.readText(at: url)
                documentID = UUID()
                currentFileURL = url.standardizedFileURL
                markdownContent = text
                isDirty = false
                findMatchCurrent = 0
                findMatchTotal = 0
                bridge.loadMarkdown(text)

                #if !APP_STORE
                // If no workspace folder is open yet, open the file's parent folder
                if workspaceFolderURL == nil {
                    setWorkspaceFolder(url.deletingLastPathComponent(), switchToFilesTab: false)
                }
                #endif
            } catch {
                FileService.showError(title: "Could Not Open File", message: error.localizedDescription)
            }
        }
    }

    func openFolderPanel() {
        guard let url = FileService.showOpenFolderPanel() else { return }
        setWorkspaceFolder(url, switchToFilesTab: true)
    }

    func setWorkspaceFolder(_ url: URL, switchToFilesTab: Bool = true) {
        if workspaceFolderURL != url { fileTree = [] }
        workspaceFolderURL = url
        #if !APP_STORE
        UserDefaults.standard.set(url.path, forKey: "typeitdown.lastFolder")
        #endif
        refreshWorkspace()
        if switchToFilesTab {
            sidebarTab = .files
            isSidebarVisible = true
        }
    }

    func refreshWorkspace() {
        workspaceScan?.cancel()
        workspaceScan = nil
        guard let folder = workspaceFolderURL else {
            fileTree = []
            return
        }
        let scan = Task.detached(priority: .utility) {
            FileService.scanFolder(at: folder)
        }
        workspaceScan = scan
        Task { [weak self] in
            let tree = await scan.value
            guard let self, self.workspaceScan == scan, self.workspaceFolderURL == folder else { return }
            self.fileTree = tree
            self.workspaceScan = nil
        }
    }

    @discardableResult
    func saveDocument() async -> Bool {
        await saveDocument(asNewFile: currentFileURL == nil)
    }

    @discardableResult
    func saveDocumentAs() async -> Bool {
        await saveDocument(asNewFile: true)
    }

    private func saveDocument(asNewFile: Bool) async -> Bool {
        let originalID = documentID
        let originalURL = currentFileURL
        let destination = asNewFile
            ? FileService.showSaveMarkdownPanel(suggestedName: documentBaseName, directory: currentDirectoryURL)
            : originalURL
        guard let destination, originalID == documentID, originalURL == currentFileURL else { return false }

        do {
            try await writeDocument(to: destination) { id in
                await self.bridge.fetchMarkdown(documentID: id)
            }
            if asNewFile { refreshWorkspace() }
            showToast("Saved \(destination.lastPathComponent)")
            return true
        } catch {
            FileService.showError(title: "Save Failed", message: error.localizedDescription)
            return false
        }
    }

    enum SaveError: LocalizedError {
        case editorUnavailable, documentChanged

        var errorDescription: String? {
            switch self {
            case .editorUnavailable: return "Could not read the current text from the editor. Please try saving again."
            case .documentChanged: return "The document changed during the save. Please try again."
            }
        }
    }

    func writeDocument(to destination: URL, fetch: (UUID) async -> String?) async throws {
        let id = documentID
        let url = currentFileURL
        let version = revision
        guard let latest = await fetch(id) else { throw SaveError.editorUnavailable }
        guard id == documentID, url == currentFileURL, version == revision else {
            throw SaveError.documentChanged
        }
        try FileService.writeText(latest, to: destination)
        currentFileURL = destination
        markdownContent = latest
        isDirty = false
    }

    // MARK: - Workspace File Management

    private func isValidSingleName(_ name: String) -> Bool {
        !name.isEmpty && !name.contains("/") && name != "." && name != ".."
    }

    func createNewFileInWorkspace(parentFolder: URL? = nil) {
        guard let targetFolder = parentFolder ?? workspaceFolderURL else {
            openFolderPanel()
            return
        }
        guard let rawName = FileService.promptForText(
            title: "New Markdown File",
            message: "Enter a name for the new file:",
            defaultValue: "Untitled.md"
        ) else { return }

        guard isValidSingleName(rawName) else {
            FileService.showError(title: "Invalid File Name", message: "File names cannot contain '/' or be '.' or '..'.")
            return
        }

        let filename = rawName.contains(".") ? rawName : "\(rawName).md"
        let fileURL = targetFolder.appendingPathComponent(filename)
        if FileManager.default.fileExists(atPath: fileURL.path) {
            FileService.showError(title: "File Exists", message: "\"\(filename)\" already exists.")
            return
        }

        let headingTitle = fileURL.deletingPathExtension().lastPathComponent
        do {
            try FileService.writeText("# \(headingTitle)\n\n", to: fileURL)
            refreshWorkspace()
            openFile(url: fileURL)
        } catch {
            FileService.showError(title: "Could Not Create File", message: error.localizedDescription)
        }
    }

    func createNewFolderInWorkspace(parentFolder: URL? = nil) {
        guard let targetFolder = parentFolder ?? workspaceFolderURL else {
            openFolderPanel()
            return
        }
        guard let name = FileService.promptForText(
            title: "New Folder",
            message: "Enter a name for the new folder:",
            defaultValue: "Notes"
        ) else { return }

        guard isValidSingleName(name) else {
            FileService.showError(title: "Invalid Folder Name", message: "Folder names cannot contain '/' or be '.' or '..'.")
            return
        }

        let folderURL = targetFolder.appendingPathComponent(name)
        do {
            try FileManager.default.createDirectory(at: folderURL, withIntermediateDirectories: false)
            refreshWorkspace()
        } catch {
            FileService.showError(title: "Could Not Create Folder", message: error.localizedDescription)
        }
    }

    func renameWorkspaceItem(_ item: FileTreeItem) {
        guard let newName = FileService.promptForText(
            title: "Rename",
            message: "Enter a new name for \"\(item.name)\":",
            defaultValue: item.name,
            confirmTitle: "Rename"
        ) else { return }

        guard isValidSingleName(newName) else {
            FileService.showError(title: "Invalid Name", message: "Names cannot contain '/' or be '.' or '..'.")
            return
        }

        let sourceURL = item.url.standardizedFileURL
        let destURL = sourceURL.deletingLastPathComponent().appendingPathComponent(newName).standardizedFileURL
        guard destURL != sourceURL else { return }
        do {
            try FileManager.default.moveItem(at: sourceURL, to: destURL)
            if let openURL = currentFileURL?.standardizedFileURL {
                if openURL == sourceURL {
                    currentFileURL = destURL
                } else if item.isDirectory {
                    let prefix = sourceURL.path.hasSuffix("/") ? sourceURL.path : sourceURL.path + "/"
                    if openURL.path.hasPrefix(prefix) {
                        let relative = String(openURL.path.dropFirst(prefix.count))
                        currentFileURL = destURL.appendingPathComponent(relative).standardizedFileURL
                    }
                }
            }
            refreshWorkspace()
        } catch {
            FileService.showError(title: "Rename Failed", message: error.localizedDescription)
        }
    }

    func deleteWorkspaceItem(_ item: FileTreeItem) {
        let sourceURL = item.url.standardizedFileURL
        do {
            try FileService.trashItem(sourceURL)
            if let openURL = currentFileURL?.standardizedFileURL {
                let prefix = sourceURL.path.hasSuffix("/") ? sourceURL.path : sourceURL.path + "/"
                if openURL == sourceURL || (item.isDirectory && openURL.path.hasPrefix(prefix)) {
                    currentFileURL = nil
                    isDirty = true
                }
            }
            refreshWorkspace()
            showToast("Moved \"\(item.name)\" to Trash")
        } catch {
            FileService.showError(title: "Delete Failed", message: error.localizedDescription)
        }
    }

    // MARK: - Formatting & Insert

    func runFormatCommand(_ cmd: String, payload: Any? = nil) {
        bridge.runFormatCommand(cmd, payload: payload)
    }

    func insertImageFromPanel() {
        guard let url = FileService.showOpenImagePanel() else { return }
        insertImage(url: url)
    }

    func insertImage(url: URL) {
        let src = FileService.relativePath(from: currentDirectoryURL, to: url)
        let alt = url.deletingPathExtension().lastPathComponent
        bridge.runFormatCommand("image", payload: ["src": src, "alt": alt])
    }

    func insertLinkPrompt() {
        guard let url = FileService.promptForText(
            title: "Insert Hyperlink",
            message: "Enter the link URL:",
            defaultValue: "https://",
            confirmTitle: "Insert"
        ) else { return }
        bridge.runFormatCommand("link", payload: url)
    }

    func scrollToHeading(_ heading: OutlineHeading) {
        activeHeadingIndex = heading.index
        bridge.scrollToHeading(heading.index)
    }

    // MARK: - Find & Replace

    func openFind(showReplace: Bool = false) {
        isFindBarVisible = true
        if showReplace {
            isReplaceVisible = true
        }
        findFocusTrigger += 1
        if !findQuery.isEmpty {
            performFind()
        }
    }

    func closeFind() {
        isFindBarVisible = false
        bridge.clearFind()
        findMatchCurrent = 0
        findMatchTotal = 0
    }

    func performFind() {
        bridge.find(query: findQuery, caseSensitive: findCaseSensitive, useRegex: findUseRegex)
    }

    func findNext() {
        bridge.findNext()
    }

    func findPrevious() {
        bridge.findPrevious()
    }

    func replaceCurrent() {
        bridge.replaceCurrent(replacement: replaceQuery)
    }

    func replaceAll() {
        bridge.replaceAll(replacement: replaceQuery)
    }

    // MARK: - Export (HTML & PDF)

    func exportHTML() {
        Task {
            guard let destURL = FileService.showExportPanel(
                suggestedBaseName: documentBaseName,
                ext: "html",
                contentType: .html,
                title: "Export as HTML"
            ) else { return }

            guard let html = await bridge.fetchStandaloneHTML(title: documentBaseName) else {
                FileService.showError(title: "Export Failed", message: "Could not render HTML output.")
                return
            }

            do {
                try html.write(to: destURL, atomically: true, encoding: .utf8)
                showToast("Exported \(destURL.lastPathComponent)")
            } catch {
                FileService.showError(title: "Export Failed", message: error.localizedDescription)
            }
        }
    }

    func exportPDF() {
        Task {
            guard let destURL = FileService.showExportPanel(
                suggestedBaseName: documentBaseName,
                ext: "pdf",
                contentType: .pdf,
                title: "Export as PDF"
            ) else { return }

            do {
                try await bridge.exportPaginatedPDF(to: destURL, title: documentBaseName)
                showToast("Exported \(destURL.lastPathComponent)")
            } catch {
                FileService.showError(title: "PDF Export Failed", message: error.localizedDescription)
            }
        }
    }
}
