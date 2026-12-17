import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:islamic_app/features/hadith/presentation/pages/hadith_screen.dart';
import 'package:islamic_app/features/hadith/presentation/pages/hadith_search_screen.dart';
import 'package:islamic_app/features/azkar/presentation/pages/azkar_screen.dart';
import 'package:islamic_app/features/azkar/presentation/pages/morning_azkar.dart';
import 'package:islamic_app/features/azkar/presentation/pages/evening_azkar_screen.dart';
import 'package:islamic_app/features/azkar/presentation/pages/after_prayer_azkar_screen.dart';
import 'package:islamic_app/features/duaa/presentation/pages/duaa_screen.dart';
import 'package:islamic_app/features/qibla/presentation/pages/qibla_screen.dart';
import 'package:islamic_app/features/sibha/views/screens/sibha_view.dart';
import 'package:islamic_app/features/quran/presentation/pages/mushaf_reader_screen.dart';
import 'package:islamic_app/features/quran/presentation/pages/quran_screen.dart';
import 'package:islamic_app/features/quran/presentation/pages/radio_screen.dart';
import 'package:islamic_app/features/quran/presentation/pages/tafsir_screen.dart';
import 'package:islamic_app/features/quran/presentation/surah_search_screen.dart';
import 'package:islamic_app/features/nearest_mosque/presentation/pages/nearest_masjed_screen.dart';
import '../../features/auth/presentation/cubit/auth_cubit.dart';
import '../../features/auth/presentation/cubit/auth_state.dart';
import '../../features/app/presentation/pages/splash_screen.dart';
import '../../features/app/presentation/pages/welcome_screen.dart';
import '../../features/app/presentation/pages/home_screen.dart';
import '../../features/calendar/presentation/pages/calendar_screen.dart';
import '../../features/auth/presentation/pages/login_screen.dart';
import '../../features/auth/presentation/pages/register_screen.dart';
import '../../features/profile/presentation/pages/profile_screen.dart';
import '../../features/settings/presentation/pages/settings_screen.dart';
import '../../features/settings/presentation/pages/about_screen.dart';
import '../../features/settings/presentation/pages/privacy_policy_screen.dart';
import '../../features/settings/presentation/pages/help_support_screen.dart';
import '../../features/community/presentation/pages/premium_community_page.dart';
import '../../features/community/presentation/pages/premium_create_post_page.dart';
import '../../features/community/presentation/cubits/community/community_cubit.dart';
import '../../features/community/community_injector.dart' as community_di;
import '../../features/community/presentation/widgets/community_gate.dart';
import '../../features/khatmah/presentation/pages/khatmah_screen.dart';
import '../../features/fasting/presentation/pages/fasting_sunan_screen.dart';
import '../../features/settings/presentation/pages/notification_settings_screen.dart';
import '../../features/notification/presentation/pages/notifications_screen.dart';
import 'app_routes.dart';

/// Router configuration for the app with auth guards
class AppRouter {
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();
  final AuthCubit authCubit;
  final String initialLocation;

  AppRouter(this.authCubit, {this.initialLocation = AppRoutes.home});

  /// Get the router configuration
  GoRouter get router => GoRouter(
    navigatorKey: navigatorKey,
    initialLocation: initialLocation,
    debugLogDiagnostics: kDebugMode,
    redirect: _handleRedirect,
    refreshListenable: GoRouterRefreshStream(authCubit.stream),
    routes: [
      // Splash Route (initial route)
      GoRoute(
        path: AppRoutes.splash,
        name: 'splash',
        pageBuilder: (context, state) => CustomTransitionPage(
          key: state.pageKey,
          child: const SplashScreen(),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            return FadeTransition(opacity: animation, child: child);
          },
        ),
      ),

      // Welcome Route (for unauthenticated users)
      GoRoute(
        path: AppRoutes.welcome,
        name: 'welcome',
        builder: (context, state) => const WelcomeScreen(),
      ),

      // Home Route (main app screen)
      GoRoute(
        path: AppRoutes.home,
        name: 'home',
        pageBuilder: (context, state) => CustomTransitionPage(
          key: state.pageKey,
          transitionDuration: const Duration(milliseconds: 250),
          child: const HomeScreen(),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            return FadeTransition(opacity: animation, child: child);
          },
        ),
      ),

      // Auth Routes (Login & Register)
      GoRoute(
        path: AppRoutes.authLogin,
        name: 'login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: AppRoutes.authRegister,
        name: 'register',
        builder: (context, state) => const RegisterScreen(),
      ),

