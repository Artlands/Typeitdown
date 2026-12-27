import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    var appState: AppState?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard let url = urls.first, let appState else { return }
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
            appState.setWorkspaceFolder(url, switchToFilesTab: true)
        } else {
            appState.openFile(url: url)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let appState, appState.isDirty else {
            return .terminateNow
        }

        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "You have unsaved changes in \"\(appState.documentTitle)\"."
        alert.informativeText = "Do you want to save your changes before quitting?"
        alert.addButton(withTitle: "Save & Quit")
        alert.addButton(withTitle: "Quit Without Saving")
        alert.addButton(withTitle: "Cancel")

        let response = alert.runModal()
        switch response {
        case .alertFirstButtonReturn:
            Task { @MainActor in
                let saved = await appState.saveDocument()
                NSApp.reply(toApplicationShouldTerminate: saved)
            }
            return .terminateLater
        case .alertSecondButtonReturn:
            return .terminateNow
        default:
            return .terminateCancel
        }
    }
}

@main
struct TypeitdownApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var appState = AppState()

    var body: some Scene {
        WindowGroup("Typeitdown") {
            MainWindowView(appState: appState)
                .onAppear {
                    appDelegate.appState = appState
                    #if !APP_STORE
                    appState.updater.checkOnLaunchIfNeeded()
                    #endif
                }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1120, height: 760)
        .commands {
            #if !APP_STORE
            // MARK: App Menu -> Updates & Support
            CommandGroup(after: .appInfo) {
                Button("Check for Updates…") {
                    appState.checkForUpdates()
                }
                Divider()
                Button("Support Typeitdown (GitHub Sponsors)…") {
                    appState.isSupportSheetPresented = true
                }
            }
            #endif

            // MARK: File Menu
            CommandGroup(replacing: .newItem) {
                Button("New Document") {
                    appState.newDocument()
                }
                .keyboardShortcut("n", modifiers: .command)

                Button("Open…") {
                    appState.openFilePanel()
                }
                .keyboardShortcut("o", modifiers: .command)

                Button("Open Folder…") {
                    appState.openFolderPanel()
                }
                .keyboardShortcut("o", modifiers: [.command, .shift])

                Divider()

                Button("Save") {
                    Task { await appState.saveDocument() }
                }
                .keyboardShortcut("s", modifiers: .command)

                Button("Save As…") {
                    Task { await appState.saveDocumentAs() }
                }
                .keyboardShortcut("s", modifiers: [.command, .shift])

                Divider()

                Menu("Export") {
                    Button("PDF…") {
                        appState.exportPDF()
                    }
                    .keyboardShortcut("e", modifiers: [.command, .option])

                    Button("HTML…") {
                        appState.exportHTML()
                    }
                    .keyboardShortcut("e", modifiers: [.command, .option, .shift])
                }
            }

            // MARK: Edit -> Find & Replace
            CommandGroup(after: .textEditing) {
                Divider()
                Button("Find…") {
                    appState.openFind(showReplace: false)
                }
                .keyboardShortcut("f", modifiers: .command)

                Button("Find and Replace…") {
                    appState.openFind(showReplace: true)
                }
                .keyboardShortcut("f", modifiers: [.command, .option])

                Button("Find Next") {
                    appState.findNext()
                }
                .keyboardShortcut("g", modifiers: .command)

                Button("Find Previous") {
                    appState.findPrevious()
                }
                .keyboardShortcut("g", modifiers: [.command, .shift])
            }

            // MARK: Paragraph Menu (Typora-style)
            CommandMenu("Paragraph") {
                Button("Heading 1") { appState.runFormatCommand("heading", payload: 1) }
                    .keyboardShortcut("1", modifiers: .command)
                Button("Heading 2") { appState.runFormatCommand("heading", payload: 2) }
                    .keyboardShortcut("2", modifiers: .command)
                Button("Heading 3") { appState.runFormatCommand("heading", payload: 3) }
                    .keyboardShortcut("3", modifiers: .command)
                Button("Heading 4") { appState.runFormatCommand("heading", payload: 4) }
                    .keyboardShortcut("4", modifiers: .command)
                Button("Heading 5") { appState.runFormatCommand("heading", payload: 5) }
                    .keyboardShortcut("5", modifiers: .command)
                Button("Heading 6") { appState.runFormatCommand("heading", payload: 6) }
                    .keyboardShortcut("6", modifiers: .command)
                Button("Paragraph") { appState.runFormatCommand("paragraph") }
                    .keyboardShortcut("0", modifiers: .command)

                Divider()

                Button("Table") { appState.runFormatCommand("table") }
                    .keyboardShortcut("t", modifiers: [.command, .option])
                Button("Code Fences") { appState.runFormatCommand("codeBlock", payload: "swift") }
                    .keyboardShortcut("c", modifiers: [.command, .option])
                Button("Mermaid Diagram") { appState.runFormatCommand("mermaidBlock") }
                    .keyboardShortcut("d", modifiers: [.command, .option])
                Button("Math Block") { appState.runFormatCommand("mathBlock") }
                    .keyboardShortcut("m", modifiers: [.command, .option])

                Divider()

                Button("Quote") { appState.runFormatCommand("blockquote") }
                    .keyboardShortcut("q", modifiers: [.command, .option])
                Button("Ordered List") { appState.runFormatCommand("orderedList") }
                    .keyboardShortcut("o", modifiers: [.command, .option])
                Button("Unordered List") { appState.runFormatCommand("bulletList") }
                    .keyboardShortcut("u", modifiers: [.command, .option])
                Button("Task List") { appState.runFormatCommand("taskList") }
                    .keyboardShortcut("x", modifiers: [.command, .option])
                Button("Horizontal Line") { appState.runFormatCommand("horizontalRule") }
            }

            // MARK: Format Menu (Typora-style)
            CommandMenu("Format") {
                Button("Strong") { appState.runFormatCommand("bold") }
                    .keyboardShortcut("b", modifiers: .command)
                Button("Emphasis") { appState.runFormatCommand("italic") }
                    .keyboardShortcut("i", modifiers: .command)
                Button("Underline") { appState.runFormatCommand("underline") }
                    .keyboardShortcut("u", modifiers: .command)
                Button("Code") { appState.runFormatCommand("code") }
                    .keyboardShortcut("`", modifiers: .control)
                Button("Inline Math") { appState.runFormatCommand("mathInline") }
                Button("Strike") { appState.runFormatCommand("strike") }
                    .keyboardShortcut("x", modifiers: [.control, .shift])
                Button("Highlight") { appState.runFormatCommand("highlight") }
                    .keyboardShortcut("h", modifiers: [.command, .shift])

                Divider()

                Button("Hyperlink…") { appState.insertLinkPrompt() }
                    .keyboardShortcut("k", modifiers: .command)
                Button("Insert Image…") { appState.insertImageFromPanel() }
                    .keyboardShortcut("i", modifiers: [.command, .shift])

                Divider()

                Button("Clear Format") { appState.runFormatCommand("clearFormat") }
                    .keyboardShortcut("\\", modifiers: .command)
            }

            // MARK: View Menu (integrated into native macOS View menu)
            CommandGroup(replacing: .sidebar) {
                Button(appState.isSidebarVisible ? "Hide Sidebar" : "Show Sidebar") {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        appState.isSidebarVisible.toggle()
                    }
                }
                .keyboardShortcut("l", modifiers: [.command, .shift])

                Button("Outline") {
                    appState.sidebarTab = .outline
                    appState.isSidebarVisible = true
                }
                .keyboardShortcut("1", modifiers: [.command, .control])

                Button("Files") {
                    appState.sidebarTab = .files
                    appState.isSidebarVisible = true
                }
                .keyboardShortcut("2", modifiers: [.command, .control])

                Divider()

                Toggle("Source Code Mode", isOn: $appState.isSourceMode)
                    .keyboardShortcut("/", modifiers: .command)

                Toggle("Focus Mode", isOn: $appState.isFocusMode)
                    .keyboardShortcut(.init(Character(UnicodeScalar(NSF8FunctionKey)!)), modifiers: [])

                Toggle("Typewriter Mode", isOn: $appState.isTypewriterMode)
                    .keyboardShortcut(.init(Character(UnicodeScalar(NSF9FunctionKey)!)), modifiers: [])

                Menu("Typewriter Model") {
                    ForEach(TypewriterModel.allCases) { model in
                        Button {
                            appState.typewriterModel = model
                            if !appState.isTypewriterMode {
                                appState.isTypewriterMode = true
                            }
                        } label: {
                            if appState.typewriterModel == model {
                                Label(model.displayName, systemImage: "checkmark")
                            } else {
                                Text(model.displayName)
                            }
                        }
                    }
                }

                Toggle("Markdown Cheatsheet", isOn: $appState.isCheatsheetVisible)
                    .keyboardShortcut("m", modifiers: [.command, .shift])

                if appState.isTypewriterMode && appState.isCheatsheetVisible {
                    Button(appState.cheatsheetSide == .right ? "Move Cheatsheet Note to Left" : "Move Cheatsheet Note to Right") {
                        withAnimation(.spring(response: 0.30, dampingFraction: 0.84)) {
                            appState.toggleCheatsheetSide()
                        }
                    }
                }

                Divider()

                Button("Zoom In") { appState.zoomIn() }
                    .keyboardShortcut("=", modifiers: .command)
                Button("Zoom Out") { appState.zoomOut() }
                    .keyboardShortcut("-", modifiers: .command)
                Button("Actual Size") { appState.resetZoom() }
                    .keyboardShortcut("0", modifiers: [.command, .control])
            }

            // MARK: Themes Menu
            CommandMenu("Themes") {
                ForEach(EditorTheme.allCases) { theme in
                    Button {
                        appState.theme = theme
                    } label: {
                        if appState.theme == theme {
                            Label(theme.displayName, systemImage: "checkmark")
                        } else {
                            Text(theme.displayName)
                        }
                    }
                }
            }

            // MARK: Help Menu
            CommandGroup(replacing: .help) {
                Button(appState.isCheatsheetVisible ? "Hide Markdown Cheatsheet" : "Show Markdown Cheatsheet") {
                    appState.isCheatsheetVisible.toggle()
                }
                Button("Typeitdown Help") {
                    NSWorkspace.shared.open(URL(string: "https://github.com/Artlands/Typeitdown/blob/main/SUPPORT.md")!)
                }
                Button("Privacy Policy") {
                    NSWorkspace.shared.open(URL(string: "https://github.com/Artlands/Typeitdown/blob/main/PRIVACY.md")!)
                }
                #if !APP_STORE
                Button("Check for Updates…") {
                    appState.checkForUpdates()
                }
                Divider()
                Button("Support Typeitdown…") {
                    appState.isSupportSheetPresented = true
                }
                Button("Sponsor on GitHub") {
                    NSWorkspace.shared.open(SupportLinks.githubSponsors)
                }
                Button("Donate via PayPal") {
                    NSWorkspace.shared.open(SupportLinks.paypal)
                }
                #endif
            }
        }
    }
}
