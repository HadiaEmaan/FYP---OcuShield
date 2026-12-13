import 'package:go_router/go_router.dart';

import '../ui/auth/splash_language_screen.dart';
import '../ui/auth/login_register_screen.dart';
import '../ui/user/user_main_shell.dart';
import '../ui/user/scanner_screen.dart';
import '../ui/user/tumbling_e_screen.dart';
import '../ui/user/screening_results_screen.dart';
import '../ui/user/article_reader_screen.dart';
import '../ui/admin/admin_dashboard_screen.dart';
import '../ui/admin/admin_user_folders_screen.dart';
import '../ui/admin/admin_user_monitor_screen.dart';
import '../ui/user/location_picker_screen.dart';
import '../ui/user/near_vision_test_screen.dart';

final appRouter = GoRouter(
  initialLocation: '/',
  routes: [
    GoRoute(path: '/', builder: (_, __) => const SplashLanguageScreen()),
    GoRoute(path: '/login', builder: (_, __) => const LoginRegisterScreen()),
    GoRoute(path: '/app', builder: (_, __) => const UserMainShell()),
    GoRoute(path: '/scanner', builder: (_, __) => const ScannerScreen()),
    GoRoute(
      path: '/location',
      builder: (_, __) => const LocationPickerScreen(),
    ),
    GoRoute(
      path: '/tumbling-e',
      builder: (_, state) => TumblingEScreen(extra: state.extra),
    ),
    GoRoute(
      path: '/near-vision',
      builder: (_, state) => NearVisionTestScreen(extra: state.extra),
    ),
    GoRoute(
      path: '/results',
      builder: (_, state) => ScreeningResultsScreen(extra: state.extra),
    ),
    GoRoute(
      path: '/article',
      builder: (_, state) => ArticleReaderScreen(extra: state.extra),
    ),
    GoRoute(path: '/admin', builder: (_, __) => const AdminDashboardScreen()),
    GoRoute(
      path: '/admin/folders',
      builder: (_, __) => const AdminUserFoldersScreen(),
    ),
    GoRoute(
      path: '/admin/monitor',
      builder: (_, state) => AdminUserMonitorScreen(extra: state.extra),
    ),
  ],
);
