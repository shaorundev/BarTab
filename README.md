# UsageBar

macOS 菜单栏工具，查看本机 **Antigravity**、**Codex**、**Claude Code** 的用量。

- 只显示精确数字：从各工具的本地日志读取，不估算
- 菜单栏：三个工具今日的 API 等价费用，用颜色区分
- 面板：今天 / 本周 / 累计的输出和 API 等价费用，近 30 天趋势，本周主要模型和项目，Codex 周额度
- 顶部系统监控：CPU、内存、GPU、网络、磁盘（只在面板打开时采样）
- 本地历史库，工具清理日志后历史仍在
- 常驻低占用：事件驱动、增量读取，空闲 CPU 为 0

## 安装

需要 macOS 14 或更高版本。

**方式一：下载**

1. 在 [Releases](../../releases) 下载 `UsageBar-x.y.z.zip`，解压后把 `UsageBar.app` 拖进"应用程序"。
2. 应用没有 Apple 开发者证书签名，第一次打开会被拦截：
   - 右键 `UsageBar.app` → 打开 → 打开；或者在"系统设置 → 隐私与安全性"里点"仍要打开"；
   - 或者在终端运行 `xattr -dr com.apple.quarantine /Applications/UsageBar.app`。

**方式二：脚本**

```bash
curl -fsSL https://raw.githubusercontent.com/OWNER/usagebar/main/install.sh | bash
```

**方式三：从源码构建**（只需 Command Line Tools）

```bash
make run
```

## 隐私

UsageBar 只读取本机这些目录，不联网、不读登录凭证，**不修改其他软件的任何文件和设置**：

- `~/.claude/projects`
- `~/.codex/sessions`、`~/.codex/archived_sessions`
- `~/.gemini/antigravity*/conversations`

统计结果保存在 `~/Library/Application Support/UsageBar/usage.sqlite`。读取方式和字段细节见 [docs/DATA-SOURCES.md](docs/DATA-SOURCES.md)。

## 开发

```bash
make test          # 单元测试
make integration   # 用本机真实日志跑一遍，打印汇总
make app           # build/UsageBar.app（本机架构）
make universal     # Apple Silicon + Intel
make version       # 当前版本号
```

开发辅助：`UsageBar.app/Contents/MacOS/UsageBar --preview` 在普通窗口里显示面板；`--snapshot out.png [--dark]` 渲染面板截图后退出。

版本规则见 [docs/VERSIONING.md](docs/VERSIONING.md)。

## 许可

MIT
