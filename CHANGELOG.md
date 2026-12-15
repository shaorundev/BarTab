# Changelog

格式参照 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/)，版本号遵循 [SemVer](https://semver.org/lang/zh-CN/)。
版本规则见 [docs/VERSIONING.md](docs/VERSIONING.md)。

## Unreleased

- App icon: a receipt whose line items are the three tools' bars (a bar chart and a bar tab), on navy; also the mark in the panel, details and settings. `make icon` rebuilds it from its artwork
- Panel: each tool on its own rounded card, today's cost in the tool's color, the BarTab mark in the header, and quiet pill buttons (详情, 设置, quit) that light up under the pointer
- Details window edge to edge: no title bar strip, a translucent sidebar under the window buttons, and a header that stays put while the dashboard scrolls
- Settings redone with tabs (工具 / 菜单栏 / 通用 / 关于): per-tool panel and menu bar switches, menu bar styles chosen from live previews with their widths
- Tools with no records on this Mac are left out of the panel and details window until they have some; with none at all, the panel says so
- A tool installed or first used while BarTab runs is found without a restart (when the panel opens, on refresh, and every 10 minutes)
- Refresh button (⌘R) in the panel: reads new usage now instead of waiting for the file watcher
- Price GPT-6.3 Astra (same list price as GPT-6.2 Astra)

- Menu bar width is yours to choose: per-tool "show in menu bar", a one-number 今日合计 style, and a compact one-line option
- When macOS hides the menu bar item (no room, under the notch) or it is removed, BarTab shows a Dock icon that opens the panel, and says why once; it never moves itself or pushes other apps' items aside
- Weekly quotas show what is left (剩余 87%) and the bar shrinks as it is used; shorter windows still show used
- Menu bar: each tool shows its name above its number, tools separated by thin vertical lines
- Details window redesigned as a dashboard: KPI cards, cost trend chart (hourly for today, daily otherwise, hover for values), cost composition donut, ranked models and projects
- Details window (panel → 详情): per tool and period (today / this week / last 30 days / all), API-equivalent cost split into uncached input, cache writes, cache reads and output; breakdown by model and by project; how the cost is computed and what is not priced
- Codex: empty token_count events written after a context compaction are no longer stored as requests
- `make verify-cost` recomputes every stored cost from the raw logs

## [Unreleased]

## [0.1.0] - 未发布

### 新增
- 菜单栏：Antigravity、Codex、Claude Code 今日的 API 等价费用，用工具颜色区分；可改为今日输出或额度。
- 面板：每个工具今天 / 本周 / 累计的输出和 API 等价费用，近 30 天每日输出趋势，本周前三的模型和项目。
- 面板顶部系统监控：CPU、内存、GPU、网络速度、磁盘可用空间，只在面板打开时采样。
- Codex 周额度：从 Codex 本地日志读取的精确百分比和重置时间。
- 本地历史库：`~/Library/Application Support/BarTab/usage.sqlite`，工具自己清理日志后历史仍在。
- 官方 API 单价表（Anthropic / OpenAI / Google，2026-12-11 核对）。
- 设置：拖动调整工具顺序、隐藏工具、菜单栏显示内容、登录时启动。
- 低占用：FSEvents 事件驱动、增量读取，空闲时不轮询。
- 不修改其他软件：只读 Claude Code / Codex 日志；Antigravity 数据库用不可变模式或 APFS 克隆副本读取。
