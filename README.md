# QuotaRing

A small macOS menu bar app that shows how much of your AI coding limits you have used.
Three rings per tool: **5h**, **24h** and **Weekly**.

- **Dock icon**: opens the main window with full details and settings.
- **Menu bar %**: click for a quick panel. Closing the window keeps it running here.
- **Open at login**: toggle in the settings.

| Tool | Where the numbers come from |
|---|---|
| **Claude Code** | Token counts in `~/.claude/projects/**/*.jsonl`. Anthropic does not publish exact limits, so percentages are estimates against the budgets in `config.json`. |
| **Codex** | The `rate_limits` values Codex writes to `~/.codex/sessions/**/rollout-*.jsonl`. These are the real percentages and reset times. |
| **Antigravity** | Placeholder. No local usage source is wired up yet. |

Everything is read locally. Nothing is sent anywhere and no API keys are needed.

## Build and run

Requires macOS 14+ and Xcode command line tools.

```bash
./scripts/build-app.sh
open dist/QuotaRing.app
```

To run the self-check: `./.build/release/QuotaRing --selftest`

## Config

On first launch QuotaRing writes `~/Library/Application Support/QuotaRing/config.json`:

```json
{
  "claude24h" : 20000000,
  "claude5h" : 5000000,
  "claude7d" : 50000000
}
```

Change these numbers to match your plan. The rings update within a minute.

## Design

- SwiftUI and AppKit only. No Electron, no web view, no background daemon.
- Reads small local files once a minute.
- Animated rings spring to new values. A ring turns red at 90% or more.
- Usage alerts: a macOS notification when a limit crosses your chosen levels (default 70% and 90%), set from the gear icon. Each level fires once and re-arms after usage drops 5 points.

## Roadmap

- Antigravity usage reader
- Launch at login

## License

MIT
