# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

Flutter cross-platform app for Synology NAS management. Integrates Synology APIs (File Station, Download Station, System Info) into a unified experience. Web and Android targets are present.

The app uses Apple-inspired Liquid Glass with light and dark themes. See [UI guidelines](docs/设计文档/设计文档总览.md).

## Commands

```bash
# Run (web — primary target, requires CORS proxy)
node proxy.js &                 # Start CORS proxy on port 3001 first
flutter run -d chrome

# Analysis & tests
flutter analyze
flutter test

# Single test file
flutter test test/widget_test.dart
```

## Environment Setup

Optional local autofill uses `flutter run -d chrome --dart-define-from-file=.env`. See README.md for test credentials and opt-in NAS integration tests. Keep credentials out of release builds.

## Architecture

```
UI Pages (features/)  →  BLoC (core/*/bloc/)  →  Repository (core/*/repositories/)  →  SynologyApi (core/api/)
```

The authenticated subtree in `lib/main.dart` owns session-scoped BLoCs and uses IndexedStack and GlassDock for the five tabs. AppRouter resolves entry paths. Navigator opens secondary pages.

The Dio client is configured in `lib/core/api/json_transformer.dart`. SynologyApi composes auth, system, file and download mixins. SynologyPhotosApi handles Photos. Web uses a local proxy. Android connects directly to DSM.

For version history and test scope see [CHANGELOG.md](CHANGELOG.md) and [README.md](README.md).

## Key Gotchas

- **CORS proxy required for web dev**: Must run `node proxy.js` on port 3001 before `flutter run -d chrome`. Proxy logs to `/tmp/synology_proxy.log`.
- **CORS proxy uses WHATWG URL API**: The proxy uses `new URL()` instead of `url.parse()` to correctly handle special characters like `#` in URLs.
- **Passwords**: Remembered credentials and sessions use `flutter_secure_storage`. Legacy `ENC:` values are decoded during migration.
- Startup and resume verify the existing SID without sending a password. During use, AuthRefreshSession can retry with a matching remembered login.
- **Login history**: Up to 10 entries in secure storage. Unchecking remember password removes the matching entry on successful login.

## Commit Convention

Format: `<type>(<scope>): <subject>` — commit messages in Chinese.

Types: `feat`, `fix`, `refactor`, `docs`, `style`, `test`, `chore`
Scopes: `auth`, `files`, `gallery`, `downloads`, `dashboard`, `api`, `config`

Example: `feat(files): 实现文件搜索功能`

## Current Status

See `docs/设计文档/功能清单与开发进度.md` for the per-feature implementation status, platform restrictions, and real-NAS validation boundaries.
