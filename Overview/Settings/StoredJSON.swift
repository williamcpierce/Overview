/*
 Settings/StoredJSON.swift
 Overview

 Reads JSON kept in user defaults. Data that cannot be read is copied aside
 first, because the next save would otherwise destroy the only copy.
*/

import Defaults
import Foundation

enum StoredJSON {
    static func load<Value: Decodable>(_ type: Value.Type, from key: Defaults.Key<Data?>) -> Value?
    {
        guard let data = Defaults[key] else { return nil }

        do {
            return try JSONDecoder().decode(type, from: data)
        } catch {
            let backup = "\(key.name).unreadable"
            UserDefaults.standard.set(data, forKey: backup)
            AppLogger.settings.logError(
                error, context: "Could not read \(key.name); kept as \(backup)")
            return nil
        }
    }
}
