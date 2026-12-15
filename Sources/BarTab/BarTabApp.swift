import AppKit
import SwiftUI
import BarTabCore

/// Clicking the Dock icon (shown only while the menu bar item cannot be seen) opens the panel.
final class AppDelegate: NSObject, NSApplicationDelegate {
    var model: AppModel?

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        MainActor.assumeIsolated {
            if !flag { model?.openWindow?("panel") }
        }
        return true
    }
}

/// The menu bar item. It also hands the window opener to the model.
struct MenuBarLabel: View {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Image(nsImage: MenuBarImage.render(model.menuBarStyle, items: model.menuBarItems, compact: model.menuBarCompact))
            .onAppear {
                let open = openWindow
                model.openWindow = { open(id: $0) }
            }
    }
}

@main
struct BarTabApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppModel()

    var body: some Scene {
        MenuBarExtra(isInserted: Binding(get: { model.menuBarWatcher.inserted },
                                         set: { model.menuBarWatcher.inserted = $0 })) {
            PanelView(model: model)
                .onAppear { delegate.model = model }
        } label: {
            MenuBarLabel(model: model)
                .onAppear { delegate.model = model }
        }
        .menuBarExtraStyle(.window)

        // The panel in a window of its own, for when the menu bar item cannot be clicked.
        Window("BarTab", id: "panel") {
            PanelView(model: model)
        }
        .windowResizability(.contentSize)

        Window("BarTab 详情", id: "details") {
            DetailsView(model: model)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1060, height: 800)
        .windowResizability(.contentMinSize)

        Window("BarTab 设置", id: "settings") {
            SettingsView(model: model)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
    }
}

