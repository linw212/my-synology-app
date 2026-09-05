# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

Flutter cross-platform app for Synology NAS management. Integrates Synology APIs (File Station, Download Station, System Info) into a unified experience. Currently web-first; mobile platform dirs not yet scaffolded.

Design style: "飞牛风格" — clean, minimal, whitespace-heavy, clear information hierarchy.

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

Copy `.env.example` to `.env` and fill in NAS credentials (DSM_DOMAIN, DSM_USER, DSM_PWD). The `.env` file is loaded by `flutter_dotenv` at startup.

**Important**: If password contains special characters (especially `#`), wrap the value in quotes:
```
DSM_PWD="your_password_with_special_chars#"
```
The `#` character is treated as a comment in .env files and will truncate your password.

## Architecture

```
UI Pages (features/)  →  BLoC (core/*/bloc/)  →  Repository (core/*/repositories/)  →  SynologyApi (core/api/)
```

**State management**: flutter_bloc. BLoC events, states, and logic are co-located in a single file per bloc (e.g. `auth_bloc.dart` contains `AuthBloc`, `AuthEvent`, `AuthState`). Empty stub files like `auth_event.dart` exist but contain no code.

**Dependency injection**: `get_it` is declared in `core/di/injection.dart` but unused at runtime. `main.dart` manually constructs all dependencies and passes them via `MultiBlocProvider`.

**Navigation**: `IndexedStack` + `NavigationBar` (Material 3) in `main.dart:MainShell` — 5 tabs (Dashboard, Files, Gallery, Downloads, Settings). `go_router` is a dependency but not wired into the active navigation. `AppRouter.generateRoute` handles named routes only for the `/performance` page.

**API layer**: `SynologyApi` is a monolithic class (~900 lines) wrapping all Synology endpoints. On web (`kIsWeb`), all requests route through the CORS proxy at `http://<hostname>:3001/?url=<encoded-url>`. On mobile, calls go direct. Server URL normalization handles QuickConnect IDs, IPs, domains, and port inference (HTTPS→5001, HTTP→5000).

**Session management**: SID-based auth with auto-refresh on error code 119 (expired SID). BLoC listeners in `main.dart` catch SID expiration from `SystemBloc`/`FileBloc` and dispatch `AuthRefreshSession` to `AuthBloc`.

**Theme system**: Custom design tokens in `app/themes/` — `SynoColors`, `SynoTypography`, `SynoTheme` (spacing, radii, shadows). Both light and dark `ColorScheme` variants. Theme mode persisted to `SharedPreferences` via `ThemeBloc`.

## Key Gotchas

- **CORS proxy required for web dev**: Must run `node proxy.js` on port 3001 before `flutter run -d chrome`. Proxy logs to `/tmp/synology_proxy.log`.
- **CORS proxy uses WHATWG URL API**: The proxy uses `new URL()` instead of `url.parse()` to correctly handle special characters like `#` in URLs.
- **Passwords**: Encrypted with base64Url + `ENC:` prefix on web; `flutter_secure_storage` native encryption on mobile.
- **SID expiration**: Error code 119 from any API call triggers automatic silent re-login. New BLoCs that call the API should listen for this and dispatch `AuthRefreshSession`.
- **Login history**: Stored as JSON string list in `SharedPreferences`, max 10 entries. Passwords encrypted before storage.

## Commit Convention

Format: `<type>(<scope>): <subject>` — commit messages in Chinese.

Types: `feat`, `fix`, `refactor`, `docs`, `style`, `test`, `chore`
Scopes: `auth`, `files`, `gallery`, `downloads`, `dashboard`, `api`, `config`

Example: `feat(files): 实现文件搜索功能`

## Current Status

- Implemented: Auth (53%), Dashboard (88%), Settings (40%), Files (50%)
- **Downloads**: Basic functionality (task list, create download, speed stats)
- **System Monitoring**: Full implementation (CPU, memory, network, temperature, storage)
- Pending UI: Gallery (placeholder only)
- **Tested**: Login, Dashboard, Files, Downloads, System Monitor, Settings pages working correctly (2026-06-29)
