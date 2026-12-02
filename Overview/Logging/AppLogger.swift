/*
 Logging/AppLogger.swift
 Overview
*/

import OSLog

struct AppLogger {
    private static let loggers: [Category: Logger] = Category.allCases.reduce(into: [:]) {
        dict, category in
        dict[category] = Logger(subsystem: subsystem, category: category.rawValue)
    }
    /// Asked whether debug lines are wanted, before one is built.
    private static let debugGates: [Category: OSLog] = Category.allCases.reduce(into: [:]) {
        dict, category in
        dict[category] = OSLog(subsystem: subsystem, category: category.rawValue)
    }
    private static let subsystem: String = Bundle.main.bundleIdentifier ?? "com.Overview"

    static let capture: CategoryLogger = CategoryLogger(category: .capture)
    static let shortcuts: CategoryLogger = CategoryLogger(category: .shortcuts)
    static let interface: CategoryLogger = CategoryLogger(category: .interface)
    static let settings: CategoryLogger = CategoryLogger(category: .settings)
    static let sources: CategoryLogger = CategoryLogger(category: .sources)
}

extension AppLogger {
    enum Category: String, CaseIterable {
        case capture = "Capture"
        case shortcuts = "Shortcuts"
        case interface = "Interface"
        case settings = "Settings"
        case sources = "Sources"
    }

    enum Level {
        case debug
        case error
        case info
        case warning

        var osLogType: OSLogType {
            switch self {
            case .debug: return .debug
            case .info: return .info
            case .warning, .error: return .error
            }
        }
    }
}

extension AppLogger {
    struct SourceLocation {
        let file: String
        let function: String

        var fileName: String {
            file.split(separator: "/").last.map(String.init) ?? file
        }

        var description: String {
            "[\(fileName):\(function)]"
        }
    }

    /// Debug lines are not kept anywhere but the system log, which drops them unless
    /// someone is watching, so they are not even built then: the message is only
    /// evaluated when it will be used.
    static func log(
        _ message: @autoclosure () -> String,
        level: Level,
        category: Category,
        location: SourceLocation
    ) {
        if level == .debug, let gate = debugGates[category], !gate.isEnabled(type: .debug) {
            return
        }

        let formattedMessage: String = "\(location.description) \(message())"
        loggers[category]?.log(level: level.osLogType, "\(formattedMessage)")

        // Debug lines are frequent enough to push everything else out.
        if level != .debug {
            record(formattedMessage, level: level, category: category)
        }
    }

    static func logError(
        _ error: Error,
        context: String? = nil,
        category: Category,
        location: SourceLocation
    ) {
        var message: String = "\(location.description) Error: \(error.localizedDescription)"
        if let context: String = context {
            message += " - Context: \(context)"
        }

        loggers[category]?.error("\(message)")
        record(message, level: .error, category: category)
    }

    private static func record(_ message: String, level: Level, category: Category) {
        let time = Date().ISO8601Format()
        LogHistory.shared.append("\(time) \(level) [\(category.rawValue)] \(message)")
    }
}

struct CategoryLogger {
    private let category: AppLogger.Category

    init(category: AppLogger.Category) {
        self.category = category
    }

    private func log(
        _ message: @autoclosure () -> String,
        level: AppLogger.Level,
        location: AppLogger.SourceLocation = .init(file: #file, function: #function)
    ) {
        AppLogger.log(message(), level: level, category: category, location: location)
    }
}

extension CategoryLogger {
    func debug(
        _ message: @autoclosure () -> String, file: String = #file, function: String = #function
    ) {
        log(message(), level: .debug, location: .init(file: file, function: function))
    }

    func error(
        _ message: @autoclosure () -> String, file: String = #file, function: String = #function
    ) {
        log(message(), level: .error, location: .init(file: file, function: function))
    }

    func info(
        _ message: @autoclosure () -> String, file: String = #file, function: String = #function
    ) {
        log(message(), level: .info, location: .init(file: file, function: function))
    }

    func warning(
        _ message: @autoclosure () -> String, file: String = #file, function: String = #function
    ) {
        log(message(), level: .warning, location: .init(file: file, function: function))
    }
}

extension CategoryLogger {
    func logError(
        _ error: Error,
        context: String? = nil,
        file: String = #file,
        function: String = #function
    ) {
        AppLogger.logError(
            error,
            context: context,
            category: category,
            location: .init(file: file, function: function)
        )
    }
}
