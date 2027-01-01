import 'core/api/nas_trust.dart';
import 'core/docker/docker_cubit.dart';
import 'features/management_navigation.dart';
import 'features/dashboard/home_layout.dart';
import 'features/cinema/page.dart';
import 'features/music/pages/music_page.dart';
import 'features/notes/notes_page.dart';
import 'core/cinema/cubit.dart';
import 'core/packages/package_cubit.dart';
import 'core/music/music_cubit.dart';
import 'shared/widgets/glass_lens.dart';
import 'shared/widgets/glass.dart';
import 'app/l10n.dart';
import 'dart:async';
import 'package:flutter/gestures.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/services.dart' show HardwareKeyboard, KeyEvent;
import 'core/settings/preferences.dart';
import 'core/settings/alerts.dart';
import 'features/settings/pages/app_options.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/routes/app_router.dart';
import 'core/api/synology_api.dart';
import 'core/activity/activity_cubit.dart';
import 'core/api/json_transformer.dart';
import 'core/api/synology_photos_api.dart';
import 'core/auth/repositories/auth_repository.dart';
import 'core/auth/bloc/auth_bloc.dart';
import 'core/system/bloc/system_bloc.dart';
import 'core/system/models/metrics_history.dart';
import 'core/system/repositories/system_repository.dart';
import 'core/file/bloc/file_bloc.dart';
import 'core/file/repositories/file_repository.dart';
import 'core/gallery/bloc/gallery_bloc.dart';
import 'core/gallery/repositories/gallery_repository.dart';
import 'core/downloads/bloc/download_bloc.dart';
import 'core/theme/bloc/theme_bloc.dart';
import 'core/crypto/crypto_service.dart';
import 'features/dashboard/pages/dashboard_page.dart';
import 'features/performance/pages/performance_page.dart';
import 'features/files/pages/files_page.dart';
import 'features/gallery/pages/gallery_page.dart';
import 'features/downloads/pages/downloads_page.dart';
import 'features/settings/pages/settings_page.dart';
import 'features/auth/pages/login_page.dart';
import 'features/auth/widgets/auth_chrome.dart';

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

  // 初始化加密服务
  await Future.wait([CryptoService.init(), prepareGlass()]);

  if (!kIsWeb) {
    try {
      await nasTrust.load();
    } catch (_) {
      // 安全存储暂不可用时禁止内网 IP 直连，手动连接时重试读取。
    }
  }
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
        RepositoryProvider<SynologyApi>.value(value: api),
        RepositoryProvider<AuthRepository>.value(value: authRepo),
        BlocProvider(
            create: (_) => AppPreferences(prefs, onTimeout: api.setTimeout)),
        BlocProvider<ThemeBloc>(
          create: (_) => ThemeBloc(prefs)..add(const ThemeStarted()),
        ),
        BlocProvider<AuthBloc>(
          create: (_) => AuthBloc(authRepo)..add(const AuthStarted()),
        ),
      ],
      child: BlocBuilder<ThemeBloc, ThemeState>(
        builder: (context, themeState) {
          final language =
              context.select<AppPreferences, String>((p) => p.language);
          final router = AppRouter((path) =>
              DeviceGate(child: BlocBuilder<AuthBloc, AuthState>(
                builder: (context, authState) {
                  if (authState is AuthInitial) {
                    return _LoadingScreen(authRepo: authRepo);
                  }
                  if (authState is Authenticated) {
                    final server = authRepo.server;
                    final sid = authRepo.sessionId;
                    if (server != null && sid != null) {
                      return MultiBlocProvider(
                        key: ObjectKey(authState),
                        providers: [
                          BlocProvider(create: (_) => ActivityCubit()),
                          BlocProvider(
                              create: (_) => HomeLayoutCubit(
                                  prefs, server, authState.user.username)),
                          BlocProvider(create: (context) {
                            final auth = context.read<AuthBloc>();
                            return CinemaCubit(
                                api,
                                server,
                                sid,
                                authState.user.username,
                                prefs,
                                () => auth.add(const AuthRefreshSession()));
                          }),
                          BlocProvider(
                              create: (_) => MusicCubit(
                                  api.audioStation(server, sid),
                                  enableMedia: true,
                                  prefs: prefs,
                                  server: server,
                                  user: authState.user.username)),
                          BlocProvider(create: (context) {
                            final auth = context.read<AuthBloc>();
                            return DockerCubit(api.docker(server, sid),
                                () => auth.add(const AuthRefreshSession()),
                                prefs: prefs,
                                server: server,
                                user: authState.user.username);
                          }),
                          BlocProvider(create: (context) {
                            final auth = context.read<AuthBloc>();
                            return PackageCubit(api.packages(server, sid),
                                () => auth.add(const AuthRefreshSession()),
                                guard: context.read<DockerCubit>().guard,
                                onChanged: (id) {
                              if (id == 'ContainerManager' || id == 'Docker') {
                                context.read<DockerCubit>().invalidate();
                              }
                            },
                                prefs: prefs,
                                server: server,
                                user: authState.user.username);
                          }),
                          BlocProvider<SystemBloc>(
                            create: (_) => SystemBloc(
                              repository: SystemRepository(api),
                              history: MetricsHistory(prefs,
                                  'metrics.$server.${authState.user.username}'),
                              server: server,
                              sid: sid,
                            ),
                          ),
                          BlocProvider<FileBloc>(
                            create: (context) => FileBloc(
                              onActivity: context.read<ActivityCubit>().record,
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
                          ],
                          child: MainShell(initialPath: path),
                        ),
                      );
                    }
                    return _LoadingScreen(authRepo: authRepo);
                  }
                  return const LoginPage();
                },
              )));
          return MaterialApp(
            locale: Locale(language),
            supportedLocales: const [Locale('zh'), Locale('en')],
            localizationsDelegates: const [
              NasLanguage(),
              ...GlobalMaterialLocalizations.delegates
            ],
            title: 'My Synology NAS',
            debugShowCheckedModeBanner: false,
            theme: themeState.lightTheme,
            darkTheme: themeState.darkTheme,
            themeMode: themeState.themeMode,
            onGenerateInitialRoutes: router.initialRoutes,
            onGenerateRoute: router.generateRoute,
          );
        },
      ),
    );
  }
}

