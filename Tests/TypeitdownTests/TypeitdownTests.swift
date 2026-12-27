import AppKit
import Testing
import WebKit
@testable import Typeitdown

@MainActor
struct TypeitdownTests {
    @Test func saveRequiresCurrentContent() async throws {
        let app = AppState()
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        try FileService.writeText("original", to: file)
        app.currentFileURL = file
        app.markdownContent = "stale"
        app.editorDidChange()

        do {
            try await app.writeDocument(to: file) { _ in nil }
            Issue.record("Missing editor content was accepted")
        } catch AppState.SaveError.editorUnavailable {}
        do {
            try await app.writeDocument(to: file) { _ in
                app.currentFileURL = nil
                return "wrong file"
            }
            Issue.record("Document switch was ignored")
        } catch AppState.SaveError.documentChanged {}
        do {
            try await app.writeDocument(to: file) { _ in
                app.editorDidChange()
                return "old revision"
            }
            Issue.record("New edits were ignored")
        } catch AppState.SaveError.documentChanged {}
        #expect(app.isDirty)
        #expect(try FileService.readText(at: file) == "original")

        try await app.writeDocument(to: file) { id in
            #expect(id == app.documentID)
            return "current"
        }
        #expect(try FileService.readText(at: file) == "current")
        #expect(!app.isDirty)
    }

    #if !APP_STORE
    @Test func manualCheckDuringAutomaticFailure() async {
        var pending: CheckedContinuation<(Data, URLResponse), Error>?
        let updater = UpdateService { _ in
            try await withCheckedThrowingContinuation { pending = $0 }
        }
        let background = Task { await updater.checkForUpdates() }
        while pending == nil { await Task.yield() }
        await updater.checkForUpdates()
        pending?.resume(throwing: URLError(.notConnectedToInternet))
        await background.value
        guard case .error = updater.state else {
            Issue.record("The manual check has no visible failure")
            return
        }
    }

    #endif

    @Test func switchingWorkspacesDiscardsPreviousScan() async throws {
        let app = AppState()
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let next = dir.appendingPathComponent("next")
        try FileManager.default.createDirectory(at: next, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileService.writeText("A", to: dir.appendingPathComponent("a.md"))
        try FileService.writeText("B", to: next.appendingPathComponent("b.md"))
        app.workspaceFolderURL = dir
        app.refreshWorkspace()
        app.workspaceFolderURL = next
        app.refreshWorkspace()
        for _ in 0..<100 where app.fileTree.isEmpty {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(app.fileTree.map(\.name) == ["b.md"])
    }

    @Test func bundledEditor() async throws {
        _ = NSApplication.shared
        let app = AppState()
        app.markdownContent = "Start"
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: dir) }
        app.currentFileURL = dir.appendingPathComponent("sample.md")
        let bridge = app.bridge
        let view = bridge.webView
        defer { view.configuration.userContentController.removeScriptMessageHandler(forName: "typeitdown") }
        view.frame = NSRect(x: 0, y: 0, width: 1000, height: 720)
        for _ in 0..<200 {
            if await bridge.fetchMarkdown(documentID: app.documentID) != nil { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        let initial = await bridge.fetchMarkdown(documentID: app.documentID)
        try #require(initial == "Start\n")
        #expect(await bridge.fetchMarkdown(documentID: UUID()) == nil)

        func run(_ script: String) async throws -> String {
            let result = try await view.callAsyncJavaScript(
                "const app = window.typeitdown; " + script, arguments: [:], in: nil, contentWorld: .page
            )
            return try #require(result as? String)
        }

        let visualUndo = try await run("""
            app.loadMarkdown('First', 'a');
            app.wysiwyg.editor.commands.insertContent('edited');
            app.loadMarkdown('Second', 'b');
            const editor = app.wysiwyg.editor;
            if (editor.commands.undo()) throw Error('cross-document undo');
            editor.commands.insertContent('edit');
            if (!editor.commands.undo()) throw Error('ordinary undo failed');
            return app.getMarkdown();
            """)
        #expect(visualUndo == "Second\n")

        let sourceUndo = try await run("""
            app.setSourceMode(true);
            app.source.insertText('edited');
            app.loadMarkdown('Third', 'c');
            const target = app.source.view.contentDOM;
            const undo = () => target.dispatchEvent(new KeyboardEvent('keydown', {
                key: 'z', code: 'KeyZ', metaKey: true, bubbles: true, cancelable: true
            }));
            undo();
            if (app.getMarkdown() !== 'Third') throw Error('cross-document undo');
            app.source.insertText('edit');
            undo();
            return app.getMarkdown();
            """)
        #expect(sourceUndo == "Third")

        let nested = try await run(#"""
            app.loadMarkdown('- Example\n  ```swift\n  a\n\n\n  b\n  ```\n', 'd');
            app.setSourceMode(false);
            const saved = app.getMarkdown();
            app.setSourceMode(true);
            if (saved !== app.getMarkdown()) throw Error('different serializations');
            return saved;
            """#)
        #expect(nested == "- Example\n  ```swift\n  a\n\n\n  b\n  ```\n")

        let literal = try await run(#"""
            app.setSourceMode(false);
            app.loadMarkdown('\\*literal\\*', 'e');
            const saved = app.getMarkdown();
            app.loadMarkdown(saved, 'f');
            if (app.wysiwyg.editor.getHTML().includes('<em>')) throw Error('unexpected emphasis');
            return saved;
            """#)
        #expect(literal == "\\*literal\\*\n")

        let deletion = try await run("""
            app.loadMarkdown('', 'g');
            app.wysiwyg.insertVirtualText('abc👩🏽‍💻');
            app.wysiwyg.deleteVirtualBackward();
            const visual = app.getMarkdown();
            app.setSourceMode(true);
            app.loadMarkdown('', 'h');
            app.source.insertText('abc👩🏽‍💻');
            app.source.deleteBackward();
            return visual + app.getMarkdown();
            """)
        #expect(deletion == "abc\nabc")

        let code = try await run(#"""
            const code = '```text\nfirst\n\n\nlast\n\n```\n';
            app.loadMarkdown(code, 'code');
            app.setSourceMode(false);
            const saved = app.getMarkdown();
            app.loadMarkdown(saved, 'roundtrip');
            return app.getMarkdown();
            """#)
        #expect(code == "```text\nfirst\n\n\nlast\n\n```\n")

        let image = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=")!
        try image.write(to: dir.appendingPathComponent("test image.png"))
        let html = try await run("""
            app.setSourceMode(false);
            app.loadMarkdown('![sample](test%20image.png)', 'i');
            return await app.getStandaloneHtmlAsync('Test');
            """)
        #expect(html.contains("data:image/png;base64," + image.base64EncodedString()))
        #expect(!html.contains("typeitdown-file://"))
        let imageMarkdown = try await run("return app.getMarkdown();")
        #expect(imageMarkdown == "![sample](test%20image.png)\n")
        #expect(!app.isDirty)

        // Reconnect the original native document and exercise a real WebKit save.
        bridge.loadMarkdown("Here")
        _ = try await run("app.wysiwyg.editor.commands.insertContent('New '); return app.getMarkdown();")
        #expect(app.isDirty)
        #expect(await app.saveDocument())
        #expect(try FileService.readText(at: dir.appendingPathComponent("sample.md")) == "New Here\n")
        #expect(!app.isDirty)
    }
}
