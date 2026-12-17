// Opt-in, optimized desktop probe. Only our own render layers and process counters are read.
import SwiftUI
import Carbon.HIToolbox

@main @MainActor
enum PerformanceChecks {
    static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()
        let suite = "Recall.Performance.\(UUID())"
        let prefs = UserDefaults(suiteName: suite)!
        defer { prefs.removePersistentDomain(forName: suite) }
        let testKey = HotKey(keyCode: UInt32(kVK_F19), modifiers: UInt32(shiftKey | optionKey))
        prefs.set(try JSONEncoder().encode(testKey), forKey: "hotKey")
        let model = AppModel(defaults: prefs)
        let delegate = RecallDelegate(model: model)
        delegate.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
        defer { delegate.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification)) }
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            print("Skipping animation samples because Reduce Motion is enabled")
            return
        }
        print("Enabled commands: \(model.commands.count), visible limit: \(model.recentLimit)")
        run(0.25)
        for attempt in 1...3 {
            let start = CACurrentMediaTime()
            model.onTrigger?()
            let returned = CACurrentMediaTime()
            guard let stage = app.windows.first(where: {
                $0.isVisible && !$0.canBecomeKey && $0.frame == $0.screen?.frame
            }), let shade = stage.contentView?.layer?.sublayers?.first else {
                fatalError("Missing shade")
            }
            var curve = [String]()
            for time in [0.04, 0.08, 0.12, 0.20, 0.32, 0.46, 0.56] {
                run(max(0.001, time - (CACurrentMediaTime() - returned)))
                let now = (CACurrentMediaTime() - returned) * 1000
                let shadeOpacity = shade.presentation()?.opacity ?? 0
                let cardOpacity = stage.contentView?.subviews.first?.layer?.presentation()?.opacity ?? 0
                curve.append(String(format: "%.0fms %.2f/%.2f", now, shadeOpacity, cardOpacity))
            }
            print(String(format: "Pass %d: synchronous toggle %.2f ms. Shade/card fractions: %@",
                         attempt, (returned - start) * 1000, curve.joined(separator: ", ")))
            model.onTrigger?()
            run(0.44)
            precondition(!stage.isVisible && stage.contentView == nil)
        }
        run(0.75)
        let before = counters()
        run(5)
        let after = counters()
        print(String(format: "Idle after dismissal (%.2fs): %.3f ms CPU, %llu interrupt wakeups, %llu idle wakeups",
                     after.wall - before.wall, (after.cpu - before.cpu) * 1000,
                     after.interrupts - before.interrupts, after.idle - before.idle))
    }

    static func run(_ duration: Double) {
        RunLoop.current.run(until: Date().addingTimeInterval(duration))
    }

    static func counters() -> (wall: Double, cpu: Double, interrupts: UInt64, idle: UInt64) {
        var usage = rusage()
        precondition(getrusage(RUSAGE_SELF, &usage) == 0)
        var info = task_power_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: info) / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_POWER_INFO), $0, &count)
            }
        }
        precondition(result == KERN_SUCCESS)
        let seconds = Double(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec)
        let micros = Double(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec)
        return (CACurrentMediaTime(), seconds + micros / 1e6, info.task_interrupt_wakeups, info.task_platform_idle_wakeups)
    }
}
