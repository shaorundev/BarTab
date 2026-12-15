import ServiceManagement
import SwiftUI
import BarTabCore

/// Settings, in the style of a modern Mac app: tabs along the top, grouped sections below.
struct SettingsView: View {
    @Bindable var model: AppModel
    @State private var tab: SettingsTab

    init(model: AppModel, initialTab: SettingsTab = .tools) {
        self.model = model
        _tab = State(initialValue: initialTab)
    }

    var body: some View {
        VStack(spacing: 0) {
            SettingsTabs(tab: $tab)
                .padding(.top, 34).padding(.bottom, 10)
            Divider().opacity(0.6)
            Group {
                switch tab {
                case .tools: ToolsSettings(model: model)
                case .menuBar: MenuBarSettings(model: model)
                case .general: GeneralSettings()
                case .about: AboutSettings(model: model)
                }
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(width: 520)
        .background(VisualEffect(material: .windowBackground))
        .ignoresSafeArea()
    }
}

enum SettingsTab: CaseIterable, Identifiable {
    case tools, menuBar, general, about
    var id: Self { self }

    var title: String {
        switch self {
        case .tools: return "工具"
        case .menuBar: return "菜单栏"
        case .general: return "通用"
        case .about: return "关于"
        }
    }

    var symbol: String {
        switch self {
        case .tools: return "square.stack.3d.up"
        case .menuBar: return "menubar.rectangle"
        case .general: return "gearshape"
        case .about: return "info.circle"
        }
    }
}

struct SettingsTabs: View {
    @Binding var tab: SettingsTab

    var body: some View {
        HStack(spacing: 4) {
            ForEach(SettingsTab.allCases) { t in
                let on = t == tab
                Button { withAnimation(.easeOut(duration: 0.15)) { tab = t } } label: {
                    VStack(spacing: 4) {
                        Image(systemName: t.symbol).font(.system(size: 17, weight: .regular))
                            .symbolVariant(on ? .fill : .none)
                            .frame(height: 20)
                        Text(t.title).font(.system(size: 11, weight: on ? .semibold : .regular))
                    }
                    .foregroundStyle(on ? Color.accentColor : Color.secondary)
                    .frame(width: 68, height: 50)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(on ? Color.primary.opacity(0.07) : .clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Tools

struct ToolsSettings: View {
    @Bindable var model: AppModel

    var body: some View {
        Form {
            Section {
                ForEach(model.order) { tool in ToolSettingsRow(model: model, tool: tool) }
                    .onMove { from, to in model.order.move(fromOffsets: from, toOffset: to) }
            } header: {
                HStack {
                    Text("工具")
                    Spacer()
                    Text("面板").frame(width: 46)
                    Text("菜单栏").frame(width: 46)
                }
                .padding(.trailing, 2)
            } footer: {
                Text("拖动排序，面板和菜单栏都按这个顺序。暂无记录的工具会先隐藏，有了记录后自动出现。")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

struct ToolSettingsRow: View {
    @Bindable var model: AppModel
    let tool: Tool

    var body: some View {
        let shown = !model.hidden.contains(tool)
        HStack(spacing: 10) {
            Image(systemName: "line.3.horizontal").font(.system(size: 11)).foregroundStyle(.tertiary)
            Image(nsImage: AppIcons.icon(for: tool)).resizable().frame(width: 26, height: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text(tool.displayName).font(.system(size: 13, weight: .medium))
                Group {
                    if model.loaded && !model.hasRecords(tool) {
                        Text("这台 Mac 上暂无记录")
                    } else if let s = model.summaries[tool], s.hasData {
                        Text("今天 \(Format.dollars(micros: s.today.costMicros)) · 累计 \(Format.dollars(micros: s.total.costMicros))")
                            .monospacedDigit()
                    }
                }
                .font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Spacer()
            Toggle("", isOn: Binding(
                get: { shown },
                set: { on in if on { model.hidden.remove(tool) } else { model.hidden.insert(tool) } }
            ))
            .toggleStyle(.switch).labelsHidden().controlSize(.small)
            .frame(width: 46)
            .help("在面板和详情里显示 \(tool.displayName)")
            Toggle("", isOn: Binding(
                get: { !model.notInMenuBar.contains(tool) },
                set: { on in if on { model.notInMenuBar.remove(tool) } else { model.notInMenuBar.insert(tool) } }
            ))
            .toggleStyle(.switch).labelsHidden().controlSize(.small)
            .frame(width: 46)
            .disabled(!shown)
            .help("在菜单栏显示 \(tool.displayName)")
        }
        .padding(.vertical, 5)
    }
}

// MARK: - Menu bar

struct MenuBarSettings: View {
    @Bindable var model: AppModel

    var body: some View {
        Form {
            Section {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(MenuBarStyle.allCases) { style in
                        StyleCard(model: model, style: style)
                    }
                }
                .padding(.vertical, 4)
                Toggle(isOn: $model.menuBarCompact) {
                    Text("紧凑")
                    Text("一行数字，不显示名字，占地最小")
                }
            } header: {
                Text("样式")
            } footer: {
                Text("菜单栏图标太多时，macOS 会隐藏放不下的图标。BarTab 被隐藏时会在 Dock 里出现，换成更窄的样式就能回到菜单栏。")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

/// One style, drawn exactly as the menu bar would show it right now.
struct StyleCard: View {
    @Bindable var model: AppModel
    let style: MenuBarStyle

    var body: some View {
        let on = model.menuBarStyle == style
        let image = MenuBarImage.render(style, items: model.menuBarItems, compact: model.menuBarCompact)
        Button { model.menuBarStyle = style } label: {
            VStack(alignment: .leading, spacing: 8) {
                ZStack(alignment: .trailing) {
                    RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.primary.opacity(0.06))
                    Image(nsImage: image)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(.horizontal, 10)
                }
                .frame(height: 34)
                .clipped()
                HStack(spacing: 6) {
                    Image(systemName: on ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(on ? Color.accentColor : Color.secondary.opacity(0.5))
                    Text(style.title).font(.system(size: 12, weight: on ? .semibold : .regular))
                    Spacer()
                    Text("\(Int(image.size.width.rounded())) pt").font(.system(size: 10.5)).foregroundStyle(.tertiary)
                        .monospacedDigit()
                }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(on ? Color.accentColor.opacity(0.08) : Color.clear))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(on ? Color.accentColor : Color.primary.opacity(0.1), lineWidth: on ? 1.5 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - General

struct GeneralSettings: View {
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $launchAtLogin) {
                    Text("登录时启动")
                    Text("开机后 BarTab 自动出现在菜单栏")
                }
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
            Section {
                LabeledContent("刷新") { Text("面板里的 ↻ 按钮，或打开面板时按 ⌘R").foregroundStyle(.secondary) }
                LabeledContent("自动更新") { Text("工具写入新记录后几秒内").foregroundStyle(.secondary) }
            } header: {
                Text("数据")
            }
        }
    }
}

// MARK: - About

struct AboutSettings: View {
    let model: AppModel

    var body: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    BrandMark(size: 52)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("BarTab").font(.system(size: 17, weight: .semibold))
                        Text("版本 \(AppInfo.version)").font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
                Label {
                    Text("只读取本机文件，不联网，不上传任何数据，也不读取任何登录凭据。")
                } icon: {
                    Image(systemName: "lock.shield").foregroundStyle(.green)
                }
                .font(.system(size: 12))
            }
            Section {
                LabeledContent("核对日期", value: model.pricingChecked)
                LabeledContent("来源") {
                    HStack(spacing: 12) {
                        ForEach(PricingTable.bundled.sources.sorted(by: { $0.key < $1.key }), id: \.key) { k, v in
                            if let url = URL(string: v) { Link(["openai": "OpenAI"][k] ?? k.capitalized, destination: url) }
                        }
                    }
                }
            } header: {
                Text("单价")
            } footer: {
                Text("费用按各家官网 API 标准单价折算，没有公开单价的模型不计入。")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
