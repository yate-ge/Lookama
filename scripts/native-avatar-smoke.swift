import AppKit
import QuartzCore

extension Bundle { static var module: Bundle { .main } }

@main struct NativeSmoke {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let delegate = NativeSmokeDelegate()
        app.delegate = delegate
        app.run()
    }
}

@MainActor final class NativeSmokeDelegate: NSObject, NSApplicationDelegate {
    var window: NSWindow!
    var view: NativeAvatarView!
    var timer: Timer?
    var ticks = 0
    let manifest = AvatarManifest.default
    var presentation: AvatarPresentation {
        CommandLine.arguments.contains("--fullscreen") ? .immersive : .windowed
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        view = NativeAvatarView(frame: NSRect(x: 0, y: 0, width: 640, height: 640))
        window = NSWindow(contentRect: view.frame, styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        view.autoresizingMask = [.width, .height]
        window.title = "watchu · 原生动画验证（约 8 秒）"
        window.contentView = view
        window.backgroundColor = .white
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        if CommandLine.arguments.contains("--fullscreen") {
            window.collectionBehavior = [.fullScreenPrimary]
            window.toggleFullScreen(nil)
        }
        view.configure(manifest: manifest, gaze: .zero, expression: .neutral, active: true, presentation: presentation)
        timer = Timer.scheduledTimer(withTimeInterval: 1 / 60, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.step() }
        }
    }

    func step() {
        ticks += 1
        if ticks == 120 { view.resetMetrics(); view.collectMetrics = true }
        view.configure(manifest: manifest,
                       gaze: CGPoint(x: sin(Double(ticks) / 25) * 0.9, y: cos(Double(ticks) / 31) * 0.8),
                       expression: ticks > 210 && ticks < 260 ? .wide : .neutral, active: true, presentation: presentation)
        guard ticks >= 450 else { return }
        timer?.invalidate()
        view.configure(manifest: manifest, gaze: .zero, expression: .neutral, active: false, presentation: presentation)
        let pausedAt = view.animationTime
        let intervals = view.frameIntervals.sorted()
        let costs = view.renderTimes.sorted()
        let draws = view.drawIntervals.sorted()
        let count = view.renderedFrames
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [self] in
            let report: [String: Any] = [
                "renderer": "AppKit NSView + Core Graphics + CADisplayLink",
                "fullscreen": window.styleMask.contains(.fullScreen),
                "presentation": presentation == .immersive ? "immersive" : "windowed",
                "viewWidth": view.bounds.width, "viewHeight": view.bounds.height,
                "displaySamples": intervals.count, "renderedFrames": count,
                "screenMaxFPS": view.targetFramesPerSecond,
                "medianDisplayMs": percentile(intervals, 0.5), "p95DisplayMs": percentile(intervals, 0.95),
                "medianDrawIntervalMs": percentile(draws, 0.5), "p95DrawIntervalMs": percentile(draws, 0.95),
                "measuredDrawFPS": draws.isEmpty ? 0 : Double(draws.count) * 1000 / draws.reduce(0, +),
                "medianRenderMs": percentile(costs, 0.5), "p95RenderMs": percentile(costs, 0.95),
                "pausedClockStable": view.animationTime == pausedAt
            ]
            if let data = try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]),
               let text = String(data: data, encoding: .utf8) { print(text) }
            guard intervals.count > 60, count > 60, view.animationTime == pausedAt else { exit(1) }
            view.stopDisplayLink()
            exit(0)
        }
    }
    private func percentile(_ values: [Double], _ p: Double) -> Double {
        guard !values.isEmpty else { return 0 }
        return values[min(values.count - 1, Int(Double(values.count) * p))]
    }
}
