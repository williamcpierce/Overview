/*
 Logging/LogHistory.swift
 Overview

 Keeps recent log lines in memory for the diagnostic report. The system log
 redacts message contents, and these stay readable without making it public.
 Nothing is written to disk unless the user generates a report.
*/

import Foundation

final class LogHistory: @unchecked Sendable {
    static let shared = LogHistory(capacity: 1000)

    private let capacity: Int
    private let lock = NSLock()
    private var lines: [String] = []

    init(capacity: Int) {
        self.capacity = capacity
    }

    func append(_ line: String) {
        lock.lock()
        defer { lock.unlock() }
        lines.append(line)
        if lines.count > capacity {
            lines.removeFirst(lines.count - capacity)
        }
    }

    var recent: [String] {
        lock.lock()
        defer { lock.unlock() }
        return lines
    }
}
