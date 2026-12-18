# Changelog

[简体中文](CHANGELOG.zh.md)

Write each version in English and Chinese in the same commit. Use `## [version]` for a build under review. After it reaches the App Store, add ` - YYYY-MM-DD` to both headings. See [the release guide](docs/RELEASE.md).

## [1.0.2] - 2026-12-17

### Added

- Connect a model provider in Settings › AI assistant to ask questions alongside the terminal. The assistant can inspect terminal output, read files and run commands. You choose which actions need confirmation.
- Track CPU, memory, storage, network traffic and load for Linux hosts on the Status screen. Tap a card for details. No server agent is required.
- Try a connection before saving a host and see why it failed if the server could not be reached or authentication failed.
- Set up sync on a new device by scanning a QR code or pasting a setup code from another device, then entering your sync password.

## [1.0.1] - 2026-11-23

- Published the iOS source code and automated builds with GitHub Actions.

## [1.0] - 2026-11-09

- The first release for iPhone and iPad includes SSH terminals, host management, SFTP transfers and cloud sync.
