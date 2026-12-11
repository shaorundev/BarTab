import AppKit
import Observation

/// Notices when macOS is not showing BarTab's menu bar item, and does nothing else about it.
///
/// macOS hides menu bar items that do not fit (on a Mac with a notch, those that fall under or
/// left of it), newest first and without telling anyone. BarTab does not move itself or push other
/// apps' items aside: it only reports the fact, so the app can offer another way in (a Dock icon)
/// and suggest a narrower style.
@MainActor
@Observable
final class MenuBarWatcher {
    /// True while the item is in the bar but cannot be seen.
    private(set) var hidden = false
    /// Bound to the MenuBarExtra. Becomes false when the user removes the item (⌘-drag out).
    var inserted = true

    /// Hidden behind the notch, crowded out, or removed: either way there is no item to click.
    var unreachable: Bool { hidden || !inserted }

    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private weak var observedWindow: NSWindow?

    func start() {
        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.scheduleCheck() }
        })
        // Other apps adding or removing items send BarTab no notification of their own.
        Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
        scheduleCheck(after: 2)
    }

    /// Call when the item's width may have changed (another style, more tools).
    func scheduleCheck(after seconds: Double = 1) {
        task?.cancel()
        task = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            self?.check()
        }
    }

    private func check() {
        guard inserted, let window = NSApp.windows.first(where: { String(describing: type(of: $0)).contains("StatusBarWindow") }) else {
            if hidden { hidden = false }
            return
        }
        if observedWindow !== window {
            observedWindow = window
            observers.append(NotificationCenter.default.addObserver(
                forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.scheduleCheck(after: 0.5) }
            })
        }
        let now = Self.isHidden(window)
        if now != hidden { hidden = now }
    }

    /// Hidden when it sits left of the notch's right edge, off screen, or macOS reports it occluded.
    static func isHidden(_ window: NSWindow) -> Bool {
        guard let screen = window.screen ?? NSScreen.main else { return true }
        let f = window.frame
        if f.minX < screen.frame.minX || f.maxX > screen.frame.maxX + 1 { return true }
        if let right = screen.auxiliaryTopRightArea, f.minX < screen.frame.minX + right.minX { return true }
        return !window.occlusionState.contains(.visible)
    }
}
