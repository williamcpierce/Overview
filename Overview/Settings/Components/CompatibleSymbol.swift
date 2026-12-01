/*
 Settings/Components/CompatibleSymbol.swift
 Overview

 Icons that are newer than the oldest macOS Overview supports, each with a
 stand-in. A missing symbol draws nothing, without any error.
*/

import Foundation

struct CompatibleSymbol {
    let preferred: String
    /// The first major version of macOS that has the preferred symbol.
    let preferredSince: Int
    let fallback: String

    static let sources = CompatibleSymbol(
        preferred: "inset.filled.rectangle.badge.record", preferredSince: 15,
        fallback: "rectangle.on.rectangle")
    static let applyLayout = CompatibleSymbol(
        preferred: "checkmark.arrow.trianglehead.counterclockwise", preferredSince: 15,
        fallback: "checkmark.circle")
    static let chat = CompatibleSymbol(
        preferred: "bubble.fill", preferredSince: 14, fallback: "bubble.left.fill")

    static let all = [sources, applyLayout, chat]

    func name(onMacOS major: Int) -> String {
        major >= preferredSince ? preferred : fallback
    }

    var name: String {
        name(onMacOS: ProcessInfo.processInfo.operatingSystemVersion.majorVersion)
    }
}
