<div align="center">

<img src="Resources/AppIcon-readme.png" width="128" alt="Pomodoro app icon">

# Pomodoro

**A calm, native macOS focus timer that works on your real tasks in Obsidian.**

[![CI](https://github.com/kvborkar100/pomodoro/actions/workflows/ci.yml/badge.svg)](https://github.com/kvborkar100/pomodoro/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-green.svg)](LICENSE)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-blue)
![Swift 6](https://img.shields.io/badge/Swift-6-orange)

[**Download the latest DMG**](https://github.com/kvborkar100/pomodoro/releases/latest) · [Obsidian integration](#obsidian-integration) · [Build from source](#build-from-source)

</div>

<!-- TODO: add a screenshot, e.g. docs/screenshot.png, and embed it here. -->

Pomodoro is a small SwiftUI menu bar app. It does the usual things well (focus and break
timers, history, a menu bar countdown) and adds one thing most timers don't: it reads the
tasks already in your **Obsidian vault**, counts pomodoros on them, and ticks them off when
you're done. A task can take as many sessions as it needs.

- 100% local. No account, no network access, no telemetry, no dependencies.
- Native Swift 6 / SwiftUI, universal binary (Apple Silicon and Intel), about 3 MB.

## Install

1. Download `Pomodoro-<version>.dmg` from the [latest release](https://github.com/kvborkar100/pomodoro/releases/latest).
2. Open it and drag **Pomodoro** to **Applications**.
3. Launch it. A timer icon appears in your menu bar; closing the window keeps it running there.

Requires **macOS 14 (Sonoma) or later**.

### First launch: Gatekeeper warning

Releases are currently **ad-hoc signed, not notarized by Apple** (notarization needs a paid
Apple Developer account). macOS will therefore say it can't verify the app. This is expected
for any unnotarized app. To open it once:

- **macOS 15 and later:** try to open the app, dismiss the warning, then go to
  **System Settings → Privacy & Security**, scroll to the message about Pomodoro, and click
  **Open Anyway**.
- **macOS 14:** right-click the app → **Open** → **Open**.
- **Or, from Terminal:** `xattr -dr com.apple.quarantine /Applications/Pomodoro.app`

You can verify your download against the `.sha256` file attached to each release:

```bash
shasum -a 256 -c Pomodoro-<version>.dmg.sha256
```

If you'd rather not trust a binary, [build it yourself](#build-from-source); it takes one command.

## Features

**Timer**
- Focus, short break and long break with a smooth progress ring that changes color per phase.
- Start / pause / stop / skip. The countdown is drift-free (driven by a monotonic clock), so
  pausing never loses time.
- Configurable durations, sessions before a long break, auto-start of the next interval,
  completion sound, notifications, and launch at login.
- Lives in the menu bar with an optional live countdown. Close the window and the timer keeps going.

**History**
- Stats for today, total sessions and total focused time.
- Switch between **By day** and **By task**. The task view merges every session spent on a
  task, with totals, and expands to show each session.

**Obsidian**
- Pick any open task from your vault, work on it across as many sessions as needed, and
  watch it fill an estimate ring. See [below](#obsidian-integration).

## Obsidian integration

Connect a vault in **Settings → Obsidian vault → Choose…**. Pomodoro scans your notes for
open tasks and keeps the list fresh as you edit in Obsidian. Obsidian does not need to be
running, and no plugin is required.

### What it understands

Plain Markdown tasks work as they are:

```markdown
- [ ] Write the design doc
```

If you use the [Obsidian Tasks](https://publish.obsidian.md/tasks/) plugin, the emoji
format is read too: due date `📅`, priority `🔺 ⏫ 🔼 🔽 ⏬`, and recurrence `🔁`.

```markdown
- [ ] Write the design doc 📅 2026-12-12 ⏫ 🍅 1/4
```

`🍅 done/estimate` is Pomodoro's own field. It's plain text on the task line, so you can read
and edit it in Obsidian as well.

### The workflow

1. **Pick a task** with the list button next to the timer's task field (searchable).
2. **Focus.** Each completed focus interval adds one `🍅` to that task.
3. **Set an estimate** with the `+ estimate` / `−` `+` control. A thin outer ring shows one
   segment per estimated pomodoro, and the current segment fills live as the timer runs.
4. **When a focus ends,** a notification shows the task and its new total, with **Mark task
   done** and **Switch task** buttons.
5. **Mark done** ticks the checkbox and stamps the completion date. It's available on the timer
   screen, in the menu bar and in the notification.

### Exactly what gets written

Pomodoro edits **one line** of one note per action, and nothing else:

| Action | Line before | Line after |
|---|---|---|
| First focus on a task | `- [ ] Write doc` | `- [ ] Write doc 🍅 1 ^pomo-a1b2c3` |
| More focus sessions | `… 🍅 1/4 ^pomo-a1b2c3` | `… 🍅 2/4 ^pomo-a1b2c3` |
| Mark done | `- [ ] Write doc 🍅 3/4 ^pomo-a1b2c3` | `- [x] Write doc 🍅 3/4 ✅ 2026-12-09 ^pomo-a1b2c3` |

The `^pomo-xxxxxx` suffix is a standard Obsidian block ID. It's added the first time Pomodoro
writes to a task, so the task is still found after you reorder or edit the note.

### Optional: daily-note session log

Turn on **Log sessions to daily note** to append a line per completed focus session under a
`## Pomodoro` heading in that day's note:

```markdown
## Pomodoro
- 🍅 14:05–14:30 · 25m · [[projects/launch|Write the design doc]]
```

The note's folder and date format come from your **Daily Notes** or **Periodic Notes**
settings. This is off by default. If today's note doesn't exist yet, nothing is created,
unless you also enable *Create the note if missing* (the new note is empty, so your template
won't be applied).

### Safety

Your notes are your data, so writes are deliberately conservative:

- **Fails closed.** If a task can't be found, or several identical tasks match, nothing is written
  and you see an error.
- **Single-line, atomic edits** that preserve the rest of the file, including frontmatter and
  line endings. The file is re-read just before saving; if it changed underneath (for example
  Obsidian saving at the same time), the write is retried once, then aborted.
- **Stays inside the vault.** Paths are validated against the vault root. `..`, absolute
  paths and symlinks that lead outside the vault are refused, and only `.md` files are touched.
- **Task text is treated as untrusted** when it is written back into a note.
- Hidden folders such as `.obsidian/` and `.trash/` are never scanned.

> **Back up first.** This tool edits your notes. Keep your vault in version control or have a
> backup, and try it on a copy of your vault before pointing it at the real one.

### Limitations

- Recurring tasks (`🔁`) are counted but never ticked off by Pomodoro: only the Tasks plugin
  can create the next occurrence correctly. Tick those in Obsidian.
- Only open `- [ ]` tasks are listed. Dataview inline fields like `[due:: …]` aren't parsed.
- If you use Obsidian Sync, iCloud or another sync tool, the conflict check is best-effort.
- Very large vaults are capped (files over 2 MB are skipped; at most 20,000 notes are scanned).

## Privacy

Pomodoro makes no network connections and collects nothing. Everything stays on your Mac:

| Data | Location |
|---|---|
| Session history | `~/Library/Application Support/Pomodoro/sessions.json` |
| Settings | `~/Library/Preferences/dev.pomodoro.app.plist` |
| Your vault | Only the folder you choose, only when you connect it |

Session history stores the task title and (for Obsidian tasks) the note path. Notification
banners show the task title, so on a shared or locked screen they're visible there too.

## Build from source

You need the Swift toolchain only (Xcode **or** the Command Line Tools, `xcode-select --install`).

```bash
git clone https://github.com/kvborkar100/pomodoro.git
cd pomodoro

./build_app.sh            # → build/Pomodoro.app (universal, release)
open build/Pomodoro.app

scripts/make_dmg.sh       # → build/Pomodoro-<version>.dmg + .sha256
swift run                 # or run straight from SwiftPM while developing
```

Handy options: `ARCHS=native ./build_app.sh` (faster, this machine's architecture only),
`VERSION=1.2.3 ./build_app.sh`, and `SIGN_IDENTITY="Developer ID Application: …"` for a
properly signed build.

### Tests

```bash
swift test      # requires a full Xcode install
```

The tests use Swift Testing, whose macro plugin ships with Xcode but not with the Command Line
Tools alone. CI runs them on every push.

## Project layout

```
Sources/Pomodoro/
  PomodoroApp.swift        App entry, menu bar extra
  AppModel.swift           App-lifetime wiring: timer ↔ history ↔ vault ↔ notifications
  TimerEngine.swift        @Observable countdown engine (Swift Concurrency)
  Notifications.swift      Local notifications + action routing
  Models/                  Session, SessionStore (JSON), Settings, task grouping
  Vault/
    TaskLine.swift         Pure parse/edit of one Markdown task line
    VaultIO.swift          Actor: scan the vault, conflict-checked single-line writes
    TaskStore.swift        Observable open-task list and write-back entry points
    VaultWatcher.swift     FSEvents watcher for live refresh
    DailyLog.swift         Daily-note path resolution and log formatting
    EstimateProgress.swift Pomodoro estimate ring logic
  Views/                   Timer, History, Settings, tab shell
Tests/PomodoroTests/       Swift Testing suites
scripts/                   Icon generator, DMG packaging, notarization
```

## Contributing

Issues and pull requests are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT](LICENSE) © 2026 kvborkar100
