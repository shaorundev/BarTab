# 版本号规则

**唯一来源：git tag。** 仓库根目录的 `VERSION` 文件写的是"下一个要发布的公开版本"。

| 场景 | 显示版本（面板左下角 / `BTDisplayVersion`） | 例子 |
|---|---|---|
| 日常开发构建（内部版） | `VERSION-dev.N+gSHA`，N = 距上一个 tag 的提交数 | `0.1.0-dev.23+a1b2c3d` |
| 有未提交改动 | 末尾加 `.dirty` | `0.1.0-dev.23+a1b2c3d.dirty` |
| 测试版 tag `v0.1.0-beta.1` | `0.1.0-beta.1`（GitHub 上标为 Pre-release） | |
| 正式版 tag `v0.1.0` | `0.1.0` | |

内部版本号和公开版本号一一对应：`0.1.0-dev.*` 都是在为 `0.1.0` 做准备，SemVer 规定它们排在 `0.1.0` 之前。

`Info.plist` 里：

- `CFBundleShortVersionString` = `X.Y.Z`（只有数字，系统要求）
- `CFBundleVersion` = `git rev-list --count HEAD`，只增不减
- `BTDisplayVersion` = 上表的完整版本号

## 发布流程

1. 把 `CHANGELOG.md`（英文）和 `CHANGELOG.zh-CN.md`（中文）的 `[Unreleased]` 内容移到 `## [X.Y.Z] - 日期`，两边内容保持一致；发版说明由 `scripts/release-notes.sh` 从两个文件生成。
2. 确认 `VERSION` 是 `X.Y.Z`，提交。
3. `git tag vX.Y.Z && git push origin vX.Y.Z`。GitHub Actions 会测试、打通用二进制、ad-hoc 签名、上传 zip 和 sha256；tag 和 `VERSION` 不一致会直接失败。
4. 发布后立刻把 `VERSION` 改成下一个计划版本（如 `0.2.0`）并提交，之后的开发构建就显示 `0.2.0-dev.N`。

## 路线图

| 版本 | 内容 |
|---|---|
| 0.1.0 | 三个工具的本地日志、本地历史库、菜单栏与面板、系统监控、Codex 周额度、官方单价表、详情窗口、设置 |
| 0.2.0 | 额度提醒通知、检查更新（GitHub Releases API，会是 BarTab 唯一的联网功能，默认关闭） |
| 0.3.0 | 按会话细分、导出 |
| 1.0.0 | 稳定版 |
