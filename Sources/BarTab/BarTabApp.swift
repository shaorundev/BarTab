import AppKit
import SwiftUI
import BarTabCore

@main
struct BarTabApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        MenuBarExtra(isInserted: Binding(get: { model.menuBarGuard.inserted },
                                         set: { model.menuBarGuard.inserted = $0 })) {
            PanelView(model: model)
        } label: {
            Image(nsImage: MenuBarImage.render(model.menuBarStyle, items: model.menuBarItems,
                                               compact: model.menuBarGuard.compact))
        }
        .menuBarExtraStyle(.window)

        Window("BarTab 详情", id: "details") {
            DetailsView(model: model)
        }
        .defaultSize(width: 1060, height: 800)
        .windowResizability(.contentMinSize)

        Window("BarTab 设置", id: "settings") {
            SettingsView(model: model)
        }
        .windowResizability(.contentSize)
    }
}

