<div align="center">

**English** · [简体中文](README.zh-CN.md)

# BarTab

### A lightweight, safe and precise AI coding usage tracker for your Mac menu bar

See what **Antigravity**, **Codex** and **Claude Code** cost you today, at a glance.

<p>
<img src="https://img.shields.io/badge/macOS-14%2B-000000?style=flat-square&logo=apple&logoColor=white" alt="macOS 14+">
<img src="https://img.shields.io/badge/Apple%20Silicon%20%7C%20Intel-universal-555555?style=flat-square" alt="Universal">
<img src="https://img.shields.io/badge/Swift-6-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 6">
<img src="https://img.shields.io/badge/version-0.1.0-3B7BF0?style=flat-square" alt="0.1.0">
<img src="https://img.shields.io/badge/license-MIT-10A37F?style=flat-square" alt="MIT">
</p>

<img src="docs/assets/demo.webp" width="880" alt="BarTab demo">

</div>

<br>

<table>
<tr>
<td width="33%" valign="top">

### 🪶 Lightweight
Event-driven: reads a log only when it changes, and only the new part. About 0.4% CPU when idle; a few MB to install.

</td>
<td width="33%" valign="top">

### 🔒 Safe
Reads local logs only. No network, no login credentials, and never touches another app's files or settings.

</td>
<td width="33%" valign="top">

### 🎯 Precise
Every number comes from the tokens each tool records, priced request by request at official API rates.

</td>
</tr>
</table>

## ✨ Features

| | |
| :-- | :-- |
| 💵 **Menu bar at a glance** | Today's API-equivalent cost for each tool in its own color; or one total, or a compact single line |
| 📊 **Panel** | Output and cost for today, this week and all time, a 30-day trend, and this week's top models and projects |
| ⏳ **Quota** | Codex weekly quota left and when it resets |
| 🔍 **Details window** | Cost trend and rankings for today, this week, the last 30 days or all time |
| 🧩 **Cost breakdown** | Output, uncached input, cache writes and cache reads, with your cache hit rate |
| 🗂 **By model, by project** | See which model and which project the money went to |
| 🖥 **System status** | CPU, memory, GPU, network and disk at the top of the panel |
| 🗄 **Full history** | Records live in a local database, so history stays after a tool clears its logs |
| 🔄 **Auto-discovery** | Shows only the tools you have; ones you install later appear on their own |
| 🧭 **Never lost** | When the menu bar is full, BarTab shows up in the Dock; one click opens the panel |
| 🚀 **Launch at login** | One switch in Settings |
| 🌗 **Light & dark** | Follows your system appearance |

## 🧰 Supported tools

<table>
<tr>
<th>Antigravity</th>
<th>Codex</th>
<th>Claude Code</th>
</tr>
<tr>
<td valign="top">

`~/.gemini/antigravity`<br>
`~/.gemini/antigravity-cli`

</td>
<td valign="top">

`~/.codex/sessions`<br>
`~/.codex/archived_sessions`<br>
Honors `CODEX_HOME`

</td>
<td valign="top">

`~/.claude/projects`<br>
`~/.config/claude/projects`<br>
Honors `CLAUDE_CONFIG_DIR`

</td>
</tr>
</table>

Results are stored in `~/Library/Application Support/BarTab/usage.sqlite`. How each log is read: [docs/DATA-SOURCES.md](docs/DATA-SOURCES.md).

## 📦 Install

**⬇️ Download**: get `BarTab-x.y.z.zip` from [Releases](../../releases), unzip it, and drag `BarTab.app` into Applications.

On first launch, click "Open Anyway" in System Settings → Privacy & Security, or run:

```bash
xattr -dr com.apple.quarantine /Applications/BarTab.app
```

**⚡️ One-line script**

```bash
curl -fsSL https://raw.githubusercontent.com/OWNER/bartab/main/install.sh | bash
```

**🛠 Build from source** (Command Line Tools are enough)

```bash
make run
```

## 📝 Changelog

<table>
<tr>
<td>

#### `v0.1.0` &nbsp; First release &nbsp; <img src="https://img.shields.io/badge/-latest-10A37F?style=flat-square" alt="latest" align="center">

- 💵 **Menu bar**: today's cost per tool in four styles (cost, total, output, quota), each with a compact option
- 📊 **Panel**: a card per tool with output, cost, a 30-day trend, top models and projects; Codex weekly quota; system monitor; refresh with ⌘R
- 🔍 **Details window**: cost trend, cost breakdown, and rankings by model and project for four time ranges
- ⚙️ **Settings**: reorder tools, choose where each one shows, pick a menu bar style from a live preview, launch at login
- 🎯 **Pricing**: official API rates from Anthropic, OpenAI and Google, including long-context tiers (checked 2026-12-12)
- 🔒 **Privacy**: local logs only, read-only, no network

<sub>[Full changelog →](CHANGELOG.md)</sub>

</td>
</tr>
</table>

<details>
<summary><b>👩‍💻 Development</b></summary>

<br>

```bash
make test          # unit tests
make integration   # run against this Mac's real logs and print a summary
make verify-cost   # recompute every record's cost from the raw logs and compare
make app           # build/BarTab.app (this Mac's architecture)
make universal     # Apple Silicon + Intel
make demo          # record the README animation with made-up data (needs img2webp)
make icon          # regenerate the app icon
```

Debug flags (after `BarTab.app/Contents/MacOS/BarTab`):

- `--preview`: show the panel in a regular window
- `--snapshot out.png [--dark]`: save a screenshot and quit; add `--window panel|settings|details [--tab N]` to capture a real window
- `--demo`: run with made-up data

Versioning rules: [docs/VERSIONING.md](docs/VERSIONING.md).

</details>

## 📄 License

[MIT](LICENSE)
