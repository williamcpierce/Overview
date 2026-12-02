import Combine
import Darwin
import Defaults
import ScreenCaptureKit
import XCTest

/// Opt-in load test: many live previews at a high frame rate, while window titles,
/// sizes and the window list keep changing. It reports CPU, memory, the frame rate
/// each preview really gets and how late the main thread answers, per phase.
///
/// Run with `OVERVIEW_STRESS=1` (through xcodebuild, `TEST_RUNNER_OVERVIEW_STRESS=1`).
/// Settings: `STRESS_PREVIEWS`, `STRESS_FPS`, `STRESS_SECONDS` (per phase),
/// `STRESS_OUT` (path of the JSON report), `STRESS_HOLD` (seconds to idle at the end,
/// for `leaks` and `vmmap` from outside). Windows cover the screen while it runs.
final class StressTests: LivePreviewTestCase {
    private var frameCounts: [Int] = []
    private var subscriptions = Set<AnyCancellable>()
    private let probe = LatencyProbe()
    private let watchdog = StallWatchdog()

    private struct PhaseResult: Codable {
        var phase: String
        var seconds: Double
        var cpuPercent: Double
        /// Work done, which does not depend on how fast the cores were running.
        var gigacyclesPerSecond: Double
        var gigainstructionsPerSecond: Double
        /// Share of cycles run on performance cores, and the kernel's estimate of power.
        var performanceCoreShare: Double
        var milliwatts: Double
        var footprintStartMB: Double
        var footprintEndMB: Double
        var fpsPerPreviewMean: Double
        var fpsPerPreviewMin: Double
        var latencyP50ms: Double
        var latencyP99ms: Double
        var latencyMaxms: Double
        var threads: Int
        var stepsRun: Int
    }

