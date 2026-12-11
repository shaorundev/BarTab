import AppKit
import SwiftUI
import BarTabCore

@main
struct BarTabApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        MenuBarExtra {
            PanelView(model: model)
        } label: {
            Image(nsImage: MenuBarImage.render(model.menuBarStyle, items: model.menuBarItems))
        }
        .menuBarExtraStyle(.window)

        Window("BarTab 设置", id: "settings") {
            SettingsView(model: model)
        }
        .windowResizability(.contentSize)
    }
}

