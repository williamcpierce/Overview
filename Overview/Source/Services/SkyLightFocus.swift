/*
 Source/Services/SkyLightFocus.swift
 Overview

 Brings forward one window that is on another desktop, such as a full screen
 window, switching to that desktop. No public API can: an application lists
 only the windows on the current desktop to the Accessibility API, and
 activating it shows whichever of its windows it chooses.

 This uses private SkyLight calls, as AltTab and Hammerspoon do. They are looked
 up when first needed rather than linked, so that if a macOS release removes
 them, Overview still starts, and switching falls back to activating the
 window's application.
*/

import AppKit

enum SkyLightFocus {
    /// Makes the process frontmost with this window in front, as a click would.
    private typealias SetFrontProcess =
        @convention(c) (UnsafeMutablePointer<ProcessSerialNumber>, CGWindowID, UInt32) -> CGError
    /// Sends an event record straight to a process.
    private typealias PostEventRecord =
        @convention(c) (UnsafeMutablePointer<ProcessSerialNumber>, UnsafeMutablePointer<UInt8>)
        -> CGError
    /// Deprecated since macOS 10.9 and so looked up too, to keep the build
    /// free of warnings, but still the only way to a process's serial number.
    private typealias ProcessForPID =
        @convention(c) (pid_t, UnsafeMutablePointer<ProcessSerialNumber>) -> OSStatus

    private static let skyLight = dlopen(
        "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)

    private static let setFrontProcess: SetFrontProcess? = function(
        "_SLPSSetFrontProcessWithOptions", in: skyLight)
    private static let postEventRecord: PostEventRecord? = function(
        "SLPSPostEventRecordTo", in: skyLight)
    private static let processForPID: ProcessForPID? = function(
        "GetProcessForPID", in: UnsafeMutableRawPointer(bitPattern: -2))  // RTLD_DEFAULT

    /// The mode a user's click would use.
    private static let userGenerated: UInt32 = 0x200

    static var isAvailable: Bool {
        setFrontProcess != nil && postEventRecord != nil && processForPID != nil
    }

    /// Switches to the window's desktop and brings the window to the front of
    /// it, making it the key window. Returns false if the calls are missing or
    /// refused.
    static func bringForward(processID: pid_t, windowID: CGWindowID) -> Bool {
        guard let setFrontProcess, let processForPID else { return false }

        var process = ProcessSerialNumber()
        guard processForPID(processID, &process) == noErr,
            setFrontProcess(&process, windowID, userGenerated) == .success
        else { return false }

        makeKeyWindow(windowID, of: &process)
        return true
    }

    // MARK: - Private Methods

    /// Without these two events the window comes forward but another of its
    /// application's windows keeps the keyboard. The layout of the record is
    /// from Hammerspoon issue 370, as AltTab uses it.
    private static func makeKeyWindow(_ windowID: CGWindowID, of process: inout ProcessSerialNumber)
    {
        guard let postEventRecord else { return }

        for kind: UInt8 in [0x01, 0x02] {
            var record = [UInt8](repeating: 0, count: 0xF8)
            record[0x04] = 0xF8
            record[0x08] = kind
            record[0x3A] = 0x10
            withUnsafeBytes(of: windowID.littleEndian) { bytes in
                for (offset, byte) in bytes.enumerated() {
                    record[0x3C + offset] = byte
                }
            }
            for offset in 0x20..<0x30 {
                record[offset] = 0xFF
            }
            _ = record.withUnsafeMutableBufferPointer { buffer in
                postEventRecord(&process, buffer.baseAddress!)
            }
        }
    }

    private static func function<Function>(
        _ name: String, in library: UnsafeMutableRawPointer?
    ) -> Function? {
        guard let library, let symbol = dlsym(library, name) else { return nil }
        return unsafeBitCast(symbol, to: Function.self)
    }
}