    func testStress() async throws {
        let env = ProcessInfo.processInfo.environment
        try XCTSkipUnless(env["OVERVIEW_STRESS"] == "1", "Opt-in load test")
        let count = Int(env["STRESS_PREVIEWS"] ?? "") ?? 8
        let fps = Double(env["STRESS_FPS"] ?? "") ?? 120
        let seconds = Double(env["STRESS_SECONDS"] ?? "") ?? 12
        let hold = Double(env["STRESS_HOLD"] ?? "") ?? 0
        let out = env["STRESS_OUT"] ?? "/tmp/overview-stress.json"

        Defaults[.captureFrameRate] = fps
        probe.start()
        watchdog.start(mainThread: mach_thread_self())
        defer {
            probe.stop()
            watchdog.stop()
            try? watchdog.report().write(
                toFile: out + ".stalls.txt", atomically: true, encoding: .utf8)
        }

        var results: [PhaseResult] = []
        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        // MARK: Targets: windows whose picture changes on every frame.
        var targets: [NSWindow] = []
        for index in 0..<count {
            let target = openTarget("Stress \(index)", size: NSSize(width: 320, height: 180))
            // Windows off the screen are not drawn, so there would be nothing to capture.
            target.setFrameOrigin(
                NSPoint(
                    x: screen.minX + CGFloat(index % 12) * 60,
                    y: screen.minY + 40 + CGFloat(index / 12) * 40))
            Self.animate(target)
            targets.append(target)
        }
        var retitles = 0
        results.append(
            try await phase("targets only", seconds: seconds, count: count) { _ in })

        // MARK: Previews, all at the chosen rate.
        let columns = max(1, Int(Double(count).squareRoot().rounded(.up)))
        let tile = NSSize(
            width: max(160, screen.width / CGFloat(columns)),
            height: max(90, screen.height / CGFloat((count + columns - 1) / columns)))
        frameCounts = Array(repeating: 0, count: count)
        var previewWindows: [NSWindow] = []
        for index in 0..<count {
            let frame = NSRect(
                x: screen.minX + CGFloat(index % columns) * tile.width,
                y: screen.minY + CGFloat(index / columns) * tile.height,
                width: tile.width, height: tile.height)
            let before = Set(manager.captureCoordinators.map(ObjectIdentifier.init))
            previewWindows.append(try openPreview(at: frame))
            let coordinator = try XCTUnwrap(
                manager.captureCoordinators.first { !before.contains(ObjectIdentifier($0)) })
            coordinator.frames.sink { [weak self] _ in self?.frameCounts[index] += 1 }
                .store(in: &subscriptions)
            try await choose("Stress \(index)", for: coordinator)
        }
        try await waitUntil("every preview has a frame", timeout: 60) {
            manager.captureCoordinators.allSatisfy { $0.capturedFrame != nil }
        }

        results.append(
            try await phase("previews, steady", seconds: seconds, count: count) { _ in })

        // MARK: Titles change: 20 a second, spread over the windows.
        results.append(
            try await phase("title churn 20/s", seconds: seconds, count: count) { step in
                // A step is 50 ms: one title change.
                retitles += 1
                targets[step % count].title = "Stress \(step % count) #\(retitles)"
            })

        // MARK: Windows open and close, targets and previews are resized and moved.
        var transient: [NSWindow] = []
        results.append(
            try await phase("window churn + resizing", seconds: seconds, count: count) { step in
                retitles += 1
                targets[step % count].title = "Stress \(step % count) #\(retitles)"
                if step % 5 == 0 {
                    // 4 windows a second appear, and go after half a second.
                    transient.append(
                        makeTargetWindow(
                            title: "Transient \(step)", size: NSSize(width: 300, height: 200),
                            at: NSPoint(x: 100 + (step % 20) * 20, y: 100)))
                    if transient.count > 2 { transient.removeFirst().close() }
                }
                if step % 4 == 0 {
                    // A source changes size, so its stream is reconfigured.
                    let target = targets[(step / 4) % count]
                    var frame = target.frame
                    frame.size.width = 320 + CGFloat((step / 4) % 7) * 6
                    target.setFrame(frame, display: true)
                }
                if step % 8 == 0 {
                    // A preview is resized, which its capture follows after a delay.
                    let preview = previewWindows[(step / 8) % count]
                    var frame = preview.frame
                    frame.size.width = max(160, tile.width + CGFloat((step / 8) % 5) * 8)
                    preview.setFrame(frame, display: true)
                }
            })
        transient.forEach { $0.close() }

        // MARK: Previews close, one by one; memory should come back.
        let beforeClose = footprint()
        results.append(
            try await phase("closing previews", seconds: 6, count: count) { step in
                if step < previewWindows.count {
                    manager.closeWindow(previewWindows[step])
                }
            })
        subscriptions.removeAll()
        targets.forEach { $0.close() }
        try await Task.sleep(nanoseconds: 3_000_000_000)
        let afterClose = footprint()

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let report: [String: Any] = [
            "previews": count, "fps": fps, "secondsPerPhase": seconds,
            "footprintBeforeCloseMB": beforeClose, "footprintAfterCloseMB": afterClose,
        ]
        let data = try encoder.encode(results)
        try JSONSerialization.data(withJSONObject: report).write(
            to: URL(fileURLWithPath: out + ".summary.json"))
        try data.write(to: URL(fileURLWithPath: out))
        print("STRESS summary: \(report)")
        for result in results {
            print(
                String(
                    format:
                        "STRESS | %-26@ | cpu %6.1f%% | %5.2f Gcyc/s %5.2f Ginst/s | rss %6.0f→%6.0f MB | fps mean %6.1f min %6.1f | main p50 %5.1f p99 %6.1f max %7.1f ms | threads %d",
                    result.phase as NSString, result.cpuPercent, result.gigacyclesPerSecond,
                    result.gigainstructionsPerSecond, result.footprintStartMB,
                    result.footprintEndMB, result.fpsPerPreviewMean, result.fpsPerPreviewMin,
                    result.latencyP50ms, result.latencyP99ms, result.latencyMaxms, result.threads))
        }

        // What the app itself logged, for working out why a preview got no frames.
        try? LogHistory.shared.recent.joined(separator: "\n").write(
            toFile: out + ".log.txt", atomically: true, encoding: .utf8)
        FileManager.default.createFile(atPath: out + ".done", contents: Data())
        if hold > 0 { try await Task.sleep(nanoseconds: UInt64(hold * 1_000_000_000)) }
    }

