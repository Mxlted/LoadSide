import Foundation

/// Bounded HTTP parsing and presentation for the local, capability-scoped app catalog.
enum LocalHTTP {
    static let maximumHeaderBytes = 16 * 1_024
    struct Request {
        let method: String
        let target: String
        let headers: [String: String]
    }
    enum Route: Equatable {
        case catalog
        case manifest(UUID)
        case archive(UUID)
    }

    /// Routes use literal, canonical UUID paths under the current session's capability URL.
    /// Encoded paths, query strings, and traversal are rejected by `parse` before routing.
    static func route(_ target: String, localURL: URL) -> Route? {
        let prefix = localURL.path.hasSuffix("/") ? localURL.path : localURL.path + "/"
        guard target.hasPrefix(prefix) else { return nil }
        let relative = String(target.dropFirst(prefix.count))
        guard !relative.isEmpty else { return .catalog }

        let parts = relative.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 2, parts[0] == "apps" else { return nil }
        let name = String(parts[1])
        let isManifest = name.hasSuffix(".plist")
        let suffix = isManifest ? ".plist" : ".ipa"
        guard name.hasSuffix(suffix),
            let id = UUID(uuidString: String(name.dropLast(suffix.count))),
            name == id.uuidString + suffix
        else { return nil }
        return isManifest ? .manifest(id) : .archive(id)
    }

