# Contributing

Thanks for helping out. This is a small, dependency-free SwiftUI app, and I'd like to keep it that way.

## Getting started

```bash
git clone https://github.com/kvborkar100/pomodoro.git
cd pomodoro
swift run                      # run from SwiftPM
ARCHS=native ./build_app.sh    # build a local .app quickly
```

You need the Swift 6 toolchain (Xcode or Command Line Tools) and macOS 14+.
`swift test` needs a full Xcode install; the Command Line Tools don't include the Swift Testing
macro plugin. CI runs the suite on every pull request.

## Guidelines

- **No third-party dependencies** unless there's a compelling reason. Discuss it in an issue first.
- **Keep logic out of views.** Parsing, grouping and formatting live in small pure types
  (`TaskLine`, `TaskGrouping`, `EstimateProgress`, `DailyLog`) so they're easy to test. Add tests
  alongside any change to them.
- **The vault code edits people's notes.** Changes under `Sources/Pomodoro/Vault/` need extra care:
  - fail closed: if anything is ambiguous, write nothing and surface an error;
  - validate every path with `VaultPaths.resolve` before touching the filesystem;
  - edit the minimum (one line, or one appended line) and keep writes atomic;
  - treat task text and file contents as untrusted input.
  Please test such changes against a scratch vault, never a real one.
- Match the surrounding style. Swift 6 language mode, strict concurrency, `@Observable` / `@MainActor`
  for UI state.
- Keep pull requests focused: one change, with a short description of what and why.

## Reporting bugs

Open an issue with your macOS version, what you expected, and what happened. For vault problems,
include the task line (with private text redacted) and, if possible, the line after.
Please don't paste private notes.

## Releasing (maintainers)

1. Update `VERSION` and `CHANGELOG.md`, and commit.
2. Tag and push: `git tag v1.2.3 && git push origin v1.2.3`.
3. The **Release** workflow builds a universal DMG, attaches it and its checksum to a GitHub Release.

By default the DMG is ad-hoc signed. For a Gatekeeper-friendly release, add these repository
secrets (requires a paid Apple Developer account) and the workflow signs and notarizes automatically:

| Secret | Value |
|---|---|
| `MACOS_CERT_P12` | Base64 of your *Developer ID Application* certificate (`.p12`) |
| `MACOS_CERT_PASSWORD` | Password of that `.p12` |
| `MACOS_SIGN_IDENTITY` | e.g. `Developer ID Application: Your Name (TEAMID)` |
| `APPLE_ID` | Apple ID email used for notarization |
| `APPLE_TEAM_ID` | Your 10-character team ID |
| `APPLE_APP_PASSWORD` | An app-specific password for that Apple ID |

You can build and package locally with `./build_app.sh && scripts/make_dmg.sh`.
