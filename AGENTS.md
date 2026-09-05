# AGENTS.md - My Synology NAS

## Project Overview

Flutter cross-platform app for Synology NAS management. Integrates multiple Synology official APIs (File Station, Download Station, System Info, Photos) into a single unified experience.

**Design style**: "飞牛风格" (clean, minimal, lots of whitespace, clear information hierarchy)

## Architecture

```
lib/
├── core/                    # Core business logic
│   ├── api/                # API clients (synology_api.dart, dio_client.dart)
│   ├── auth/               # Authentication (bloc, repositories, models)
│   ├── file/               # File management (bloc, repositories, models)
│   ├── system/             # System monitoring (bloc, repositories, models)
│   ├── theme/              # Theme management (bloc)
│   ├── crypto/             # Password encryption service
│   └── di/                 # Dependency injection
├── features/               # UI pages
│   ├── auth/               # Login, login history
│   ├── dashboard/          # Home dashboard
│   ├── files/              # File manager
│   ├── gallery/            # Photo gallery
│   ├── downloads/          # Download manager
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

1. Copy `.env.example` to `.env`
2. Fill in your NAS credentials:
   ```
   DSM_DOMAIN=your-nas.synology.me
   DSM_USER=your-username
   DSM_PWD=your-password
   ```
3. `.env` is loaded via `flutter_dotenv` at app startup

## Key Dependencies

- **flutter_bloc**: State management (8.x)
- **go_router**: Routing (12.x)
- **dio**: HTTP client (5.x)
- **flutter_dotenv**: Environment variables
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

- **功能清单**: `docs/设计文档/功能清单与开发进度.md` (102 features, 19% complete)
- **认证系统**: `docs/设计文档/模块设计/认证系统设计文档.md`
- **文件管理**: `docs/设计文档/模块设计/文件管理详细设计文档.md`
- **API 文档**: `docs/API文档/` (Synology File Station, Download Station, Video Station)

## Gotchas

- SID (session ID) expires - app implements auto-refresh via `AuthRefreshSession` event
- Passwords stored with base64 obfuscation + `ENC:` prefix + flutter_secure_storage
- Web platform: all API calls must go through proxy.js
- `pubspec.lock` is gitignored (standard Flutter practice)

## Current Status

- **Implemented**: Auth system (53%), Dashboard (88%), Settings (40%)
- **In progress**: File management backend APIs
- **Pending**: Gallery, Download manager, System monitor (UI)
