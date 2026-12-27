import AppKit
import SwiftUI
import WebKit

/// Custom WKWebView supporting drag-and-drop for `.md` files (open) and images (insert).
@MainActor
final class DropTargetWKWebView: WKWebView {
    var onDropMarkdownFile: ((URL) -> Void)?
    var onDropImageFile: ((URL) -> Void)?

    override init(frame: CGRect, configuration: WKWebViewConfiguration) {
        super.init(frame: frame, configuration: configuration)
        registerForDraggedTypes([.fileURL])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        if let url = extractFileURL(from: sender),
           FileService.isMarkdownFile(url) || FileService.isImageFile(url) {
            return .copy
        }
        return super.draggingEntered(sender)
    }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        if let url = extractFileURL(from: sender) {
            if FileService.isMarkdownFile(url) {
                onDropMarkdownFile?(url)
                return true
            } else if FileService.isImageFile(url) {
                onDropImageFile?(url)
                return true
            }
        }
        return super.performDragOperation(sender)
    }

    private func extractFileURL(from info: any NSDraggingInfo) -> URL? {
        guard let urls = info.draggingPasteboard.readObjects(forClasses: [NSURL.self]) as? [URL] else {
            return nil
        }
        return urls.first
    }
}

/// Bridges Swift `AppState` and the WKWebView JavaScript editor (`window.typeitdown`).
@MainActor
final class EditorBridgeController: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
    weak var appState: AppState?
    let webView: DropTargetWKWebView
    private let localFileHandler: LocalFileSchemeHandler
    private var pdfExportWindow: NSWindow?
    private var pdfExportWebView: WKWebView?
    private var pdfExportContinuation: CheckedContinuation<Void, Error>?
    private var pdfExportTargetURL: URL?
    private var pdfExportRawURL: URL?
    private var pdfExportTypewriterModel: TypewriterModel?

    init(appState: AppState) {
        self.appState = appState
        let config = WKWebViewConfiguration()
        let appHandler = AppResourceSchemeHandler()
        let fileHandler = LocalFileSchemeHandler()
        self.localFileHandler = fileHandler

        config.setURLSchemeHandler(appHandler, forURLScheme: "typeitdown-app")
        config.setURLSchemeHandler(fileHandler, forURLScheme: "typeitdown-file")

        let contentController = WKUserContentController()
        config.userContentController = contentController

        let wv = DropTargetWKWebView(frame: .zero, configuration: config)
        #if DEBUG
        wv.isInspectable = true
        #endif
        self.webView = wv

        super.init()

        fileHandler.baseDirectoryProvider = { [weak appState] in
            appState?.currentDirectoryURL
        }

        contentController.add(self, name: "typeitdown")
        wv.navigationDelegate = self
        wv.onDropMarkdownFile = { [weak appState] url in
            appState?.openFile(url: url)
        }
        wv.onDropImageFile = { [weak appState] url in
            appState?.insertImage(url: url)
        }

        if let startURL = URL(string: "typeitdown-app://app/index.html") {
            wv.load(URLRequest(url: startURL))
        }
    }

    deinit {
        // Handler cleanup happens automatically on tear down
    }

    // MARK: - JS -> Swift messages

    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        guard let body = message.body as? [String: Any],
              let type = body["type"] as? String else { return }

        switch type {
        case "ready":
            appState?.onEditorReady()

        case "dirtyChanged":
            guard let appState, body["documentID"] as? String == appState.documentID.uuidString else { return }
            appState.editorDidChange()

        case "contentChanged":
            guard let appState, body["documentID"] as? String == appState.documentID.uuidString,
                  let text = body["markdown"] as? String else { return }
            appState.markdownContent = text

        case "outlineChanged":
            let rawItems = body["items"] as? [[String: Any]] ?? []
            let activeIdx = body["activeIndex"] as? Int ?? -1
            let headings: [OutlineHeading] = rawItems.compactMap { dict in
                guard let idx = dict["index"] as? Int,
                      let level = dict["level"] as? Int,
                      let text = dict["text"] as? String else { return nil }
                return OutlineHeading(index: idx, level: level, text: text)
            }
            appState?.outline = headings
            appState?.activeHeadingIndex = activeIdx

        case "statsChanged":
            if let st = body["stats"] as? [String: Any] {
                appState?.stats = DocumentStats(
                    words: st["words"] as? Int ?? 0,
                    characters: st["characters"] as? Int ?? 0,
                    charactersNoSpaces: st["charactersNoSpaces"] as? Int ?? 0,
                    lines: st["lines"] as? Int ?? 0,
                    readingTimeMinutes: st["readingTimeMinutes"] as? Int ?? 1
                )
            }

        case "openExternalUrl":
            if let urlString = body["url"] as? String, let url = URL(string: urlString) {
                NSWorkspace.shared.open(url)
            }

        case "toggleSourceMode":
            appState?.isSourceMode.toggle()

        case "openFind":
            let showReplace = body["showReplace"] as? Bool ?? false
            appState?.openFind(showReplace: showReplace)

        case "escapePressed":
            if appState?.isFindBarVisible == true {
                appState?.closeFind()
            }

        case "searchResult":
            appState?.findMatchCurrent = body["current"] as? Int ?? 0
            appState?.findMatchTotal = body["total"] as? Int ?? 0

        case "zoomIn":
            appState?.zoomIn()

        case "zoomOut":
            appState?.zoomOut()

        case "resetZoom":
            appState?.resetZoom()

        case "typewriterModelChanged":
            if let raw = body["model"] as? String,
               let parsed = TypewriterModel(rawValue: raw),
               appState?.typewriterModel != parsed {
                appState?.typewriterModel = parsed
            }

        default:
            break
        }
    }

    // Intercept external link navigation
    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void
    ) {
        if webView === pdfExportWebView {
            decisionHandler(.allow)
            return
        }
        guard let url = navigationAction.request.url else {
            decisionHandler(.allow)
            return
        }
        if url.scheme == "typeitdown-app" || url.scheme == "typeitdown-file" || url.scheme == "about" {
            decisionHandler(.allow)
        } else {
            NSWorkspace.shared.open(url)
            decisionHandler(.cancel)
        }
    }

    // Handle completion of offscreen PDF export WebView load
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard webView === pdfExportWebView,
              let targetURL = pdfExportTargetURL,
              let hostWindow = pdfExportWindow else { return }

        // Give fonts/SVGs a moment to finish layout before generating paginated PDF
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(250))
            guard self.pdfExportWebView === webView else { return }
            self.startPaginatedPrintToPDF(webView: webView, hostWindow: hostWindow, targetURL: targetURL)
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
        if webView === pdfExportWebView {
            finishPDFExport(error: error)
        }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
        if webView === pdfExportWebView {
            finishPDFExport(error: error)
        }
    }

    private func finishPDFExport(error: Error? = nil) {
        let continuation = pdfExportContinuation
        let rawURL = pdfExportRawURL
        pdfExportContinuation = nil
        pdfExportTargetURL = nil
        pdfExportRawURL = nil
        pdfExportTypewriterModel = nil
        pdfExportWebView?.navigationDelegate = nil
        pdfExportWebView = nil
        pdfExportWindow?.close()
        pdfExportWindow = nil

        if let rawURL {
            try? FileManager.default.removeItem(at: rawURL)
        }

        if let error {
            continuation?.resume(throwing: error)
        } else {
            continuation?.resume()
        }
    }

    private func startPaginatedPrintToPDF(webView: WKWebView, hostWindow: NSWindow, targetURL: URL) {
        let printInfo = NSPrintInfo.shared.copy() as! NSPrintInfo
        printInfo.paperSize = NSSize(width: 612, height: 792) // US Letter
        if pdfExportTypewriterModel != nil {
            printInfo.topMargin = 54
            printInfo.bottomMargin = 54
            printInfo.leftMargin = 66
            printInfo.rightMargin = 52
            printInfo.isHorizontallyCentered = false
        } else {
            printInfo.topMargin = 54
            printInfo.bottomMargin = 54
            printInfo.leftMargin = 54
            printInfo.rightMargin = 54
            printInfo.isHorizontallyCentered = true
        }
        printInfo.isVerticallyCentered = false
        printInfo.horizontalPagination = .fit
        printInfo.verticalPagination = .automatic
        printInfo.jobDisposition = .save
        let printDest = pdfExportRawURL ?? targetURL
        printInfo.dictionary()[NSPrintInfo.AttributeKey.jobSavingURL] = printDest

        let op = webView.printOperation(with: printInfo)
        op.showsPrintPanel = false
        op.showsProgressPanel = false
        op.view?.frame = NSRect(x: 0, y: 0, width: 612, height: 792)
        op.runModal(
            for: hostWindow,
            delegate: self,
            didRun: #selector(pdfPrintOperationDidRun(_:success:contextInfo:)),
            contextInfo: nil
        )
    }

    @objc nonisolated private func pdfPrintOperationDidRun(
        _ printOperation: NSPrintOperation,
        success: Bool,
        contextInfo: UnsafeMutableRawPointer?
    ) {
        Task { @MainActor in
            self.handlePDFPrintCompleted(success: success)
        }
    }

    private func handlePDFPrintCompleted(success: Bool) {
        guard success, let targetURL = pdfExportTargetURL else {
            finishPDFExport(error: NSError(domain: "TypeitdownPDF", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "macOS print-to-PDF failed to produce output."
            ]))
            return
        }

        if let twModel = pdfExportTypewriterModel, let rawURL = pdfExportRawURL,
           FileManager.default.fileExists(atPath: rawURL.path) {
            do {
                try Self.compositeTypewriterPaperPDF(from: rawURL, to: targetURL, model: twModel)
                finishPDFExport(error: nil)
            } catch {
                finishPDFExport(error: error)
            }
            return
        }

        if FileManager.default.fileExists(atPath: targetURL.path) {
            finishPDFExport(error: nil)
        } else {
            finishPDFExport(error: NSError(domain: "TypeitdownPDF", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "macOS print-to-PDF failed to produce output."
            ]))
        }
    }

    /// Composites every printed PDF page onto full-bleed archival typewriter bond paper
    /// with subtle paper grain and the model's signature vertical margin rule.
    private static func compositeTypewriterPaperPDF(
        from rawURL: URL,
        to destURL: URL,
        model: TypewriterModel
    ) throws {
        guard let sourceDoc = CGPDFDocument(rawURL as CFURL), sourceDoc.numberOfPages > 0 else {
            throw NSError(domain: "TypeitdownPDF", code: 4, userInfo: [
                NSLocalizedDescriptionKey: "Could not open intermediate PDF for typewriter paper compositing."
            ])
        }

        let paperRGB: (CGFloat, CGFloat, CGFloat)
        let marginRGBA: (CGFloat, CGFloat, CGFloat, CGFloat)
        switch model {
        case .classic:
            paperRGB = (0.9725, 0.9529, 0.9020)       // #f8f3e6 warm cream cotton bond
            marginRGBA = (0.7294, 0.2667, 0.2431, 0.26) // vintage red margin rule
        case .valentine:
            paperRGB = (0.9882, 0.9843, 0.9686)       // #fcfbf7 crisp studio white bond
            marginRGBA = (0.1804, 0.4235, 0.8078, 0.24) // modernist cobalt-blue margin rule
        case .brass:
            paperRGB = (0.9569, 0.9098, 0.8039)       // #f4e8cd warm aged parchment
            marginRGBA = (0.5804, 0.1412, 0.1255, 0.28) // antique burgundy margin rule
        }

        var defaultBox = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let ctx = CGContext(destURL as CFURL, mediaBox: &defaultBox, nil) else {
            throw NSError(domain: "TypeitdownPDF", code: 5, userInfo: [
                NSLocalizedDescriptionKey: "Could not create destination PDF context."
            ])
        }

        for pageIndex in 1...sourceDoc.numberOfPages {
            guard let page = sourceDoc.page(at: pageIndex) else { continue }
            var box = page.getBoxRect(.mediaBox)
            if box.isEmpty { box = defaultBox }

            ctx.beginPDFPage([kCGPDFContextMediaBox as String: box] as CFDictionary)

            // 1. Full-bleed archival paper stock fill
            ctx.saveGState()
            ctx.setFillColor(red: paperRGB.0, green: paperRGB.1, blue: paperRGB.2, alpha: 1.0)
            ctx.fill(box)

            // 2. Subtle horizontal archival cotton-paper fiber texture
            ctx.setFillColor(red: 0.47, green: 0.40, blue: 0.29, alpha: 0.018)
            var grainY = box.minY
            while grainY < box.maxY {
                ctx.fill(CGRect(x: box.minX, y: grainY, width: box.width, height: 0.75))
                grainY += 4.0
            }

            // 3. Full-height vertical typewriter margin rule
            ctx.setFillColor(red: marginRGBA.0, green: marginRGBA.1, blue: marginRGBA.2, alpha: marginRGBA.3)
            ctx.fill(CGRect(x: box.minX + 50.0, y: box.minY, width: 1.0, height: box.height))
            ctx.restoreGState()

            // 4. Composite printed vector page on top (multiply knocks out any default white page fill)
            ctx.saveGState()
            ctx.setBlendMode(.multiply)
            ctx.drawPDFPage(page)
            ctx.restoreGState()

            ctx.endPDFPage()
        }

        ctx.closePDF()
    }

    // MARK: - Swift -> JS commands

    private func jsStringLiteral(_ value: String) -> String {
        guard let data = try? JSONEncoder().encode(value),
              let encoded = String(data: data, encoding: .utf8) else {
            return "\"\""
        }
        return encoded
    }

    private func eval(_ script: String) {
        webView.evaluateJavaScript(script, completionHandler: nil)
    }

    func loadMarkdown(_ markdown: String) {
        guard let id = appState?.documentID.uuidString else { return }
        eval("window.typeitdown?.loadMarkdown(\(jsStringLiteral(markdown)), \(jsStringLiteral(id)))")
    }

    func fetchMarkdown(documentID: UUID) async -> String? {
        let id = jsStringLiteral(documentID.uuidString)
        return try? await webView.evaluateJavaScript("window.typeitdown?.getDocumentMarkdown(\(id))") as? String
    }

    func setSourceMode(_ enabled: Bool) {
        eval("window.typeitdown?.setSourceMode(\(enabled ? "true" : "false"))")
    }

    func setTheme(_ theme: EditorTheme) {
        eval("window.typeitdown?.setTheme(\(jsStringLiteral(theme.rawValue)))")
    }

    func setFocusMode(_ enabled: Bool) {
        eval("window.typeitdown?.setFocusMode(\(enabled ? "true" : "false"))")
    }

    func setTypewriterMode(_ enabled: Bool) {
        eval("window.typeitdown?.setTypewriterMode(\(enabled ? "true" : "false"))")
    }

    func setTypewriterModel(_ model: TypewriterModel) {
        eval("window.typeitdown?.setTypewriterModel(\(jsStringLiteral(model.rawValue)))")
    }

    func setCheatsheetLayout(visible: Bool, side: CheatsheetSide) {
        eval("window.typeitdown?.setCheatsheetLayout(\(visible ? "true" : "false"), \(jsStringLiteral(side.rawValue)))")
    }

    func setFontScale(_ scale: Double) {
        eval("window.typeitdown?.setFontScale(\(scale))")
    }

    func handleDisplayScaleChange() {
        webView.needsDisplay = true
        eval("window.typeitdown?.handleDisplayScaleChange()")
    }

    func scrollToHeading(_ index: Int) {
        eval("window.typeitdown?.scrollToHeading(\(index))")
    }

    func runFormatCommand(_ cmd: String, payload: Any? = nil) {
        if let payload,
           let data = try? JSONSerialization.data(withJSONObject: [payload]),
           let arrStr = String(data: data, encoding: .utf8) {
            // Unwrap the single-element array to get a valid JSON literal
            let trimmed = String(arrStr.dropFirst().dropLast())
            eval("window.typeitdown?.runFormatCommand(\(jsStringLiteral(cmd)), \(trimmed))")
        } else {
            eval("window.typeitdown?.runFormatCommand(\(jsStringLiteral(cmd)))")
        }
    }

    func find(query: String, caseSensitive: Bool, useRegex: Bool) {
        eval("window.typeitdown?.find(\(jsStringLiteral(query)), \(caseSensitive), \(useRegex))")
    }

    func findNext() {
        eval("window.typeitdown?.findNext()")
    }

    func findPrevious() {
        eval("window.typeitdown?.findPrevious()")
    }

    func replaceCurrent(replacement: String) {
        eval("window.typeitdown?.replaceCurrent(\(jsStringLiteral(replacement)))")
    }

    func replaceAll(replacement: String) {
        eval("window.typeitdown?.replaceAll(\(jsStringLiteral(replacement)))")
    }

    func clearFind() {
        eval("window.typeitdown?.clearFind()")
    }

    func fetchStandaloneHTML(title: String) async -> String? {
        try? await webView.callAsyncJavaScript(
            "return await window.typeitdown?.getStandaloneHtmlAsync(title);",
            arguments: ["title": title],
            in: nil,
            contentWorld: .page
        ) as? String
    }

    func exportPaginatedPDF(to targetURL: URL, title: String) async throws {
        guard pdfExportContinuation == nil else {
            throw NSError(domain: "TypeitdownPDF", code: 3, userInfo: [
                NSLocalizedDescriptionKey: "A PDF export is already in progress."
            ])
        }
        guard let html = await fetchStandaloneHTML(title: title) else {
            throw NSError(domain: "TypeitdownPDF", code: 2, userInfo: [
                NSLocalizedDescriptionKey: "Unable to serialize document HTML for PDF export."
            ])
        }

        let config = WKWebViewConfiguration()
        config.setURLSchemeHandler(AppResourceSchemeHandler(), forURLScheme: "typeitdown-app")
        let exportFileHandler = LocalFileSchemeHandler()
        exportFileHandler.baseDirectoryProvider = { [weak appState] in
            appState?.currentDirectoryURL
        }
        config.setURLSchemeHandler(exportFileHandler, forURLScheme: "typeitdown-file")

        let offscreenWindow = NSWindow(
            contentRect: NSRect(x: -10000, y: -10000, width: 612, height: 792),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        offscreenWindow.isReleasedWhenClosed = false
        let offscreen = WKWebView(frame: NSRect(x: 0, y: 0, width: 612, height: 792), configuration: config)
        offscreen.navigationDelegate = self
        offscreenWindow.contentView?.addSubview(offscreen)

        let activeTwModel: TypewriterModel? = (appState?.isTypewriterMode == true) ? appState?.typewriterModel : nil
        self.pdfExportWindow = offscreenWindow
        self.pdfExportWebView = offscreen
        self.pdfExportTargetURL = targetURL
        self.pdfExportTypewriterModel = activeTwModel
        self.pdfExportRawURL = activeTwModel != nil
            ? FileManager.default.temporaryDirectory.appendingPathComponent("typeitdown-raw-\(UUID().uuidString).pdf")
            : nil

        try await withCheckedThrowingContinuation { continuation in
            self.pdfExportContinuation = continuation
            offscreen.loadHTMLString(html, baseURL: URL(string: "typeitdown-app://app/"))
        }
    }
}

struct EditorWebView: NSViewRepresentable {
    let controller: EditorBridgeController

    func makeNSView(context: Context) -> WKWebView {
        controller.webView
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {}
}