      // Protected Routes (require authentication)
      GoRoute(
        path: AppRoutes.profile,
        name: 'profile',
        builder: (context, state) => const ProfileScreen(),
      ),
      //Hadith search Route
      GoRoute(
        path: AppRoutes.hadithSearch,
        name: 'HadithSearch',
        builder: (context, state) => const HadithSearchScreen(),
      ),

      //Quran Search Route
      GoRoute(
        path: AppRoutes.quranSearch,
        name: 'quransearch',
        builder: (context, state) => const QuranSearchScreen(),
      ),
      //mushaf Route
      GoRoute(
        path: AppRoutes.mushaf,
        name: 'mushaf',
        builder: (context, state) => const MushafReaderScreen(),
      ),
      // Tafsir Route
      GoRoute(
        path: AppRoutes.tafsir,
        name: 'tafsir',
        builder: (context, state) {
          final extra = state.extra as Map<String, dynamic>? ?? {};
          final surahId = extra['surahId'] as int? ??
              int.tryParse(state.uri.queryParameters['surahId'] ?? '1') ??
              1;
          final ayahNumber = extra['ayahNumber'] as int? ??
              int.tryParse(state.uri.queryParameters['ayahNumber'] ?? '1') ??
              1;
          final surahName = extra['surahName'] as String? ??
              state.uri.queryParameters['surahName'] ??
              'الفاتحة';
          final initialArabicText = extra['arabicText'] as String? ??
              state.uri.queryParameters['arabicText'];
          final totalVerses = extra['totalVerses'] as int? ??
              int.tryParse(state.uri.queryParameters['totalVerses'] ?? '');

          return TafsirScreen(
            surahId: surahId,
            ayahNumber: ayahNumber,
            surahName: surahName,
            initialArabicText: initialArabicText,
            totalVerses: totalVerses,
          );
        },
      ),
      //quran Route
      GoRoute(
        path: AppRoutes.quran,
        name: 'quran',
        builder: (context, state) => const QuranScreen(),
      ),
      //radio Route
      GoRoute(
        path: AppRoutes.radio,
        name: 'radio',
        builder: (context, state) => const RadioScreen(),
      ),
      //hadith Route
      GoRoute(
        path: AppRoutes.hadith,
        name: 'Hadith',
        builder: (context, state) => const HadithScreen(),
      ),
      //qibla Route
      GoRoute(
        path: AppRoutes.qibla,
        name: 'qibla',
        builder: (context, state) => const QiblaScreen(),
      ),
      //nearst mosque Route
      GoRoute(
        path: AppRoutes.nearestMasjedScreen,
        name: 'nearestMasjedScreen',
        builder: (context, state) => const NearestMasjedScreen(),
      ),
      //azkar Route
      GoRoute(
        path: AppRoutes.azkar,
        name: 'azkar',
        builder: (context, state) => const AzkarScreen(),
      ),
      GoRoute(
        path: AppRoutes.morningAzkar,
        name: 'morningAzkar',
        builder: (context, state) => const MorningAzkar(),
      ),
      GoRoute(
        path: AppRoutes.eveningAzkar,
        name: 'eveningAzkar',
        builder: (context, state) => const EveningAzkarScreen(),
      ),
      GoRoute(
        path: AppRoutes.afterPrayerAzkar,
        name: 'afterPrayerAzkar',
        builder: (context, state) => const AfterPrayerAzkarScreen(),
      ),
      // duaa Route
      GoRoute(
        path: AppRoutes.duaa,
        name: 'duaa',
        builder: (context, state) => const DuaaScreen(),
      ),
      //tasbeh Route
      // GoRoute(
      //   path: AppRoutes.tasbeh,
      //   name: 'tasbeh',
      //   builder: (context, state) => const TasbihScreen(),
      // ),

      // Community Feature Routes
      GoRoute(
        path: AppRoutes.community,
        name: 'community',
        builder: (context, state) => CommunityGate(
          builder: (context) => BlocProvider.value(
            // Use singleton instance for caching
            value: community_di.sl<CommunityCubit>(),
            child: const PremiumCommunityPage(),
          ),
        ),
      ),
      GoRoute(
        path: '/community/create',
        name: 'community-create',
        builder: (context, state) => CommunityGate(
          builder: (context) => BlocProvider.value(
            // Use singleton instance for caching
            value: community_di.sl<CommunityCubit>(),
            child: const PremiumCreatePostPage(),
          ),
        ),
      ),