class _LoadingScreen extends StatefulWidget {
  final AuthRepository authRepo;
  const _LoadingScreen({required this.authRepo});

  @override
  State<_LoadingScreen> createState() => _LoadingScreenState();
}

class _LoadingScreenState extends State<_LoadingScreen> {
  ({String username, String target})? _preview;

  @override
  void initState() {
    super.initState();
    widget.authRepo.peekSavedSession().then((info) {
      if (mounted && info != null) setState(() => _preview = info);
    });
  }

  @override
  Widget build(BuildContext context) {
    return AuthConnectingScreen(
      username: _preview?.username,
      target: _preview?.target,
      subtitle: context.tr('正在校验会话'),
      onCancel: () => context.read<AuthBloc>().add(const AuthLogoutRequested()),
    );
  }
}

class MainShell extends StatefulWidget {
  final String initialPath;
  const MainShell({super.key, this.initialPath = '/'});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(_key);
    GestureBinding.instance.pointerRouter.addGlobalRoute(_pointer);
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _checkTimeout());
    if (widget.initialPath != '/') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final tab = AppRouter.tabs[widget.initialPath];
        if (tab != null) {
          _selectTab(tab);
        } else {
          openPerformance(context, widget.initialPath.split('/').last);
        }
      });
    }
  }

  @override
  void dispose() {
    for (final controller in _scroll) {
      controller.dispose();
    }
    _timer.cancel();
    HardwareKeyboard.instance.removeHandler(_key);
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_pointer);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  bool _wasPaused = false;
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _wasPaused = true;
      final music = context.read<MusicCubit>();
      if (!music.backgroundActive) music.pause();
    }
    if (state == AppLifecycleState.resumed) {
      _checkTimeout();
      if (_wasPaused && _timer.isActive) {
        context.read<AuthBloc>().add(const AuthResumed());
      }
      _wasPaused = false;
    }
    if (_currentIndex == 3) {
      _downloadsVisible(state == AppLifecycleState.resumed);
    }
  }

  DateTime _active = DateTime.now();
  late final Timer _timer;
  void _pointer(PointerEvent event) {
    if (event is PointerDownEvent ||
        event is PointerSignalEvent ||
        event is PointerMoveEvent) {
      _recordActivity();
    }
  }

  bool _key(KeyEvent event) {
    _recordActivity();
    return false;
  }

  void _recordActivity() {
    if (!_timer.isActive) return;
    _checkTimeout();
    if (!_timer.isActive) return;
    _active = DateTime.now();
    context.read<AppPreferences>().touched(_active);
  }

  void _checkTimeout() {
    final minutes = context.read<AppPreferences>().idleMinutes;
    if (minutes > 0 &&
        DateTime.now().difference(_active).inMinutes >= minutes) {
      _timer.cancel();
      Navigator.of(context).popUntil((route) => route.isFirst);
      context.read<AuthBloc>().add(const AuthLogoutRequested());
    }
  }

  void _notify(String key, String message) {
    final prefs = context.read<AppPreferences>();
    if (!prefs.enabled(key)) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
    if (prefs.enabled('browserAlerts')) showAlert(message);
  }

  final _statuses = <String, String>{};
  void _downloadUpdate(BuildContext context, DownloadState state) {
    if (state is DownloadSessionExpired) {
      _refreshSession(context, state);
      return;
    }
    if (state is! DownloadLoaded) return;
    for (final task in state.tasks) {
      final previous = _statuses[task.id];
      if (previous != null &&
          previous != task.status &&
          (task.isFinished || task.isError)) {
        context
            .read<ActivityCubit>()
            .record('${task.statusText} · ${task.title}');
        _notify('notifyDownload', task.isFinished ? '有下载任务已完成' : '有下载任务失败');
      }
    }
    _statuses
      ..clear()
      ..addEntries(state.tasks.map((task) => MapEntry(task.id, task.status)));
  }

  void _downloadsVisible(bool visible) {
    context
        .read<DownloadBloc>()
        .add(DownloadVisibilityChanged(isVisible: visible));
  }

  final _gallery = GlobalKey<GalleryPageState>();
  final _files = GlobalKey<FilesPageState>();
  final _scroll = List.generate(5, (_) => ScrollController());

  void _back() {
    if (_currentIndex == 1 && _files.currentState?.handleBack() == true) return;
    if (_currentIndex == 2 && _gallery.currentState?.handleBack() == true) {
      return;
    }
    _selectTab(0);
  }

  // Keep saved route indices stable. Media destinations own their navigation.
  void _selectDestination(int index) {
    switch (index) {
      case 2:
        openCinema(context);
      case 4:
        openMusic(context);
      case 3:
        _selectTab(2);
      default:
        _selectTab(index);
    }
  }

  void _selectTab(int index) {
    FocusManager.instance.primaryFocus?.unfocus();
    if (index == _currentIndex) {
      final scroll = _scroll[index];
      if (scroll.hasClients) {
        if (MediaQuery.disableAnimationsOf(context)) {
          scroll.jumpTo(0);
        } else {
          scroll.animateTo(0,
              duration: const Duration(milliseconds: 320),
              curve: Curves.easeOutCubic);
        }
      }
      return;
    }
    if (index == 3 || _currentIndex == 3) _downloadsVisible(index == 3);
    setState(() {
      _currentIndex = index;
      _initializedPages[index] ??= _buildPageForIndex(index);
    });
  }

  void _refreshSession(BuildContext context, Object? state) {
    context.read<AuthBloc>().add(const AuthRefreshSession());
  }

  bool _filesSelecting = false;
  int _currentIndex = 0;

  // 懒加载 Tab：仅在首次切换到对应页面时初始化，避免启动时同时触发 5 个页面的网络请求
  late final List<Widget?> _initializedPages = [
    DashboardPage(onNavigate: _selectTab),
    null,
    null,
    null,
    null,
  ];

  Widget _buildPageForIndex(int index) {
    switch (index) {
      case 0:
        return DashboardPage(onNavigate: _selectTab);
      case 1:
        return BlocListener<FileBloc, FileState>(
          listenWhen: (_, state) => state is! FileMessage,
          listener: (context, state) {
            if (state is FileSessionExpired) _refreshSession(context, state);
            final selecting =
                state is FileListLoaded && state.isMultiSelectMode;
            if (selecting != _filesSelecting) {
              setState(() => _filesSelecting = selecting);
            }
          },
          child: FilesPage(key: _files),
        );
      case 2:
        return BlocListener<GalleryBloc, GalleryState>(
          listenWhen: (_, state) => state is GallerySessionExpired,
          listener: _refreshSession,
          child: GalleryPage(key: _gallery, onExit: () => _selectTab(0)),
        );
      case 3:
        return BlocListener<DownloadBloc, DownloadState>(
          listener: _downloadUpdate,
          child: const DownloadsPage(),
        );
      case 4:
        return const SettingsPage();
      default:
        return const SizedBox.shrink();
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<SystemBloc, SystemState>(
        listenWhen: (old, next) =>
            next is SystemLoaded &&
            next.info?.temperatureWarn == true &&
            (old is! SystemLoaded || old.info?.temperatureWarn != true),
        listener: (_, state) => _notify('notifyTemp', 'NAS 温度过高，请检查散热'),
        child: BlocListener<AuthBloc, AuthState>(
            listenWhen: (old, next) => old is Authenticated,
            listener: (context, state) =>
                Navigator.of(context).popUntil((r) => r.isFirst),
            child: RepositoryProvider<ManagementLinks>.value(
                value: ManagementLinks(
                  docker: () => context.read<DockerCubit>(),
                  packages: () => context.read<PackageCubit>(),
                  music: () => openMusic(context),
                  notes: () {
                    // Leave only the NAS home screen below Note Station.
                    if (_currentIndex != 0) _selectTab(0);
                    Navigator.of(context).pushAndRemoveUntil(
                        MaterialPageRoute<void>(
                            settings: const RouteSettings(name: '/notes'),
                            builder: (_) => const NotesPage()),
                        (route) => route.isFirst);
                  },
                  selectTab: (i) {
                    Navigator.of(context).popUntil((route) => route.isFirst);
                    _selectTab(i);
                  },
                ),
                child: PopScope(
                    canPop: _currentIndex == 0,
                    onPopInvokedWithResult: (didPop, _) {
                      if (!didPop && _currentIndex != 0) _back();
                    },
                    child: GlassScaffold(
                      drawer: _currentIndex == 0
                          ? AccountDrawer(onSettings: () => _selectTab(4))
                          : null,
                      extendBody: false,
                      body: SafeArea(
                          bottom: false,
                          child: IndexedStack(
                            index: _currentIndex,
                            children:
                                List.generate(_initializedPages.length, (i) {
                              final page = _initializedPages[i];
                              if (page == null) return const SizedBox.shrink();
                              return TickerMode(
                                  enabled: _currentIndex == i,
                                  child: PrimaryScrollController(
                                      controller: _scroll[i],
                                      child: i == 0 || i == 2 || i == 4
                                          ? page
                                          : SafeArea(top: false, child: page)));
                            }),
                          )),
                      bottomNavigationBar: _currentIndex >= 2 ||
                              (_currentIndex == 1 && _filesSelecting) ||
                              MediaQuery.viewInsetsOf(context).bottom > 0
                          ? null
                          : HomeDock(
                              layout:
                                  context.watch<HomeLayoutCubit?>()?.state ??
                                      HomeLayout.defaults,
                              destination: _currentIndex,
                              onSelect: _selectDestination),
                    )))));
  }
}
