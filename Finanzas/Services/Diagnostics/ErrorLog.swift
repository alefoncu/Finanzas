import Foundation

/// Local diagnostics log. It never leaves the Mac and never contains financial data: messages are
/// redacted (long digit runs such as IBANs / card numbers, e-mail addresses and amounts) before they are written.
final class ErrorLog: @unchecked Sendable {
    enum Level: String { case info = "INFO", warning = "WARN", error = "ERROR" }

    static let shared = ErrorLog(directory: ErrorLog.defaultDirectory)

    static var defaultDirectory: URL {
        URL.applicationSupportDirectory.appending(path: "Finanzas", directoryHint: .isDirectory).appending(path: "Logs", directoryHint: .isDirectory)
    }

    let directory: URL
    private let maxBytes: Int
    private let keepFiles: Int
    private let queue = DispatchQueue(label: "finanzas.errorlog")

    init(directory: URL, maxBytes: Int = 256 * 1024, keepFiles: Int = 3) {
        self.directory = directory
        self.maxBytes = maxBytes
        self.keepFiles = max(1, keepFiles)
    }

    var fileURL: URL { directory.appending(path: "finanzas.log") }

    // MARK: Writing

    func record(_ level: Level = .error, _ category: String, _ message: String, error: Error? = nil, date: Date = Date()) {
        var line = "\(Self.timestamp(date)) [\(level.rawValue)] [\(category)] \(Self.redact(message))"
        if let error { line += " — \(Self.describe(error))" }
        append(line + "\n")
    }

    private func append(_ line: String) {
        queue.sync {
            let manager = FileManager.default
            try? manager.createDirectory(at: directory, withIntermediateDirectories: true)
            rotateIfNeeded(manager)
            if let handle = try? FileHandle(forWritingTo: fileURL) {
                defer { try? handle.close() }
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: Data(line.utf8))
            } else {
                try? Data(line.utf8).write(to: fileURL, options: .atomic)
            }
        }
    }

    private func rotateIfNeeded(_ manager: FileManager) {
        guard let size = (try? manager.attributesOfItem(atPath: fileURL.path))?[.size] as? Int, size >= maxBytes else { return }
        // finanzas.2.log is dropped, .1 becomes .2, the current one becomes .1.
        for index in stride(from: keepFiles - 1, through: 1, by: -1) {
            let from = archive(index), to = archive(index + 1)
            try? manager.removeItem(at: to)
            if index + 1 <= keepFiles { try? manager.moveItem(at: from, to: to) }
        }
        try? manager.removeItem(at: archive(1))
        try? manager.moveItem(at: fileURL, to: archive(1))
        try? manager.removeItem(at: archive(keepFiles))
    }

    private func archive(_ index: Int) -> URL { directory.appending(path: "finanzas.\(index).log") }

    // MARK: Reading

    func readAll() -> String {
        queue.sync {
            let manager = FileManager.default
            let files = (stride(from: keepFiles, through: 1, by: -1).map(archive) + [fileURL]).filter { manager.fileExists(atPath: $0.path) }
            return files.compactMap { try? String(contentsOf: $0, encoding: .utf8) }.joined()
        }
    }

    func clear() {
        queue.sync {
            let manager = FileManager.default
            try? manager.removeItem(at: fileURL)
            for index in 1...keepFiles { try? manager.removeItem(at: archive(index)) }
        }
    }

    var isEmpty: Bool { readAll().isEmpty }

    // MARK: Redaction

    static func redact(_ text: String) -> String {
        var result = text
        let rules: [(String, String)] = [
            ("[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}", "<email>"),
            ("\\b[A-Z]{2}\\d{2}[A-Z0-9 ]{10,30}\\b", "<iban>"),
            ("\\d(?:[ -]?\\d){5,}", "<number>"),                     // card / account numbers, references
            ("[-+]?\\d{1,3}(?:[.,]\\d{3})*[.,]\\d{2}\\s?(?:€|EUR|USD|GBP|\\$|£)?", "<amount>")
        ]
        for (pattern, replacement) in rules {
            result = result.replacingOccurrences(of: pattern, with: replacement, options: .regularExpression)
        }
        return result.replacingOccurrences(of: "\n", with: " ")
    }

    /// Error type, domain and code only: `localizedDescription` can quote file contents.
    static func describe(_ error: Error) -> String {
        let ns = error as NSError
        return "\(type(of: error)) (\(ns.domain) \(ns.code))"
    }

    private static func timestamp(_ date: Date) -> String {
        date.formatted(.iso8601.year().month().day().time(includingFractionalSeconds: false).timeZone(separator: .omitted))
    }
}
