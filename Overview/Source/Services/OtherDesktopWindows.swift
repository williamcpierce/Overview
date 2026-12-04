/*
 Source/Services/OtherDesktopWindows.swift
 Overview

 Finds the Accessibility element of a window on another desktop, such as a full
 screen window. An application lists only the windows on the current desktop,
 but its other windows can still be reached by their element number, which the
 private `_AXUIElementCreateWithRemoteToken` turns into an element, as AltTab
 does. Found this way, a window can be raised, minimized, closed and taken in
 or out of full screen like any other.

 The call is looked up when first needed, so that if a macOS release removes
 it, such windows are simply not found.
*/

import ApplicationServices
import Foundation

enum OtherDesktopWindows {
    private typealias CreateWithRemoteToken =
        @convention(c) (CFData) -> Unmanaged<AXUIElement>?

    private static let createWithRemoteToken: CreateWithRemoteToken? = {
        // RTLD_DEFAULT: HIServices is already loaded with ApplicationServices.
        guard
            let symbol = dlsym(
                UnsafeMutableRawPointer(bitPattern: -2), "_AXUIElementCreateWithRemoteToken")
        else { return nil }
        return unsafeBitCast(symbol, to: CreateWithRemoteToken.self)
    }()

    /// Element numbers are small: a window is usually among the first few
    /// hundred. Each number tried is a message to the application, about 60 µs.
    static let searchLimit: UInt64 = 1000
    /// However many numbers remain, a search that has taken this long stops, so
    /// that a slow application cannot hold up the caller.
    static let searchTimeLimit: TimeInterval = 0.25

    /// Marks the token as one for a Cocoa application's element.
    private static let cocoaMarker: Int32 = 0x636F_636F

    static var isAvailable: Bool { createWithRemoteToken != nil }

    /// The window element with this window server number, if the application
    /// has one. Only windows count: every element inside a window also reports
    /// the window's number. An application that does not answer ends the search
    /// at once, rather than at each of its numbers in turn.
    static func element(processID: pid_t, windowID: CGWindowID) -> AXUIElement? {
        guard let createWithRemoteToken else { return nil }
        let deadline = Date(timeIntervalSinceNow: searchTimeLimit)

        for elementNumber in 0..<searchLimit {
            guard
                let element = createWithRemoteToken(
                    token(processID: processID, elementNumber: elementNumber) as CFData)?
                    .takeRetainedValue()
            else { continue }

            var role: CFTypeRef?
            let result = AXUIElementCopyAttributeValue(
                element, kAXRoleAttribute as CFString, &role)
            if result == .cannotComplete || Date() > deadline { return nil }
            if result == .success, role as? String == kAXWindowRole,
                SourceWindowService.windowID(of: element) == windowID
            {
                return element
            }
        }
        return nil
    }

    /// The process, a zero, the marker and the element number, in this
    /// machine's byte order.
    static func token(processID: pid_t, elementNumber: UInt64) -> Data {
        var token = Data()
        withUnsafeBytes(of: processID) { token.append(contentsOf: $0) }
        withUnsafeBytes(of: Int32(0)) { token.append(contentsOf: $0) }
        withUnsafeBytes(of: cocoaMarker) { token.append(contentsOf: $0) }
        withUnsafeBytes(of: elementNumber) { token.append(contentsOf: $0) }
        return token
    }
}
