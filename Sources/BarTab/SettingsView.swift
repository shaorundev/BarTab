import ServiceManagement
import SwiftUI
import BarTabCore

struct SettingsView: View {
    @Bindable var model: AppModel
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        Form {
            Section {
                List {
                    ForEach(model.order) { tool in
                        HStack(spacing: 10) {
                            Image(systemName: "line.3.horizontal").foregroundStyle(.tertiary)
                            Image(nsImage: AppIcons.icon(for: tool)).resizable().frame(width: 20, height: 20)
                            Text(tool.displayName)
                            if model.loaded && !model.hasRecords(tool) {
                                Text("暂无记录").font(.caption).foregroundStyle(.tertiary)
                                    .help("这台 Mac 上还没有 \(tool.displayName) 的使用记录；有了之后会自动出现在面板里。")
                            }
                            Spacer()
                            Circle().fill(tool.color).frame(width: 9, height: 9)
                            let inBar = !model.notInMenuBar.contains(tool)
                            Button {
                                if inBar { model.notInMenuBar.insert(tool) } else { model.notInMenuBar.remove(tool) }
                            } label: {
                                Image(systemName: inBar ? "menubar.rectangle" : "menubar.rectangle")
                                    .foregroundStyle(inBar ? AnyShapeStyle(tool.color) : AnyShapeStyle(.quaternary))
                            }
                            .buttonStyle(.borderless)
                            .help(inBar ? "在菜单栏显示（点击取消）" : "不在菜单栏显示（点击显示）")
                            Toggle("", isOn: Binding(
                                get: { !model.hidden.contains(tool) },
                                set: { on in if on { model.hidden.remove(tool) } else { model.hidden.insert(tool) } }
                            ))
                            .toggleStyle(.switch).labelsHidden().controlSize(.small)
                        }
                        .padding(.vertical, 2)
                    }
                    .onMove { from, to in model.order.move(fromOffsets: from, toOffset: to) }
                }
                .frame(height: 118)
            } header: {
                Text("工具顺序与显示")
            } footer: {
                Text("拖动排序，面板和菜单栏都按这个顺序。开关控制是否显示该工具，菜单栏图标控制它是否出现在菜单栏。暂无记录的工具会先隐藏，有了记录后自动出现。")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section {
                Picker("菜单栏显示", selection: $model.menuBarStyle) {
                    ForEach(MenuBarStyle.allCases) { Text($0.title).tag($0) }
                }
                Toggle("紧凑（单行，不显示名字）", isOn: $model.menuBarCompact)
            } header: {
                Text("菜单栏")
            } footer: {
                Text(model.menuBarCompact
                     ? "只有数字，用工具的颜色区分，占地最小。"
                     : "上面是名字、下面是数字，用竖线隔开。菜单栏图标太多时 macOS 会隐藏放不下的图标，可以换成更窄的样式。")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section("通用") {
                Toggle("登录时启动", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, on in
                        do {
                            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                            loginError = nil
                        } catch {
                            loginError = error.localizedDescription
                            launchAtLogin = SMAppService.mainApp.status == .enabled
                        }
                    }
                if let loginError { Text(loginError).font(.caption).foregroundStyle(.red) }
            }

            Section("关于") {
                LabeledContent("版本", value: AppInfo.version)
                LabeledContent("单价核对日期", value: model.pricingChecked)
                HStack(spacing: 12) {
                    ForEach(PricingTable.bundled.sources.sorted(by: { $0.key < $1.key }), id: \.key) { k, v in
                        if let url = URL(string: v) { Link(k.capitalized, destination: url) }
                    }
                }
                .font(.caption)
                Text("只读取本机文件，不上传任何数据。费用按各家官网 API 标准单价折算，没有公开单价的模型不计入。")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 420)
        .fixedSize(horizontal: false, vertical: true)
    }
}
