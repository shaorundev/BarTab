# BarTab

macOS 菜单栏工具，查看本机 **Antigravity**、**Codex**、**Claude Code** 的用量。

- 只显示精确数字：从各工具的本地日志读取，不估算
- 菜单栏：三个工具今天的 API 等价费用，用颜色区分；也可以只显示一个合计数字，或改成单行紧凑样式
- 面板：今天 / 本周 / 累计的输出和 API 等价费用，近 30 天趋势，本周主要模型和项目，Codex 周额度
- 详情窗口：按时间段看费用走势、费用组成、按模型和按项目的排行
- 顶部系统监控：CPU、内存、GPU、网络、磁盘（只在面板打开时采样）
- 只装了其中一两个工具也能用：没有记录的工具自动隐藏
- 本地历史库，工具清理日志后历史仍在
- 常驻低占用：事件驱动、增量读取，空闲时不轮询

菜单栏图标太多时，macOS 会隐藏放不下的图标。BarTab 被隐藏时会临时出现在 Dock 里，点它就能打开面板；在设置里换成更窄的样式就能回到菜单栏。

## 安装

需要 macOS 14 或更高版本。

**方式一：下载**

1. 在 [Releases](../../releases) 下载 `BarTab-x.y.z.zip`（Apple 芯片和 Intel 通用），解压后把 `BarTab.app` 拖进"应用程序"。
2. BarTab 没有 Apple 开发者证书签名，第一次打开会被 macOS 拦截，二选一：
   - 双击打开一次，看到提示后去"系统设置 → 隐私与安全性"，在页面下方点"仍要打开"；
   - 或者在终端运行 `xattr -dr com.apple.quarantine /Applications/BarTab.app`，之后正常打开。

**方式二：脚本**

```bash
curl -fsSL https://raw.githubusercontent.com/OWNER/bartab/main/install.sh | bash
```

**方式三：从源码构建**（只需 Command Line Tools）

```bash
make run
```

## 隐私

BarTab 只读取本机这些目录，不联网、不读登录凭证，**不修改其他软件的任何文件和设置**：

- Claude Code：`~/.claude/projects`、`~/.config/claude/projects`（设置了 `CLAUDE_CONFIG_DIR` 时读它下面的 `projects`）
- Codex：`~/.codex/sessions`、`~/.codex/archived_sessions`（设置了 `CODEX_HOME` 时读它下面的同名目录）
- Antigravity：`~/.gemini/antigravity/conversations`、`~/.gemini/antigravity-cli/conversations`

统计结果保存在 `~/Library/Application Support/BarTab/usage.sqlite`。读取方式和字段细节见 [docs/DATA-SOURCES.md](docs/DATA-SOURCES.md)。

## 开发

```bash
make test          # 单元测试
make integration   # 用本机真实日志跑一遍，打印汇总
make app           # build/BarTab.app（本机架构）
make universal     # Apple Silicon + Intel
make version       # 当前版本号
make verify-cost   # 用原始日志独立重算每条记录的费用，和本地库对比
make icon          # 从 Resources/AppIcon-artwork.png 重新生成 App 图标
```

开发辅助（都在 `BarTab.app/Contents/MacOS/BarTab` 后面加参数）：

- `--preview`：在普通窗口里显示面板
- `--snapshot out.png [--dark]`：渲染面板截图后退出；再加 `--window panel|settings|details [--tab N]` 用真实窗口渲染，`--details N --period week` 渲染详情页，`--menubar` 渲染所有菜单栏样式

版本规则见 [docs/VERSIONING.md](docs/VERSIONING.md)。

## 许可

MIT