    // MARK: - Measuring

    /// Runs `step` every 50 ms for the given time, and reports what the process did.
    private func phase(
        _ name: String, seconds: Double, count: Int, step: (Int) -> Void
    ) async throws -> PhaseResult {
        let startCPU = cpuSeconds()
        let startWork = work()
        let startPower = power()
        let startFootprint = footprint()
        let startFrames = frameCounts
        let latencyStart = probe.mark()
        let start = Date()
        var steps = 0
        while Date().timeIntervalSince(start) < seconds {
            step(steps)
            steps += 1
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        let elapsed = Date().timeIntervalSince(start)
        let frames = zip(frameCounts, startFrames).map { Double($0 - $1) / elapsed }
        let latencies = probe.samples(since: latencyStart).sorted()
        func percentile(_ p: Double) -> Double {
            latencies.isEmpty
                ? 0 : latencies[min(latencies.count - 1, Int(Double(latencies.count) * p))]
        }
        return PhaseResult(
            phase: name, seconds: elapsed,
            cpuPercent: (cpuSeconds() - startCPU) / elapsed * 100,
            gigacyclesPerSecond: (work().cycles - startWork.cycles) / elapsed / 1e9,
            gigainstructionsPerSecond: (work().instructions - startWork.instructions) / elapsed
                / 1e9,
            performanceCoreShare: {
                let now = power()
                let total = work().cycles - startWork.cycles
                return total > 0
                    ? (now.performanceCycles - startPower.performanceCycles) / total : 0
            }(),
            milliwatts: (power().nanojoules - startPower.nanojoules) / elapsed / 1e6,
            footprintStartMB: startFootprint, footprintEndMB: footprint(),
            fpsPerPreviewMean: frames.isEmpty ? 0 : frames.reduce(0, +) / Double(frames.count),
            fpsPerPreviewMin: frames.min() ?? 0,
            latencyP50ms: percentile(0.5) * 1000, latencyP99ms: percentile(0.99) * 1000,
            latencyMaxms: (latencies.last ?? 0) * 1000, threads: threadCount(), stepsRun: steps)
    }

    private func cpuSeconds() -> Double {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        func seconds(_ time: timeval) -> Double { Double(time.tv_sec) + Double(time.tv_usec) / 1e6 }
        return seconds(usage.ru_utime) + seconds(usage.ru_stime)
    }

    /// Cycles and instructions the process has used so far.
    private func work() -> (cycles: Double, instructions: Double) {
        var info = rusage_info_v4()
        let status = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(getpid(), RUSAGE_INFO_V4, $0)
            }
        }
        return status == 0 ? (Double(info.ri_cycles), Double(info.ri_instructions)) : (0, 0)
    }

    private func power() -> (nanojoules: Double, performanceCycles: Double) {
        var info = rusage_info_v6()
        let status = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(getpid(), RUSAGE_INFO_V6, $0)
            }
        }
        return status == 0 ? (Double(info.ri_energy_nj), Double(info.ri_pcycles)) : (0, 0)
    }

    private func footprint() -> Double {
        var info = task_vm_info_data_t()
        var size = mach_msg_type_number_t(
            MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let status = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(size)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &size)
            }
        }
        return status == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : 0
    }

    private func threadCount() -> Int {
        var threads: thread_act_array_t?
        var count = mach_msg_type_number_t(0)
        guard task_threads(mach_task_self_, &threads, &count) == KERN_SUCCESS else { return 0 }
        if let threads {
            vm_deallocate(
                mach_task_self_, vm_address_t(UInt(bitPattern: threads)),
                vm_size_t(Int(count) * MemoryLayout<thread_t>.size))
        }
        return Int(count)
    }

    /// Makes the window's picture change on every frame, with no work in this process.
    private static func animate(_ window: NSWindow) {
        let view = NSView(frame: window.contentLayoutRect)
        view.wantsLayer = true
        let layer = view.layer!
        layer.backgroundColor = NSColor.red.cgColor
        let animation = CABasicAnimation(keyPath: "backgroundColor")
        animation.fromValue = NSColor.red.cgColor
        animation.toValue = NSColor.blue.cgColor
        animation.duration = 0.7
        animation.autoreverses = true
        animation.repeatCount = .infinity
        layer.add(animation, forKey: "pulse")
        window.contentView = view
    }
}

