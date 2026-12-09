# Changelog

All notable changes to this project are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
[Semantic Versioning](https://semver.org/).

## [Unreleased]

### Changed
- Renamed the app from Pomodoro to Pomolog: bundle `Pomolog.app`, bundle ID `dev.pomolog.app`,
  history in `~/Library/Application Support/Pomolog/`, env var `POMOLOG_DATA_DIR`. Settings and
  history from a 1.0.0 install are not carried over.

## [1.0.0] - 2026-12-09

### Added
- Focus, short-break and long-break timer with progress ring, start/pause/stop/skip, menu bar
  countdown, sound and notifications, and launch at login.
- Session history with stats, grouped by day or by task.
- Obsidian integration: scan open tasks (plain and Tasks-plugin syntax), pick a task, count
  pomodoros on it across sessions, set estimates with an outer progress ring, and mark tasks done.
- Live vault refresh via a file watcher.
- Post-focus notification with *Mark task done* and *Switch task* actions.
- Optional daily-note session log (respects Daily Notes / Periodic Notes settings).
- Universal (Apple Silicon + Intel) DMG packaging and a GitHub Actions release workflow.

[1.0.0]: https://github.com/kvborkar100/pomolog/releases/tag/v1.0.0
