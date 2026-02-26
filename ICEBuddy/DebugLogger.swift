import Foundation

/// Simple in-memory debug logger that mirrors what's shown in the bug report logs.
/// Log entries are stored in memory and can be exported as text.
final class DebugLogger: ObservableObject {
    static let shared = DebugLogger()

    enum Category: String {
        case debug   = "ℹ️ Debug"
        case viewModel = "ℹ️ ViewModel"
        case network = "🌐 Network"
        case networkOK = "✅ Network"
        case networkError = "❌ Network"
        case networkWarning = "⚠️ ViewModel"
    }

    struct Entry: Identifiable {
        let id = UUID()
        let date: Date
        let category: Category
        let message: String
        let detail: String?
    }

    @Published private(set) var entries: [Entry] = []

    private let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss.SSS"
        return f
    }()

    private let exportDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "dd.MM.yy, HH:mm:ss"
        return f
    }()

    private init() {
        log(.debug, "Debug-Logger gestartet")
    }

    func log(_ category: Category, _ message: String, detail: String? = nil) {
        let entry = Entry(date: Date(), category: category, message: message, detail: detail)
        DispatchQueue.main.async {
            self.entries.append(entry)
        }
    }

    func export() -> String {
        let header = """
        ICEBuddy Debug-Log
        Exportiert: \(exportDateFormatter.string(from: Date()))
        Einträge: \(entries.count)
        ────────────────────────────────
        """
        let lines = entries.map { entry -> String in
            let time = dateFormatter.string(from: entry.date)
            var line = "[\(time)] [\(entry.category.rawValue)] \(entry.message)"
            if let detail = entry.detail, !detail.isEmpty {
                line += "\n↳ \(detail)"
            }
            return line
        }
        return ([header] + lines).joined(separator: "\n")
    }

    func clear() {
        entries.removeAll()
    }
}
