<div align="center">

<img src="docs/assets/icon.png" width="128" alt="BarTab icon">

# BarTab

**Lightweight. Safe. Precise.**

把 Antigravity、Codex、Claude Code 的用量放进 macOS 菜单栏。<br>
轻量常驻 · 只读本地 · 精确到每一条记录

macOS 14+ · Apple 芯片 / Intel · MIT

<br>

<img src="docs/assets/demo.png" width="860" alt="点击菜单栏打开面板，再打开详情窗口">

<sub>演示使用虚构的项目和数据</sub>

</div>

<br>

## 三个原则

| 🪶 轻量 | 🔒 安全 | 🎯 精确 |
| :-- | :-- | :-- |
| 事件驱动，日志有变化才读，只读新增的部分；空闲时 CPU 约 0.4%，不轮询 | 只读本地日志：不联网、不读登录凭证，**从不修改其他软件的文件和设置** | 每个数字都来自工具自己记下的 token 数，按官方单价逐条计算，不估算 |

## 能看到什么

**菜单栏**：三个工具今天的 API 等价费用，用各自的颜色区分。也可以只显示一个合计，或换成单行紧凑样式。

**面板**：点一下菜单栏就打开。
- 今天、本周、累计的输出 token 和 API 等价费用
- 近 30 天每日输出趋势
- 本周用得最多的模型和项目
- Codex 周额度和重置时间
- 顶部是 CPU、内存、GPU、网络、磁盘，只在面板打开时采样

**详情窗口**：按今天、本周、近 30 天、累计查看。
- 费用走势
- 费用组成：输出、未缓存输入、缓存写入、缓存读取各花了多少
- 按模型、按项目排行

## 支持的工具

| | 工具 | 读取的本地记录 |
| :-: | :-- | :-- |
| 🔵 | **Antigravity** | `~/.gemini/antigravity/conversations` |
| 🟢 | **Codex** | `~/.codex/sessions`、`~/.codex/archived_sessions` |
| 🟠 | **Claude Code** | `~/.claude/projects`、`~/.config/claude/projects` |

只装了其中一两个也能用：没有记录的工具会自动隐藏，之后装上会自动出现。设置了 `CLAUDE_CONFIG_DIR` 或 `CODEX_HOME` 时读取对应目录。统计结果存在 BarTab 自己的数据库里，工具清理了日志，历史也还在。

## 安装

需要 macOS 14 或更高版本。

**下载**

1. 在 [Releases](../../releases) 下载 `BarTab-x.y.z.zip`（Apple 芯片和 Intel 通用），解压后把 `BarTab.app` 拖进"应用程序"。
2. BarTab 暂时没有 Apple 开发者签名，第一次打开会被 macOS 拦截。二选一：
   - 双击打开一次，再去"系统设置 → 隐私与安全性"，在页面下方点"仍要打开"
   - 或者在终端运行：

     ```bash
     xattr -dr com.apple.quarantine /Applications/BarTab.app
     ```

**脚本**

```bash
curl -fsSL https://raw.githubusercontent.com/OWNER/bartab/main/install.sh | bash
```

**从源码构建**（只需 Command Line Tools）

```bash
make run
```

> 菜单栏图标太多时，macOS 会隐藏放不下的图标。BarTab 被挤掉时会临时出现在 Dock 里，点它就能打开面板；在设置里换成更窄的样式，就能回到菜单栏。

## 版本进度

| 版本 | 状态 | 内容 |
| :-- | :-- | :-- |
| **0.1.0** | ✅ 首个版本 | 菜单栏、面板、详情窗口、设置；三个工具；本地历史库 |
| 0.2.0 | 🚧 计划中 | 额度提醒；检查更新（默认关闭，是唯一会联网的功能） |
| 0.3.0 | 🗓 计划中 | 按会话查看；导出 CSV |
| 1.0.0 | 🗓 计划中 | 稳定版 |

每个版本的改动见 [CHANGELOG](CHANGELOG.md)，版本规则见 [docs/VERSIONING.md](docs/VERSIONING.md)。

## 隐私

BarTab 只读取上表列出的目录，不联网，不读 `~/.codex/auth.json`、钥匙串等登录凭证，**不写入、不修改其他软件的任何文件和设置**。Antigravity 的数据库以只读方式打开。

BarTab 只写自己的数据库：`~/Library/Application Support/BarTab/usage.sqlite`。读取方式和字段细节见 [docs/DATA-SOURCES.md](docs/DATA-SOURCES.md)。

## 开发

```bash
make test          # 单元测试
make integration   # 用本机真实日志跑一遍，打印汇总
make verify-cost   # 用原始日志独立重算每条记录的费用，和本地库对比
make app           # build/BarTab.app（本机架构）
make universal     # Apple 芯片 + Intel
make demo          # 用虚构数据重新录制 README 演示动画
make icon          # 从 Resources/AppIcon-artwork.png 重新生成图标
```

调试参数（加在 `BarTab.app/Contents/MacOS/BarTab` 后面）：

- `--preview`：在普通窗口里显示面板
- `--snapshot out.png [--dark]`：截图后退出。再加 `--window panel|settings|details [--tab N]` 用真实窗口截图，`--details N --period week` 截详情页，`--menubar` 截所有菜单栏样式
- `--demo`：使用虚构数据，不读取本机任何记录，也不读写设置

## 许可

[MIT](LICENSE)