    static func validateHTTPSBase(_ url: URL?) throws -> URL? {
        guard let url else { return nil }
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false), parts.scheme == "https",
            let host = parts.host, !host.isEmpty, parts.user == nil, parts.password == nil,
            parts.query == nil, parts.fragment == nil, parts.path == "" || parts.path == "/",
            parts.port == nil || (1...65_535).contains(parts.port!)
        else {
            throw LoadSideError(
                "server.https", "Use an HTTPS origin such as https://apps.example.com, without a path, credentials, query, or fragment.")
        }
        return url
    }
    static func parse(_ data: Data) throws -> Request {
        let terminator = Data("\r\n\r\n".utf8)
        guard data.count <= maximumHeaderBytes, data.suffix(terminator.count) == terminator,
            let string = String(data: data.dropLast(terminator.count), encoding: .ascii)
        else { throw invalid() }
        // HTTP framing counts bytes. Swift treats each CRLF pair as one Character, so
        // trimming four Characters would also remove two bytes from the final header.
        let lines = string.components(separatedBy: "\r\n")
        guard lines.count <= 100, let first = lines.first else { throw invalid() }
        let request = first.components(separatedBy: " ")
        guard request.count == 3, ["HTTP/1.0", "HTTP/1.1"].contains(request[2]),
            request[0].allSatisfy({ $0.isASCII && $0.isUppercase }), !request[0].isEmpty,
            request[1].hasPrefix("/"), request[1].utf8.count <= 2_048,
            !request[1].contains("%"), !request[1].contains("?"), !request[1].contains("#"),
            !request[1].contains("\\"), !request[1].contains(".."),
            request[1].utf8.allSatisfy({ $0 > 32 && $0 < 127 })
        else { throw invalid() }
        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":"), colon != line.startIndex,
                line.utf8.allSatisfy({ $0 == 9 || ($0 >= 32 && $0 < 127) })
            else { throw invalid() }
            let key = String(line[..<colon]).lowercased()
            let value = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
            guard key.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }), headers[key] == nil else { throw invalid() }
            headers[key] = value
        }
        guard headers["transfer-encoding"] == nil, headers["content-length"] == nil || headers["content-length"] == "0" else {
            throw invalid()
        }
        return Request(method: request[0], target: request[1], headers: headers)
    }
    static func byteRange(_ header: String?, size: Int64) throws -> ClosedRange<Int64> {
        guard size > 0 else { throw invalid() }
        guard let header else { return 0...(size - 1) }
        guard header.hasPrefix("bytes=") else { throw invalid() }
        let pieces = header.dropFirst(6).split(separator: "-", omittingEmptySubsequences: false)
        guard pieces.count == 2, pieces.allSatisfy({ $0.allSatisfy({ $0.isASCII && $0.isNumber }) }) else { throw invalid() }
        if pieces[0].isEmpty {
            guard let count = Int64(pieces[1]), count > 0 else { throw invalid() }
            return max(0, size - count)...(size - 1)
        }
        guard let start = Int64(pieces[0]), start >= 0, start < size else { throw invalid() }
        let end: Int64
        if pieces[1].isEmpty {
            end = size - 1
        } else {
            guard let number = Int64(pieces[1]), number >= start else { throw invalid() }
            end = min(size - 1, number)
        }
        return start...end
    }
    static func headers(status: Int, length: Int64, type: String, extra: String = "") -> Data {
        let reason =
            [
                200: "OK", 206: "Partial Content", 404: "Not Found", 405: "Method Not Allowed", 416: "Range Not Satisfiable",
                431: "Request Header Fields Too Large"
            ][status] ?? "Bad Request"
        return Data(
            "HTTP/1.1 \(status) \(reason)\r\nContent-Length: \(length)\r\nContent-Type: \(type)\r\nConnection: close\r\nCache-Control: no-store\r\nReferrer-Policy: no-referrer\r\nX-Content-Type-Options: nosniff\r\nContent-Security-Policy: default-src 'none'; style-src 'unsafe-inline'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'\r\n\(extra)\r\n"
                .utf8)
    }
    static func manifest(_ app: LocalAppRecord, baseURL: URL) throws -> Data {
        guard let version = app.bundleVersion, try validateHTTPSBase(baseURL.deletingLastPathComponent()) != nil else { throw invalid() }
        let dictionary: [String: Any] = [
            "items": [
                [
                    "assets": [
                        ["kind": "software-package", "url": baseURL.appendingPathComponent("apps/\(app.id.uuidString).ipa").absoluteString]
                    ],
                    "metadata": [
                        "bundle-identifier": app.bundleIdentifier, "bundle-version": version, "kind": "software", "title": app.displayName
                    ]
                ]
            ]
        ]
        return try PropertyListSerialization.data(fromPropertyList: dictionary, format: .xml, options: 0)
    }
    static func page(_ apps: [LocalAppRecord], session: LocalAppServerSession) -> String {
        let rows = apps.map { app in
            let name = escape(app.displayName)
            let version = app.bundleVersion.map { "Build " + escape($0) } ?? "Build unavailable"
            let size = escape(ByteCountFormatter.string(fromByteCount: app.byteCount, countStyle: .file))
            let download = escape(session.downloadURL(for: app).absoluteString)
            let install: String
            if let link = session.installURL(for: app) {
                install = """
                    <a class="install" href="\(escape(link.absoluteString))" aria-label="Install on device, \(name)">Install on device</a>
                    """
            } else {
                install = app.supportsInstallation ? "" : "<span>Download only</span>"
            }
            return """
                <article>
                    <div class="app">
                        <h2 dir="auto">\(name)</h2>
                        <p class="identifier">\(escape(app.bundleIdentifier))</p>
                        <p>\(version) · \(size)</p>
                    </div>
                    <div class="actions">
                        \(install)
                        <a href="\(download)" download aria-label="Download IPA, \(name)">Download IPA</a>
                    </div>
                </article>
                """
        }.joined(separator: "\n")
        let instructions =
            session.installEnabled
            ? "Open in Safari on your iPhone or iPad. Installation requires a trusted signature and a device covered by the provisioning profile."
            : "Download apps over your local network. Direct installation requires HTTPS. Local HTTP links are unencrypted."
        return """
            <!doctype html>
            <html lang="en">
            <head>
            <meta charset="utf-8">
            <meta name="viewport" content="width=device-width, initial-scale=1">
            <title>LoadSide App Library</title>
            <style>
                :root {
                    color-scheme: light dark;
                    --paper: #fcfbf8; --ink: #252520; --sub: #686760; --rule: #dfdcd3;
                    --accent: #b8350b; --on-accent: white; --surface: #f3f1eb;
                    font: 16px/1.45 -apple-system, BlinkMacSystemFont, sans-serif;
                }
                @media (prefers-color-scheme: dark) {
                    :root {
                        --paper: #1d1d1b; --ink: #f6f4ec; --sub: #b9b7ae; --rule: #41413a;
                        --accent: #ff875c; --on-accent: #271b15; --surface: #262623;
                    }
                }
                * { box-sizing: border-box }
                body, p, h1, h2 { margin: 0 }
                body { background: var(--paper); color: var(--ink); overflow-wrap: anywhere }
                main { margin: auto; max-width: 880px; padding: 32px 24px }
                header { display: flex; gap: 14px; align-items: center; font-size: 1.25rem; letter-spacing: -.04em; font-weight: 750 }
                header::before {
                    content: ""; width: 18px; height: 18px; margin: 0 2px 7px 6px;
                    background: #f75321; transform: scaleY(.52) rotate(45deg);
                    box-shadow: 5px 5px var(--paper), 9px 9px var(--ink), 13px 13px var(--paper), 17px 17px var(--ink);
                }
                h1 { margin: 32px 0 10px; font-size: 2rem; line-height: 1.15; letter-spacing: -.04em }
                h2 { font-size: 1.1rem; letter-spacing: -.02em }
                p, footer, .actions span { font-size: .93rem; color: var(--sub) }
                section { margin: 24px 0; border-top: 1px solid var(--rule) }
                article { display: flex; gap: 16px; align-items: center; padding: 22px 0; border-bottom: 1px solid var(--rule) }
                .app { min-width: 0; flex: 1 }
                .identifier { font: .85rem/1.45 ui-monospace, monospace; margin: 3px 0 6px }
                .actions { display: flex; flex-wrap: wrap; align-items: center; gap: 10px }
                a {
                    display: flex; align-items: center; justify-content: center; min-height: 46px; padding: 10px 15px;
                    font-size: .94rem; text-decoration: none; font-weight: 600; border-radius: 8px;
                    color: var(--ink); border: 1px solid var(--rule); background: var(--surface);
                }
                a:focus-visible { outline: 3px solid var(--accent); outline-offset: 3px }
                a:active { opacity: .75 }
                .install { background: var(--accent); color: var(--on-accent); border-color: transparent }
                .empty { padding: 22px 0 }
                footer { max-width: 42em }
                @media (max-width: 44em) {
                    main { padding: 24px 20px }
                    article { flex-direction: column; align-items: stretch }
                    .actions a { flex: 1 1 auto }
                }
            </style>
            </head>
            <body><main>
                <header>LoadSide</header>
                <h1>App library</h1>
                <p>\(instructions)</p>
                <section aria-label="Signed apps">
                    \(rows.isEmpty ? "<p class=\"empty\">No signed apps in this library.</p>" : rows)
                </section>
                <footer>Anyone with this link can download these apps. Keep it private. Leave LoadSide open on the Mac until the transfer finishes, then stop sharing.</footer>
            </main></body>
            </html>
            """
    }

    static func escape(_ value: String) -> String {
        value.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&#39;")
    }
    private static func invalid() -> LoadSideError { LoadSideError("server.request", "Unsupported local server request.") }
}
