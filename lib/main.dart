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
/// 背景：Flutter Web 默认用 CanvasKit 把整个 UI 绘制进单个 `<canvas>`，
/// DOM 中没有任何可读节点，浏览器自动化工具（agent-browser 等）无法
/// 获取界面结构，导致 snapshot 为空、无法按选择器点击。
///
/// 启用后会额外生成 `<flt-semantics>` DOM 树，使自动化工具能够读取
/// 界面文本与元素位置，从而完成真实的 UI 验证。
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

  // 加载环境变量
  await dotenv.load(fileName: ".env");

  // 初始化加密服务
  await CryptoService.init();
  
  final prefs = await SharedPreferences.getInstance();
  final dio = createApiDio();
  final api = SynologyApi(dio);
  final authRepo = AuthRepository(api, prefs);

  runApp(SynologyApp(prefs: prefs, authRepo: authRepo, api: api));
}

class SynologyApp extends StatelessWidget {
  final SharedPreferences prefs;
  final AuthRepository authRepo;
  final SynologyApi api;

  const SynologyApp({
    super.key,
    required this.prefs,
    required this.authRepo,
    required this.api,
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
                // 仅在初始状态时显示加载中（避免闪烁登录页）
                // 登录加载中、OTP 状态、错误状态都交给 LoginPage 内部处理
                if (authState is AuthInitial) {
                  return const _LoadingScreen();
                }
                // 已登录显示主页
                if (authState is Authenticated) {
                  final server = authRepo.server;
                  final sid = authRepo.sessionId;
                  if (server != null && sid != null) {
                    return MultiBlocProvider(
                    // 按 server+sid 加 key：SID 变化（静默重登录）时重建
                    // bloc 以拿到新 SID；同 SID 的重复 Authenticated 事件
                    // 不会重建，避免出现绑定了卡死实例的竞态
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
                          repository: GalleryRepository(
                            SynologyPhotosApi(createApiDio()),
                            api,
                          ),
                          server: server,
                          sid: sid,
                        ),
                      ),
                    ],
                    child: BlocListener<SystemBloc, SystemState>(
                      listenWhen: (prev, curr) => curr is SystemSessionExpired,
                      listener: (context, _) {
                        // SID 过期 → 静默重登录
                        // 成功后 AuthBloc 会 emit 新的 Authenticated，
                        // BlocBuilder 会重建 SystemBloc/FileBloc（拿到新 SID）
                        context.read<AuthBloc>().add(const AuthRefreshSession());
                      },
                      child: BlocListener<FileBloc, FileState>(
                        listenWhen: (prev, curr) => curr is FileSessionExpired,
                        listener: (context, _) {
                          context.read<AuthBloc>().add(const AuthRefreshSession());
                        },
                        child: BlocListener<DownloadBloc, DownloadState>(
                          listenWhen: (prev, curr) => curr is DownloadSessionExpired,
                          listener: (context, _) {
                            context.read<AuthBloc>().add(const AuthRefreshSession());
                          },
                          child: const MainShell(),
                        ),
                      ),
                    ),
                  );
                  }
                  return const MainShell();
                }
                // 其余状态（未登录、加载中、OTP、错误）都显示 LoginPage
                // LoginPage 内部的 BlocListener 会处理状态变化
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

  final List<Widget> _pages = const [
    DashboardPage(),
    FilesPage(),
    GalleryPage(),
    DownloadsPage(),
    SettingsPage(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: _pages,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (index) {
          SafeLog.debug('[MainShell] tab tapped: $index');
          setState(() {
            _currentIndex = index;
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
