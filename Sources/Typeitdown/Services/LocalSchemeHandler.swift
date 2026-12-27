import Foundation
import WebKit
import UniformTypeIdentifiers

enum ResourceLocator {
    static func webEditorDirectory() -> URL? {
        // 1. Packaged .app Resources/WebEditor
        if let appRes = Bundle.main.resourceURL?.appendingPathComponent("WebEditor"),
           FileManager.default.fileExists(atPath: appRes.appendingPathComponent("index.html").path) {
            return appRes
        }
        // 2. SwiftPM Bundle.module
        if let modRes = Bundle.module.resourceURL?.appendingPathComponent("WebEditor"),
           FileManager.default.fileExists(atPath: modRes.appendingPathComponent("index.html").path) {
            return modRes
        }
        return nil
    }

    static func sampleWelcomeURL() -> URL? {
        if let appRes = Bundle.main.resourceURL?.appendingPathComponent("SampleWelcome.md"),
           FileManager.default.fileExists(atPath: appRes.path) {
            return appRes
        }
        if let modRes = Bundle.module.resourceURL?.appendingPathComponent("SampleWelcome.md"),
           FileManager.default.fileExists(atPath: modRes.path) {
            return modRes
        }
        return nil
    }

    static func mimeType(for url: URL) -> String {
        let ext = url.pathExtension.lowercased()
        switch ext {
        case "html", "htm": return "text/html; charset=utf-8"
        case "js", "mjs": return "application/javascript; charset=utf-8"
        case "css": return "text/css; charset=utf-8"
        case "svg": return "image/svg+xml"
        case "png": return "image/png"
        case "jpg", "jpeg": return "image/jpeg"
        case "gif": return "image/gif"
        case "webp": return "image/webp"
        case "woff2": return "font/woff2"
        case "woff": return "font/woff"
        case "ttf": return "font/ttf"
        case "json": return "application/json"
        default:
            if let utType = UTType(filenameExtension: ext), let mime = utType.preferredMIMEType {
                return mime
            }
            return "application/octet-stream"
        }
    }
}

/// Serves bundled WebEditor assets over `typeitdown-app://app/...` cleanly without file:// CORS issues.
@MainActor
final class AppResourceSchemeHandler: NSObject, WKURLSchemeHandler {
    private let rootDirectory: URL?

    override init() {
        self.rootDirectory = ResourceLocator.webEditorDirectory()
        super.init()
    }

    func webView(_ webView: WKWebView, start urlSchemeTask: any WKURLSchemeTask) {
        guard let url = urlSchemeTask.request.url, let root = rootDirectory else {
            urlSchemeTask.didFailWithError(NSError(domain: "TypeitdownScheme", code: 404))
            return
        }

        var relativePath = url.path
        if relativePath.hasPrefix("/") {
            relativePath.removeFirst()
        }
        if relativePath.isEmpty {
            relativePath = "index.html"
        }

        let targetURL = root.appendingPathComponent(relativePath).standardizedFileURL
        guard targetURL.path.hasPrefix(root.standardizedFileURL.path),
              let data = try? Data(contentsOf: targetURL) else {
            urlSchemeTask.didFailWithError(NSError(domain: "TypeitdownScheme", code: 404))
            return
        }

        let mime = ResourceLocator.mimeType(for: targetURL)
        let response = HTTPURLResponse(
            url: url,
            statusCode: 200,
            httpVersion: "HTTP/1.1",
            headerFields: [
                "Content-Type": mime,
                "Content-Length": "\(data.count)",
                "Access-Control-Allow-Origin": "*",
            ]
        )!
        urlSchemeTask.didReceive(response)
        urlSchemeTask.didReceive(data)
        urlSchemeTask.didFinish()
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: any WKURLSchemeTask) {}
}

/// Serves local images referenced in Markdown documents over `typeitdown-file://local?path=...`
@MainActor
final class LocalFileSchemeHandler: NSObject, WKURLSchemeHandler {
    var baseDirectoryProvider: () -> URL? = { nil }

    func webView(_ webView: WKWebView, start urlSchemeTask: any WKURLSchemeTask) {
        guard let url = urlSchemeTask.request.url,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let rawPath = components.queryItems?.first(where: { $0.name == "path" })?.value else {
            urlSchemeTask.didFailWithError(NSError(domain: "TypeitdownFileScheme", code: 400))
            return
        }

        let fileURL: URL
        if rawPath.hasPrefix("/") {
            fileURL = URL(fileURLWithPath: rawPath).standardizedFileURL
        } else if let base = baseDirectoryProvider() {
            fileURL = base.appendingPathComponent(rawPath).standardizedFileURL
        } else {
            urlSchemeTask.didFailWithError(NSError(domain: "TypeitdownFileScheme", code: 404))
            return
        }

        let imageURL = fileURL.resolvingSymlinksInPath()
        guard UTType(filenameExtension: imageURL.pathExtension)?.conforms(to: .image) == true,
              let data = try? Data(contentsOf: imageURL) else {
            urlSchemeTask.didFailWithError(NSError(domain: "TypeitdownFileScheme", code: 404))
            return
        }

        let mime = ResourceLocator.mimeType(for: imageURL)
        let response = HTTPURLResponse(
            url: url,
            statusCode: 200,
            httpVersion: "HTTP/1.1",
            headerFields: [
                "Content-Type": mime,
                "Content-Length": "\(data.count)",
                "Access-Control-Allow-Origin": "*",
            ]
        )!
        urlSchemeTask.didReceive(response)
        urlSchemeTask.didReceive(data)
        urlSchemeTask.didFinish()
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: any WKURLSchemeTask) {}
}
