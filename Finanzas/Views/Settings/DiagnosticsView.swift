import SwiftUI
import UniformTypeIdentifiers

struct TextFileDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.plainText] }
    var text: String
    init(text: String) { self.text = text }
    init(configuration: ReadConfiguration) throws { text = String(decoding: configuration.file.regularFileContents ?? Data(), as: UTF8.self) }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: Data(text.utf8)) }
}

/// The local error log. Messages are redacted on write: no amounts, account numbers or descriptions.
struct DiagnosticsView: View {
    @State private var text = ""
    @State private var showExporter = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(loc("This log stays on your Mac. It records what went wrong (for example an import that failed) without amounts, account numbers or bank descriptions."))
                .font(.caption).foregroundStyle(AppTheme.textSecondary)
            ScrollView {
                Text(text.isEmpty ? loc("Nothing has gone wrong so far.") : text)
                    .font(.caption.monospaced()).foregroundStyle(text.isEmpty ? AppTheme.textSecondary : AppTheme.textPrimary)
                    .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(10)
            }
            .background(AppTheme.cardSecondary, in: .rect(cornerRadius: AppTheme.Radius.small))
            HStack {
                Button(loc("Copy")) { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text, forType: .string) }.disabled(text.isEmpty)
                Button(loc("Export…")) { showExporter = true }.disabled(text.isEmpty)
                Button(loc("Clear"), role: .destructive) { ErrorLog.shared.clear(); text = "" }.disabled(text.isEmpty)
                Spacer()
                Button(loc("Refresh")) { text = ErrorLog.shared.readAll() }
            }
        }
        .padding(20)
        .navigationTitle(loc("Diagnostic log"))
        .onAppear { text = ErrorLog.shared.readAll() }
        .fileExporter(isPresented: $showExporter, document: TextFileDocument(text: text), contentType: .plainText, defaultFilename: "finanzas-log") { _ in }
    }
}
