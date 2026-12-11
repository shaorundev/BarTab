import AppKit
import Observation

/// Keeps the menu bar item where it can be seen.
///
/// macOS hides menu bar items that do not fit (on a Mac with a notch, those that fall under or left
/// of it), newest first and without telling anyone. When that happens to BarTab, the guard first
/// moves the item to the right-hand side of the menu bar, among the items that are shown, by
/// writing the position macOS keeps in BarTab's own preferences and adding the item again. If it is
/// still hidden after that, the item switches to a compact one-line form.
///
/// Only BarTab's own preferences are written. Other apps' items keep their order; one of them may be
/// the one macOS hides instead.
@MainActor
@Observable
final class MenuBarGuard {
    /// Bound to the MenuBarExtra: set false and back to true to have macOS place the item again.
    var inserted = true
    /// One line of numbers without names, when even a move to the right was not enough.
    private(set) var compact = false

    /// Distance from the screen's right edge to the item's right edge, in points: to the left of
    /// the clock and Control Center, inside the visible part of the bar.
    @ObservationIgnored private let rightSidePosition: Double = 260
    @ObservationIgnored private let positionKey = "NSStatusItem Preferred Position Item-0"
    @ObservationIgnored private var lastMove = Date.distantPast
    @ObservationIgnored private var checkTask: Task<Void, Never>?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private weak var observedWindow: NSWindow?

    func start() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.scheduleCheck() }
        })
        scheduleCheck(after: 2)
        // A light heartbeat for changes that send no notification (the item removed with ⌘-drag).
        Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
    }

    /// Call when the item's width may have changed (new numbers, another style).
    func scheduleCheck(after seconds: Double = 1) {
        checkTask?.cancel()
        checkTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            self?.check()
        }
    }

    private var statusWindow: NSWindow? {
        NSApp.windows.first { String(describing: type(of: $0)).contains("StatusBarWindow") }
    }

    /// Hidden when macOS reports it occluded, when it sits left of the notch's right edge, or off screen.
    static func isHidden(_ window: NSWindow) -> Bool {
        guard let screen = window.screen ?? NSScreen.main else { return true }
        let f = window.frame
        if f.minX < screen.frame.minX || f.maxX > screen.frame.maxX + 1 { return true }
        if let right = screen.auxiliaryTopRightArea, f.minX < screen.frame.minX + right.minX { return true }
        return !window.occlusionState.contains(.visible)
    }

    private func check() {
        guard let window = statusWindow else {
            if !inserted { inserted = true }    // removed from the bar: put it back
            return
        }
        observe(window)
        guard Self.isHidden(window) else { return }
        // Moving is cheap but makes the bar reshuffle: at most once every ten minutes.
        if Date().timeIntervalSince(lastMove) > 600 {
            lastMove = Date()
            reinsert()
            scheduleCheck(after: 1.5)
        } else if !compact {
            compact = true
            reinsert()
        }
    }

    /// Takes the item out and adds it back on the right-hand side. macOS forgets the saved position
    /// when the item is removed, so it is written in between.
    private func reinsert() {
        inserted = false
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(200))
            UserDefaults.standard.set(self.rightSidePosition, forKey: self.positionKey)
            self.inserted = true
        }
    }

    /// Re-check whenever macOS changes whether the item can be seen (another app adds an item).
    private func observe(_ window: NSWindow) {
        guard observedWindow !== window else { return }
        observedWindow = window
        observers.append(NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.scheduleCheck() }
        })
    }
}