/// Asks the main queue for the time ten times as often as it can be kept waiting,
/// and notes how long each answer takes.
private final class LatencyProbe: @unchecked Sendable {
    private let lock = NSLock()
    private var all: [Double] = []
    private var running = false

    func start() {
        running = true
        Thread.detachNewThread { [self] in
            while running {
                let sent = CACurrentMediaTime()
                DispatchQueue.main.async { [self] in
                    let late = CACurrentMediaTime() - sent
                    lock.lock()
                    all.append(late)
                    lock.unlock()
                }
                usleep(20_000)
            }
        }
    }

    func stop() { running = false }

    func mark() -> Int {
        lock.lock()
        defer { lock.unlock() }
        return all.count
    }

    func samples(since mark: Int) -> [Double] {
        lock.lock()
        defer { lock.unlock() }
        return Array(all[min(mark, all.count)...])
    }
}

/// Finds where the main thread is when it answers late: every 20 ms it asks the main
/// queue for a heartbeat, and if none has come for 120 ms it stops the main thread
/// for a moment and reads its call stack from the frame pointers.
private final class StallWatchdog: @unchecked Sendable {
    private let lock = NSLock()
    private var running = false
    private var lastBeat = CACurrentMediaTime()
    private var captures: [String] = []

    func start(mainThread: mach_port_t) {
        running = true
        Thread.detachNewThread { [self] in
            var lastCapture = 0.0
            while running {
                DispatchQueue.main.async { [self] in
                    lock.lock()
                    lastBeat = CACurrentMediaTime()
                    lock.unlock()
                }
                usleep(20_000)
                lock.lock()
                let now = CACurrentMediaTime()
                let late = now - lastBeat
                lock.unlock()
                if late > 0.12, now - lastCapture > 0.1, captures.count < 40 {
                    lastCapture = now
                    let stack = backtrace(of: mainThread)
                    lock.lock()
                    captures.append(
                        String(format: "late %.0f ms\n", late * 1000)
                            + stack.joined(separator: "\n"))
                    lock.unlock()
                }
            }
        }
    }

    func stop() { running = false }

    func report() -> String {
        lock.lock()
        defer { lock.unlock() }
        return captures.isEmpty ? "no stalls seen\n" : captures.joined(separator: "\n\n") + "\n"
    }

    private func backtrace(of thread: mach_port_t) -> [String] {
        guard thread_suspend(thread) == KERN_SUCCESS else { return ["could not suspend"] }
        var state = arm_thread_state64_t()
        var count = mach_msg_type_number_t(
            MemoryLayout<arm_thread_state64_t>.size / MemoryLayout<UInt32>.size)
        let status = withUnsafeMutablePointer(to: &state) {
            $0.withMemoryRebound(to: natural_t.self, capacity: Int(count)) {
                thread_get_state(thread, ARM_THREAD_STATE64, $0, &count)
            }
        }
        // Read the stack while the thread is stopped, name the frames after it runs again.
        var addresses: [UInt] = []
        if status == KERN_SUCCESS {
            addresses.append(UInt(state.__pc))
            addresses.append(UInt(state.__lr))
            var frame = UInt(state.__fp)
            while frame > 0x1000, frame % 8 == 0, addresses.count < 60 {
                guard let pointer = UnsafePointer<UInt>(bitPattern: frame) else { break }
                let next = pointer[0]
                let returnAddress = pointer[1]
                if returnAddress == 0 { break }
                addresses.append(returnAddress)
                if next <= frame { break }
                frame = next
            }
        }
        thread_resume(thread)
        return addresses.map { address in
            var info = Dl_info()
            guard let pointer = UnsafeRawPointer(bitPattern: address),
                dladdr(pointer, &info) != 0, let name = info.dli_sname
            else { return String(format: "0x%lx", address) }
            return String(cString: name)
        }
    }
}