      GoRoute(
        path: AppRoutes.settings,
        name: 'settings',
        builder: (context, state) => const SettingsScreen(),
      ),

      // About Route
      GoRoute(
        path: AppRoutes.about,
        name: 'about',
        builder: (context, state) => const AboutScreen(),
      ),

      // Privacy Policy Route
      GoRoute(
        path: AppRoutes.privacyPolicy,
        name: 'privacy-policy',
        builder: (context, state) => const PrivacyPolicyScreen(),
      ),

      // Help & Support Route
      GoRoute(
        path: AppRoutes.helpSupport,
        name: 'help-support',
        builder: (context, state) => const HelpSupportScreen(),
      ),

      // Tasbeeh Route
      GoRoute(
        path: AppRoutes.tasbeeh,
        name: 'tasbeeh',
        builder: (context, state) => const SibhaView(),
      ),

      // Calendar Route
      GoRoute(
        path: AppRoutes.calendar,
        name: 'calendar',
        builder: (context, state) => const CalendarScreen(),
      ),

      // Khatmah Route
      GoRoute(
        path: AppRoutes.khatmah,
        name: 'khatmah',
        builder: (context, state) => const KhatmahScreen(),
      ),

      // Fasting Sunan Route
      GoRoute(
        path: AppRoutes.fastingSunan,
        name: 'fasting-sunan',
        builder: (context, state) => const FastingSunanScreen(),
      ),

      // Notification Settings Route
      GoRoute(
        path: AppRoutes.notificationSettings,
        name: 'notification-settings',
        builder: (context, state) => const NotificationSettingsScreen(),
      ),

      // Notifications Feed Route
      GoRoute(
        path: AppRoutes.notifications,
        name: 'notifications',
        builder: (context, state) => const NotificationsScreen(),
      ),
    ],
    errorBuilder: (context, state) => Scaffold(
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 64, color: Colors.red),
            SizedBox(height: 16.h),
            Text(
              'خطأ: الصفحة غير موجودة',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            SizedBox(height: 8.h),
            Text('${state.uri}'),
            SizedBox(height: 24.h),
            ElevatedButton(
              onPressed: () => context.go(AppRoutes.home),
              child: const Text('العودة للرئيسية'),
            ),
          ],
        ),
      ),
    ),
  );

  /// Handle route redirects based on auth state
  String? _handleRedirect(BuildContext context, GoRouterState state) {
    final authState = authCubit.state;
    final isAuthenticated = authState is AuthAuthenticated;
    final isOnSplash = state.matchedLocation == AppRoutes.splash;
    final isOnWelcome = state.matchedLocation == AppRoutes.welcome;
    final isOnAuth =
        state.matchedLocation == AppRoutes.authLogin ||
        state.matchedLocation == AppRoutes.authRegister;
    final isOnProtectedRoute = _isProtectedRoute(state.matchedLocation);

    // Debug logging
    debugPrint('Router: path=${state.matchedLocation}, auth=$isAuthenticated');

    // Allow splash screen to handle initial routing
    if (isOnSplash) {
      return null;
    }

    // If user is authenticated
    if (isAuthenticated) {
      // Redirect from welcome/auth screens to home
      if (isOnWelcome || isOnAuth) {
        return AppRoutes.home;
      }
      // Allow access to all other routes
      return null;
    }

    // If user is not authenticated
    if (!isAuthenticated) {
      // Redirect protected routes to welcome
      if (isOnProtectedRoute) {
        return AppRoutes.welcome;
      }
      // Allow access to public routes (welcome, login, register, home)
      return null;
    }

    return null;
  }

  /// Check if a route requires authentication
  bool _isProtectedRoute(String path) {
    const protectedRoutes = [
      AppRoutes.profile,
      AppRoutes.community,
      // Add more protected routes here as needed
      // AppRoutes.quran,
      // AppRoutes.hadith,
      // etc.
    ];
    return protectedRoutes.contains(path);
  }
}

/// Stream that notifies GoRouter when auth state changes
class GoRouterRefreshStream extends ChangeNotifier {
  GoRouterRefreshStream(Stream<AuthState> stream) {
    notifyListeners();
    _subscription = stream.asBroadcastStream().listen((AuthState _) {
      notifyListeners();
    });
  }

  late final StreamSubscription<AuthState> _subscription;

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}
