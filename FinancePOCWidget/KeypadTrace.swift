import Foundation
import OSLog

final class KeypadTrace {
    enum Operation: String, CaseIterable {
        case edit, save, provider
    }

    private let operation: Operation
    private let container: URL?
    private let id = String(UUID().uuidString.prefix(8))
    private static let logger = Logger(subsystem: "FinancePOC", category: "Keypad")
    var detail = ""

    init(_ operation: Operation, container: URL? = WidgetSharedStorage.containerURL()) {
        self.operation = operation
        self.container = container
        if operation != .provider { record("start", "вход") }
    }

    func finish(_ result: String) {
        record("result", "\(detail) \(result)")
    }

    func fail(_ error: Error) {
        let value = error as NSError
        let reason = (error as? KeypadError).map { String(describing: $0) } ?? value.domain
        finish("ошибка: \(reason) (\(value.code))")
    }

    private func record(_ stage: String, _ text: String) {
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        let line = "\(Date.now.ISO8601Format()) \(ProcessInfo.processInfo.processName) (\(build)) \(operation.rawValue) \(id) \(text)"
        Self.logger.info("\(line, privacy: .public)")
        guard let container else {
            Self.logger.error("Нет доступа к App Group")
            return
        }
        let file = container.appendingPathComponent("keypad-\(operation.rawValue)-\(stage).txt")
        do {
            try Data(line.utf8).write(to: file, options: .atomic)
        } catch {
            Self.logger.error("Не записана диагностика клавиатуры")
        }
    }

    static func latest(in container: URL?) -> String {
        guard let container else { return "Нет доступа к App Group" }
        var lines: [String] = []
        for operation in Operation.allCases {
            for stage in ["start", "result"] {
                let file = container.appendingPathComponent("keypad-\(operation.rawValue)-\(stage).txt")
                if let line = try? String(contentsOf: file, encoding: .utf8) { lines.append(line) }
            }
        }
        return lines.joined(separator: "\n")
    }
}
