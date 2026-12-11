# 数据来源

## 安全原则

UsageBar **绝不修改其他软件**：

- 不写入、不创建、不删除 Claude Code、Codex、Antigravity 目录里的任何文件，也不改它们的配置。
- 只写自己的目录：`~/Library/Application Support/UsageBar`（统计库）和系统临时目录里的 `UsageBar-read-*`（读取副本，用完即删）。
- 不联网，不读取任何登录凭证。（以后加"检查更新"时只访问 GitHub Releases API，会单独说明。）

做不到这一点的数据就不显示。例如 Claude Code 的 5 小时 / 7 天额度只提供给状态栏命令，拿到它必须改 Claude Code 的设置，所以 UsageBar 不显示 Claude Code 额度。

## Claude Code

- 文件：`$CLAUDE_CONFIG_DIR/projects`、`~/.claude/projects`、`~/.config/claude/projects` 下的 `*.jsonl`
- 每条 `type == "assistant"` 的行带 `message.usage`：`input_tokens`、`cache_creation.ephemeral_5m_input_tokens` / `ephemeral_1h_input_tokens`、`cache_read_input_tokens`、`output_tokens`
- 去重键：`message.id|requestId`（流式会写多行，保留输出最大的一行）；跳过 `<synthetic>` 模型
- Claude Code 默认 30 天后删除日志，UsageBar 的本地库会保留历史
- 额度：不显示（见上面的安全原则）

## Codex

- 文件：`$CODEX_HOME/sessions/YYYY/MM/DD/rollout-*.jsonl` 和 `archived_sessions`
- `session_meta` → 会话 id、cwd；`turn_context` → 模型、cwd
- `event_msg` / `token_count` → `info.last_token_usage`（`input_tokens` 含 `cached_input_tokens`；`output_tokens` 含 reasoning）
- 累计 `total_token_usage.total_tokens` 和上一条相同的事件是重复上报，跳过
- `rate_limits.primary`：`used_percent`、`window_minutes`（10080 = 周）、`resets_at` → 周额度

## Antigravity

- 文件：`~/.gemini/antigravity/conversations/*.db`、`~/.gemini/antigravity-cli/conversations/*.db`（每个对话一个 SQLite）
- 表 `gen_metadata.data`（protobuf），字段 1 是一次模型请求：
  - `1.4` 用量：`2` 未缓存输入、`5` 缓存输入、`3` 输出（= `9` 可见 + `10` thinking）
  - `1.19` 模型 id，`1.21` 显示名（如 `Gemini 4 Neon (XHigh)`）
  - `1.20` 键值对，其中 `last_step_index` 指向产生它的步骤
- 顶层字段 `2`：这次请求产生的步骤序号（packed）。子代理对话没有 `last_step_index`，用它代替
- 时间：`steps.metadata` 字段 `1.1`（Unix 秒）
- 项目：`trajectory_metadata_blob` 里的 `file://` 路径
- 读取方式：普通的只读 SQLite 连接也会在缺文件时创建 `-wal`/`-shm`、在 `-shm` 里写读锁标记，所以不用它：
  - `-wal` 为空或不存在：数据全在主文件里，用 `immutable=1` 打开（SQLite 不加锁、不建文件）
  - `-wal` 有数据（Antigravity 正在写）：把数据库和 `-wal` 用 APFS 克隆复制到 UsageBar 的临时目录，读副本，读完删除
- 没有精确额度：额度只存在 language server 内存里，需要 CSRF token，不读取

## 费用

`Sources/UsageCore/PricingData.swift`，每个模型标注来源和生效日期。费用 = 未缓存输入 × 输入价 + 缓存写入 × 写入价 + 缓存读取 × 读取价 + 输出 × 输出价；长上下文分档按官网阈值。单价表版本变化时自动重算全部历史。
