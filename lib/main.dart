import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

import 'app/routes/app_router.dart';
import 'core/api/synology_api.dart';
import 'core/api/json_transformer.dart';
import 'core/utils/safe_log.dart';
import 'core/api/synology_photos_api.dart';
import 'core/auth/repositories/auth_repository.dart';
import 'core/auth/bloc/auth_bloc.dart';
import 'core/system/bloc/system_bloc.dart';
import 'core/system/repositories/system_repository.dart';
import 'core/file/bloc/file_bloc.dart';
import 'core/file/repositories/file_repository.dart';
import 'core/gallery/bloc/gallery_bloc.dart';
import 'core/gallery/repositories/gallery_repository.dart';
import 'core/downloads/bloc/download_bloc.dart';
import 'core/theme/bloc/theme_bloc.dart';
import 'core/crypto/crypto_service.dart';
import 'features/dashboard/pages/dashboard_page.dart';
import 'features/files/pages/files_page.dart';
import 'features/gallery/pages/gallery_page.dart';
import 'features/downloads/pages/downloads_page.dart';
import 'features/settings/pages/settings_page.dart';
import 'features/auth/pages/login_page.dart';

/// 是否强制启用 Web 语义树（无障碍树）。
///
/// 默认关闭，不影响生产包体积与渲染性能。
/// 开启方式：flutter build web --dart-define=WEB_SEMANTICS=true
const bool kEnableWebSemantics =
    bool.fromEnvironment('WEB_SEMANTICS', defaultValue: false);

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 仅在自动化验证构建中启用语义树（详见 kEnableWebSemantics 注释）
  if (kIsWeb && kEnableWebSemantics) {
    SemanticsBinding.instance.ensureSemantics();
  }

  // 仅在调试模式下安全加载 .env，避免缺失 .env 文件时启动崩溃或生产环境误加载调试凭据
  if (kDebugMode) {
    try {
      await dotenv.load(fileName: '.env');
    } catch (e) {
      SafeLog.debug('[Main] 未找到 .env 文件，跳过调试环境变量加载: $e');
    }
  }

  // 初始化加密服务
  await CryptoService.init();

  final prefs = await SharedPreferences.getInstance();
  final dio = createApiDio();
  final api = SynologyApi(dio);
  final photosApi = SynologyPhotosApi(dio);
  final authRepo = AuthRepository(api, prefs);

  runApp(SynologyApp(
    prefs: prefs,
    authRepo: authRepo,
    api: api,
    photosApi: photosApi,
  ));
}

class SynologyApp extends StatelessWidget {
  final SharedPreferences prefs;
  final AuthRepository authRepo;
  final SynologyApi api;
  final SynologyPhotosApi photosApi;

