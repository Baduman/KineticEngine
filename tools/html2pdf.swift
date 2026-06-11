import Cocoa
import WebKit

// Tiny utility that loads an HTML file in a headless WKWebView and exports
// the rendered page as a paginated PDF using `createPDF` (macOS 11+).
//
// Usage: swift html2pdf.swift <input.html> <output.pdf>

guard CommandLine.arguments.count == 3 else {
    fputs("Usage: html2pdf <input.html> <output.pdf>\n", stderr)
    exit(2)
}

let inputPath = CommandLine.arguments[1]
let outputPath = CommandLine.arguments[2]

let inputURL = URL(fileURLWithPath: inputPath)
let outputURL = URL(fileURLWithPath: outputPath)

guard FileManager.default.fileExists(atPath: inputURL.path) else {
    fputs("Input not found: \(inputURL.path)\n", stderr)
    exit(1)
}

final class Exporter: NSObject, WKNavigationDelegate {
    let webView: WKWebView
    let outputURL: URL
    var done: Bool = false
    var failed: String?

    init(outputURL: URL) {
        // A4 at 96 dpi: 794 x 1123 px
        self.webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 794, height: 1123))
        self.outputURL = outputURL
        super.init()
        self.webView.navigationDelegate = self
    }

    func load(_ url: URL) {
        let dir = url.deletingLastPathComponent()
        webView.loadFileURL(url, allowingReadAccessTo: dir)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        // Give CSS @page rules and layout a moment to settle.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            let config = WKPDFConfiguration()
            // A4 at 72 dpi: 595 x 842 pt
            config.rect = NSRect(x: 0, y: 0, width: 595, height: 842)

            webView.createPDF(configuration: config) { result in
                switch result {
                case .success(let data):
                    do {
                        try data.write(to: self.outputURL)
                        self.done = true
                    } catch {
                        self.failed = "Write failed: \(error.localizedDescription)"
                    }
                case .failure(let error):
                    self.failed = "PDF render failed: \(error.localizedDescription)"
                }
            }
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        self.failed = "Load failed: \(error.localizedDescription)"
    }
}

let app = NSApplication.shared
let exporter = Exporter(outputURL: outputURL)
exporter.load(inputURL)

let runLoop = RunLoop.current
let deadline = Date().addingTimeInterval(60)
while !exporter.done && exporter.failed == nil && Date() < deadline {
    runLoop.run(mode: .default, before: Date(timeIntervalSinceNow: 0.1))
}

if let err = exporter.failed {
    fputs(err + "\n", stderr)
    exit(1)
}
if !exporter.done {
    fputs("Timeout waiting for PDF generation\n", stderr)
    exit(1)
}
print("Wrote \(outputURL.path)")
exit(0)
