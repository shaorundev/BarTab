# Changelog

**English** · [简体中文](CHANGELOG.zh-CN.md)

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow [SemVer](https://semver.org/).
Versioning rules: [docs/VERSIONING.md](docs/VERSIONING.md).

## [Unreleased]

## [0.1.2] - 2026-12-24

### Fixed
- Claude Code's cost was missing for Claude Opus 5.6, a new model that wasn't in the price table. Requests already stored get their cost the first time the new version runs.
- Antigravity's cost was missing for requests labeled "Gemini Hydrogen", whose model id carries an effort suffix.

### Added
- Prices for Claude Opus 5.6, Claude Sonnet 5.6, GPT-6.1 Terra, GPT-6 Luna and Gemini Helium (checked 2026-12-24).

## [0.1.1] - 2026-12-20

### Fixed
- Antigravity's cost was $0 since December 19: Antigravity started labeling Gemini 4 Neon as "Gemini Neon", which matched no price, so those requests weren't counted. When a label has no price, BarTab now prices the request by its model id, which didn't change. Requests already stored get the right name and cost the first time the new version runs.

## [0.1.0] - 2026-12-15

First public release.

### Menu bar
- Shows today's API-equivalent cost for Antigravity, Codex and Claude Code: the tool's name above, the amount below, one color per tool, separated by thin lines.
- Four styles: today's API equivalent, today's total (a single number), today's output, and quota; any style can be shown compactly on one line. Each tool can be shown in or left out of the menu bar.
- When the menu bar is full, or macOS hides BarTab, or it is dragged out of the menu bar, BarTab shows up in the Dock for the time being; one click opens the panel, and the first time it explains why. It never moves itself or pushes other apps' icons out.

### Panel
- A card per tool: output and API-equivalent cost for today, this week and all time; a 30-day daily output trend (hover to see a day's value); this week's top models and projects.
- Codex weekly quota: percentage left, a progress bar and the reset time, using the exact numbers from Codex's local logs.
- System monitor at the top: CPU, memory, GPU, network speed and free disk space, sampled only while the panel is open.
- Refresh button (or ⌘R while the panel is open): reads new records right away.
- Tools with no records on this Mac are hidden and appear once they have some; tools installed or first used while BarTab is running are found without a restart.

### Details window
- For each tool and time range (today, this week, the last 30 days, all time): the cost trend, the cost breakdown (uncached input, cache writes, cache reads, output), rankings by model and by project, and how the numbers are calculated.

### Settings
- Tools: drag to reorder, and choose separately whether each shows in the panel and in the menu bar.
- Menu bar: pick a style from a live preview that shows how wide each style is.
- General: launch at login. About: version, and when and where the prices were checked.

### How numbers are calculated
- Exact numbers only, no estimates: the tokens of every request are read from each tool's local logs.
- API-equivalent cost uses the standard API prices published by Anthropic, OpenAI and Google (checked 2026-12-12), including long-context tiers and prices that change by date; models without a public price are not counted.
- "This week" is the calendar week, starting Monday 00:00.
- Local history database `~/Library/Application Support/BarTab/usage.sqlite`: history stays after a tool cleans up its old logs.

### Security and privacy
- Reads only this Mac's logs; no network, and no login credentials are read.
- Never changes another app's files or settings: Claude Code and Codex logs are only read; Antigravity's database is opened in immutable mode, and while it is being written BarTab reads an APFS clone instead.
- Light on resources: reads only when a file changes, and only the new part; no polling when idle.