  const SynologyApp({
    super.key,
    required this.prefs,
    required this.authRepo,
    required this.api,
    required this.photosApi,
  });

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider<ThemeBloc>(
          create: (_) => ThemeBloc(prefs)..add(const ThemeStarted()),
        ),
        BlocProvider<AuthBloc>(
          create: (_) => AuthBloc(authRepo)..add(const AuthStarted()),
        ),
      ],
      child: BlocBuilder<ThemeBloc, ThemeState>(
        builder: (context, themeState) {
          return MaterialApp(
            title: 'My Synology NAS',
            debugShowCheckedModeBanner: false,
            theme: themeState.lightTheme,
            darkTheme: themeState.darkTheme,
            themeMode: themeState.themeMode,
            home: BlocBuilder<AuthBloc, AuthState>(
              builder: (context, authState) {
                if (authState is AuthInitial) {
                  return const _LoadingScreen();
                }
                if (authState is Authenticated) {
                  final server = authRepo.server;
                  final sid = authRepo.sessionId;
                  if (server != null && sid != null) {
                    return MultiBlocProvider(
                      key: ValueKey('shell-$server-$sid'),
                      providers: [
                        BlocProvider<SystemBloc>(
                          create: (_) => SystemBloc(
                            repository: SystemRepository(api),
                            server: server,
                            sid: sid,
                          ),
                        ),
                        BlocProvider<FileBloc>(
                          create: (_) => FileBloc(
                            repository: FileRepository(api),
                            server: server,
                            sid: sid,
                          ),
                        ),
                        BlocProvider<DownloadBloc>(
                          create: (_) => DownloadBloc(
                            api: api,
                            server: server,
                            sid: sid,
                          ),
                        ),
                        BlocProvider<GalleryBloc>(
                          create: (_) => GalleryBloc(
                            repository: GalleryRepository(photosApi, api),
                            server: server,
                            sid: sid,
                          ),
                        ),
                      ],
                      child: MultiBlocListener(
                        listeners: [
                          BlocListener<SystemBloc, SystemState>(
                            listenWhen: (prev, curr) =>
                                curr is SystemSessionExpired,
                            listener: (context, _) {
                              context
                                  .read<AuthBloc>()
                                  .add(const AuthRefreshSession());
                            },
                          ),
                          BlocListener<FileBloc, FileState>(
                            listenWhen: (prev, curr) =>
                                curr is FileSessionExpired,
                            listener: (context, _) {
                              context
                                  .read<AuthBloc>()
                                  .add(const AuthRefreshSession());
                            },
                          ),
                          BlocListener<DownloadBloc, DownloadState>(
                            listenWhen: (prev, curr) =>
                                curr is DownloadSessionExpired,
                            listener: (context, _) {
                              context
                                  .read<AuthBloc>()
                                  .add(const AuthRefreshSession());
                            },
                          ),
                          BlocListener<GalleryBloc, GalleryState>(
                            listenWhen: (prev, curr) =>
                                curr is GallerySessionExpired,
                            listener: (context, _) {
                              context
                                  .read<AuthBloc>()
                                  .add(const AuthRefreshSession());
                            },
                          ),
                        ],
                        child: const MainShell(),
                      ),
                    );
                  }
                  return const MainShell();
                }
                return const LoginPage();
              },
            ),
            onGenerateRoute: AppRouter.generateRoute,
          );
        },
      ),
    );
  }
}

class _LoadingScreen extends StatelessWidget {
  const _LoadingScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: CircularProgressIndicator(),
      ),
    );
  }
}

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _currentIndex = 0;

  // 懒加载 Tab：仅在首次切换到对应页面时初始化，避免启动时同时触发 5 个页面的网络请求
  late final List<Widget?> _initializedPages = [
    const DashboardPage(),
    null,
    null,
    null,
    null,
  ];

  Widget _buildPageForIndex(int index) {
    switch (index) {
      case 0:
        return const DashboardPage();
      case 1:
        return const FilesPage();
      case 2:
        return const GalleryPage();
      case 3:
        return const DownloadsPage();
      case 4:
        return const SettingsPage();
      default:
        return const SizedBox.shrink();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: List<Widget>.generate(
          _initializedPages.length,
          (i) => _initializedPages[i] ?? const SizedBox.shrink(),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (index) {
          SafeLog.debug('[MainShell] tab tapped: $index');
          setState(() {
            _currentIndex = index;
            _initializedPages[index] ??= _buildPageForIndex(index);
          });
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: '首页',
          ),
          NavigationDestination(
            icon: Icon(Icons.folder_outlined),
            selectedIcon: Icon(Icons.folder),
            label: '文件',
          ),
          NavigationDestination(
            icon: Icon(Icons.photo_library_outlined),
            selectedIcon: Icon(Icons.photo_library),
            label: '图库',
          ),
          NavigationDestination(
            icon: Icon(Icons.download_outlined),
            selectedIcon: Icon(Icons.download),
            label: '下载',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outlined),
            selectedIcon: Icon(Icons.person),
            label: '我的',
          ),
        ],
      ),
    );
  }
}
