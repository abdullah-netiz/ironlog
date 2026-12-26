import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'core/constants/defaults.dart';
import 'core/theme/app_theme.dart';
import 'core/utilities/day.dart';
import 'features/analytics/analytics_screen.dart';
import 'features/calendar/calendar_screen.dart';
import 'features/daily_log/log_screen.dart';
import 'features/dashboard/dashboard_screen.dart';
import 'features/nutrition/nutrition_screen.dart';
import 'features/onboarding/onboarding_screen.dart';
import 'features/settings/settings_screen.dart';
import 'features/shell/app_shell.dart';
import 'features/weight_tracking/weight_screen.dart';
import 'features/workouts/workouts_screen.dart';
import 'providers/app_data.dart';
import 'providers/notifications.dart';
import 'providers/preferences.dart';
import 'providers/sync.dart';
import 'shared/widgets/basics.dart';

final routerProvider = Provider<GoRouter>((ref) {
  StatefulShellBranch branch(
    Section s,
    Widget screen, {
    List<RouteBase> routes = const [],
  }) => StatefulShellBranch(
    routes: [GoRoute(path: s.path, builder: (_, _) => screen, routes: routes)],
  );

  final router = GoRouter(
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => AppShell(shell: shell),
        // Must match the order of [Section].
        branches: [
          branch(Section.dashboard, const DashboardScreen()),
          branch(
            Section.calendar,
            const CalendarScreen(),
            routes: [
              GoRoute(
                path: 'day/:date',
                redirect: (_, state) =>
                    tryParseDay(state.pathParameters['date']) == null
                    ? '/calendar'
                    : null,
                pageBuilder: (_, state) {
                  final day = parseDay(state.pathParameters['date']!);
                  return NoTransitionPage(
                    key: ValueKey(day),
                    child: DayScreen(day: day),
                  );
                },
              ),
            ],
          ),
          branch(Section.weight, const WeightScreen()),
          branch(Section.workouts, const WorkoutsScreen()),
          branch(Section.nutrition, const NutritionScreen()),
          branch(Section.analytics, const AnalyticsScreen()),
          branch(Section.settings, const SettingsScreen()),
          branch(Section.log, const LogScreen()),
        ],
      ),
    ],
    errorBuilder: (context, _) => Scaffold(
      body: Center(
        child: EmptyState(
          icon: Icons.explore_off_outlined,
          title: 'This page does not exist',
          message: 'The link may be out of date.',
          action: FilledButton(
            onPressed: () => context.go('/'),
            child: const Text('Go to dashboard'),
          ),
        ),
      ),
    ),
  );
  ref.onDispose(router.dispose);
  return router;
});

class IronlogApp extends ConsumerWidget {
  const IronlogApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(preferencesProvider.select((p) => p.themeMode));
    // Keeps scheduled notifications in step with the reminder settings.
    ref.watch(reminderSyncProvider);
    // Starts syncing, when it has been set up.
    ref.listen(syncProvider, (_, _) {});
    return MaterialApp.router(
      title: AppInfo.name,
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: mode,
      routerConfig: ref.watch(routerProvider),
      builder: (context, child) => _Gate(child: child!),
    );
  }
}

/// Holds the main screens back until there is a plan to show.
class _Gate extends ConsumerWidget {
  const _Gate({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appDataProvider);
    if (state.hasValue) {
      if (state.value != null) return child;
      // Onboarding sits outside the router, so it needs its own navigator for
      // date pickers and dialogs.
      return HeroControllerScope.none(
        child: Navigator(
          onGenerateRoute: (_) => MaterialPageRoute<void>(
            builder: (_) => const ScaffoldMessenger(child: OnboardingScreen()),
          ),
        ),
      );
    }
    if (state.hasError) {
      return Scaffold(
        body: Center(
          child: EmptyState(
            icon: Icons.error_outline_rounded,
            title: 'Your records could not be read',
            message: '${state.error}',
            action: FilledButton(
              onPressed: () => ref.invalidate(appDataProvider),
              child: const Text('Try again'),
            ),
          ),
        ),
      );
    }
    return Scaffold(backgroundColor: context.colors.background);
  }
}
