# AGENTS.md - My Synology NAS

## Project Overview

Flutter cross-platform app for Synology NAS management. Integrates multiple Synology official APIs (File Station, Download Station, System Info, Photos) into a single unified experience.

**Design style**: Apple-inspired Liquid Glass. Use the shared Flutter glass widgets and support light and dark themes.

## Architecture

```
lib/
├── core/                    # Core business logic
│   ├── api/                # API clients (synology_api.dart, json_transformer.dart)
│   ├── auth/               # Authentication (bloc, repositories, models)
│   ├── file/               # File management (bloc, repositories, models)
│   ├── music/              # Audio Station discovery, library and foreground playback
│   ├── packages/           # Installed packages, control and status verification
│   ├── system/             # System monitoring (bloc, repositories, models)
│   ├── theme/              # Theme management (bloc)
│   ├── crypto/             # Password encryption service
│   ├── gallery/            # Photos and media playback
│   ├── downloads/          # Download Station
│   └── settings/           # Preferences and notifications
├── features/               # UI pages
│   ├── auth/               # Login, login history
│   ├── dashboard/          # Home dashboard
│   ├── files/              # File manager
│   ├── gallery/            # Photo gallery
│   ├── downloads/          # Download manager
│   ├── music/              # Music library, queue and mini player
│   ├── packages/           # Package management under Settings
│   ├── performance/        # System monitor
│   └── settings/           # Settings/Profile
├── shared/                 # Reusable widgets (syno_card, syno_loading, etc.)
└── app/                    # App shell, router, themes
```

**Pattern**: BLoC for state management. Each feature has: bloc → repository → API layer.

## Development Commands

```bash
# Run app
flutter run -d chrome          # Web (requires proxy.js for CORS)
flutter run                    # Default device

# Web development (CORS workaround)
node proxy.js                  # Start proxy on port 3001
# Then in app: API requests go through http://localhost:3001/?url=<target>

# Analysis & Testing
flutter analyze
flutter test
```

## Environment Setup

1. For optional debug autofill, copy `.env.example` to `.env`
2. Fill in your NAS credentials:
   ```
   DSM_DOMAIN=your-nas.synology.me
   DSM_USER=your-username
   DSM_PWD=your-password
   ```
3. Run `flutter run -d chrome --dart-define-from-file=.env` for local debugging only. Keep credentials out of release builds.

## Key Dependencies

- **flutter_bloc**: State management (8.x)
- **Navigation**: AppRouter, Navigator and IndexedStack
- **dio**: HTTP client (5.x)
- **flutter_secure_storage**: Secure credential storage
- **shared_preferences**: Local storage

## Commit Convention

Format: `<type>(<scope>): <subject>` (Chinese messages)

Types: `feat`, `fix`, `refactor`, `docs`, `style`, `test`, `chore`

Scopes: `auth`, `files`, `gallery`, `downloads`, `dashboard`, `api`, `config`

Examples:
- `feat(files): 实现文件搜索功能`
- `fix(auth): 修复 SID 过期后无法自动重登录`

## CORS Proxy (Web)

Web platform requires `proxy.js` running to bypass CORS:
- Server: `node proxy.js` on port 3001
- Usage: `http://localhost:3001/?url=<synology-api-url>`
- Logs to `/tmp/synology_proxy.log`

## Design Documentation

- [Documentation index](docs/README.md) and [changes by app version](CHANGELOG.md)

- **功能清单**: `docs/设计文档/功能清单与开发进度.md` (112 tracked features)
- **认证系统**: `docs/设计文档/模块设计/认证系统设计文档.md`
- **文件管理**: `docs/设计文档/模块设计/文件管理详细设计文档.md`
- **API 文档**: `docs/API文档/` (Synology File Station, Download Station, Video Station)

## Gotchas

- Startup and resume validate existing sessions first without sending a password. On explicit DSM session expiration (106/107/119), startup, resume, and AuthRefreshSession silently retry with a matching remembered login and trusted device. Transient network errors preserve the saved session.
- Remembered credentials and sessions use flutter_secure_storage. The `ENC:` prefix is for legacy migration only.
- Web platform: all API calls must go through proxy.js
- `pubspec.lock` is gitignored (standard Flutter practice)

## Current Status

See `docs/设计文档/功能清单与开发进度.md` for the per-feature implementation status, platform restrictions, and real-NAS validation boundaries.
