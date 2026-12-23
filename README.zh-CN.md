<div align="center">

[English](README.md) · **简体中文**

<img src="docs/assets/icon.png" width="112" alt="BarTab icon">

# BarTab

### 轻量、安全、精确的 AI 智能体用量监控，常驻 Mac 菜单栏

**Antigravity**、**Codex**、**Claude Code** 今天花了多少，抬眼就能看到。

<p>
<img src="https://img.shields.io/badge/macOS-14%2B-000000?style=flat-square&logo=apple&logoColor=white" alt="macOS 14+">
<img src="https://img.shields.io/badge/Apple%20Silicon%20%7C%20Intel-universal-555555?style=flat-square" alt="Universal">
<img src="https://img.shields.io/badge/Swift-6-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 6">
<img src="https://img.shields.io/badge/version-0.1.2-3B7BF0?style=flat-square" alt="0.1.2">
<img src="https://img.shields.io/badge/license-MIT-10A37F?style=flat-square" alt="MIT">
</p>

<img src="docs/assets/demo.webp" width="880" alt="BarTab 演示">

</div>

<br>

| 🪶 轻量 | 🔒 安全 | 🎯 精确 |
| :-- | :-- | :-- |
| 事件驱动，日志有变化才读、只读新增部分。空闲时 CPU 约 0.4%。 | 只读本地日志。不联网，不碰登录凭证，不改动其他软件的任何文件和设置。 | 数字直接来自工具记下的 token，按官方单价逐条计费，精确到每一次请求。 |

## ✨ 功能

| | |
| :-- | :-- |
| 💵 **菜单栏一眼看** | 三个工具今天的 API 等价费用，各用自己的颜色；也可以只显示一个合计，或单行紧凑样式 |
| 📊 **面板** | 今天 / 本周 / 累计的输出和费用，近 30 天趋势，本周最常用的模型和项目 |
| ⏳ **额度** | Codex 周额度剩余多少、几天后重置 |
| 🔍 **详情窗口** | 按今天、本周、近 30 天、累计查看费用走势和排行 |
| 🧩 **费用组成** | 输出、未缓存输入、缓存写入、缓存读取各花了多少，缓存命中率一目了然 |
| 🗂 **按模型、按项目** | 看钱花在了哪个模型、哪个项目上 |
| 🖥 **系统状态** | 面板顶部显示 CPU、内存、GPU、网络、磁盘 |
| 🗄 **完整历史** | 记录存进本地数据库，工具清理了日志，历史依然在 |
| 🔄 **自动发现** | 只显示装了的工具；之后再装上的，会自动出现 |
| 🧭 **不怕被挤掉** | 菜单栏放不下时自动出现在 Dock，点一下就打开面板 |
| 🚀 **开机启动** | 设置里一键打开 |
| 🌗 **浅色 / 深色** | 跟随系统外观 |

## 🧰 支持的工具

| | 工具 | 能看到 | 读取自 |
| :-: | :-- | :-- | :-- |
| 🔵 | **Antigravity** | 费用 · token · 模型 · 项目 | `~/.gemini/antigravity` |
| 🟢 | **Codex** | 费用 · token · 模型 · 项目 · **周额度** | `~/.codex/sessions` |
| 🟠 | **Claude Code** | 费用 · token · 模型 · 项目 · **缓存写入** | `~/.claude/projects` |

> [!TIP]
> 自定义位置也能识别：`CODEX_HOME`、`CLAUDE_CONFIG_DIR`、`~/.config/claude` 和 Antigravity CLI。统计结果保存在 `~/Library/Application Support/BarTab/usage.sqlite`，读取细节见 [docs/DATA-SOURCES.md](docs/DATA-SOURCES.md)。

## 📦 安装

**⬇️ 下载**：在 [Releases](../../releases) 下载 `BarTab-x.y.z.zip`，解压后把 `BarTab.app` 拖进"应用程序"。

第一次打开时，在"系统设置 → 隐私与安全性"里点"仍要打开"；或者运行：

```bash
xattr -dr com.apple.quarantine /Applications/BarTab.app
```

**⚡️ 一行脚本**

```bash
curl -fsSL https://raw.githubusercontent.com/shaorundev/BarTab/main/install.sh | bash
```

**🛠 从源码构建**（只需 Command Line Tools）

```bash
make run
```

## 📝 更新日志

### `v0.1.2` · 新模型 ![latest](https://img.shields.io/badge/-latest-10A37F?style=flat-square)

- 🎯 **计价**：新增 Claude Opus 5.6、Claude Sonnet 5.6、GPT-6.1 Terra、GPT-6 Luna、Gemini Helium 的单价（2026-12-24 核对）
- 🐛 **修复**：Claude Opus 5.6 和 Antigravity 的 Gemini Hydrogen 没有费用；之前的记录会自动补算

### `v0.1.1` · 问题修复

- 🐛 **修复**：Antigravity 改了模型显示名后费用显示为 $0；现在按模型 ID 计价，之前的记录会自动补算

### `v0.1.0` · 首个版本

- 💵 **菜单栏**：每个工具今天的费用，四种样式（费用、合计、输出、额度），都可以切换成紧凑显示
- 📊 **面板**：每个工具一张卡片，含输出、费用、近 30 天趋势、主要模型和项目；Codex 周额度；系统监控；⌘R 刷新
- 🔍 **详情窗口**：四个时间段的费用走势、费用组成，以及按模型、按项目的排行
- ⚙️ **设置**：拖动排序，分别选择显示位置，实时预览挑选菜单栏样式，登录时启动
- 🎯 **计价**：Anthropic、OpenAI、Google 官网 API 单价，含长上下文分档（2026-12-12 核对）
- 🔒 **隐私**：只读本地日志，不联网

[完整更新日志 →](CHANGELOG.zh-CN.md)

<details>
<summary><b>👩‍💻 开发</b></summary>

<br>

```bash
make test          # 单元测试
make integration   # 用本机真实日志跑一遍，打印汇总
make verify-cost   # 用原始日志独立重算每条记录的费用，和本地库对比
make app           # build/BarTab.app（本机架构）
make universal     # Apple 芯片 + Intel
make demo          # 用虚构数据录制 README 演示动画（需要 img2webp）
make icon          # 重新生成图标
```

调试参数（加在 `BarTab.app/Contents/MacOS/BarTab` 后面）：

- `--preview`：在普通窗口里显示面板
- `--snapshot out.png [--dark]`：截图后退出；再加 `--window panel|settings|details [--tab N]` 用真实窗口截图
- `--demo`：使用虚构数据运行

版本规则见 [docs/VERSIONING.md](docs/VERSIONING.md)。

</details>

## 📄 许可

[MIT](LICENSE)
