import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/defaults.dart';
import '../../core/theme/app_theme.dart';
import '../weight_tracking/weight_form.dart';

/// The main sections, in the order of the router's branches.
enum Section {
  dashboard(
    '/',
    'Dashboard',
    Icons.space_dashboard_outlined,
    Icons.space_dashboard_rounded,
  ),
  calendar(
    '/calendar',
    'Calendar',
    Icons.calendar_month_outlined,
    Icons.calendar_month_rounded,
  ),
  weight(
    '/weight',
    'Weight history',
    Icons.monitor_weight_outlined,
    Icons.monitor_weight_rounded,
  ),
  workouts(
    '/workouts',
    'Workouts',
    Icons.fitness_center_outlined,
    Icons.fitness_center_rounded,
  ),
  nutrition(
    '/nutrition',
    'Nutrition',
    Icons.restaurant_outlined,
    Icons.restaurant_rounded,
  ),
  analytics(
    '/analytics',
    'Analytics',
    Icons.insights_outlined,
    Icons.insights_rounded,
  ),
  settings(
    '/settings',
    'Settings',
    Icons.settings_outlined,
    Icons.settings_rounded,
  ),
  log('/log', 'Log', Icons.edit_note_rounded, Icons.edit_note_rounded);

  const Section(this.path, this.label, this.icon, this.selectedIcon);
  final String path;
  final String label;
  final IconData icon;
  final IconData selectedIcon;

  static const sidebar = [
    dashboard, calendar, weight, workouts, nutrition, analytics, settings, //
  ];
  static const bottomBar = [dashboard, calendar, log, analytics, settings];
}

class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  void _go(Section s) =>
      shell.goBranch(s.index, initialLocation: s.index == shell.currentIndex);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final desktop = MediaQuery.sizeOf(context).width >= Breakpoints.sidebar;
    final current = Section.values[shell.currentIndex];
    final body = desktop
        ? Scaffold(
            body: Row(
              children: [
                _Sidebar(current: current, onSelect: _go),
                VerticalDivider(width: 1, color: context.colors.border),
                Expanded(child: shell),
              ],
            ),
          )
        : Scaffold(
            body: shell,
            bottomNavigationBar: DecoratedBox(
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: context.colors.border)),
              ),
              child: NavigationBar(
                selectedIndex: switch (current) {
                  // Reached from Log on phones, so Log stays highlighted.
                  Section.weight ||
                  Section.workouts ||
                  Section.nutrition => Section.bottomBar.indexOf(Section.log),
                  _ => Section.bottomBar.indexOf(current),
                },
                onDestinationSelected: (i) => _go(Section.bottomBar[i]),
                destinations: [
                  for (final s in Section.bottomBar)
                    NavigationDestination(
                      icon: Icon(s.icon),
                      selectedIcon: Icon(s.selectedIcon),
                      label: s == Section.dashboard ? 'Home' : s.label,
                    ),
                ],
              ),
            ),
          );

    // Android back returns to Home before leaving the app.
    return PopScope(
      canPop: current == Section.dashboard,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _go(Section.dashboard);
      },
      child: CallbackShortcuts(
        bindings: {
          for (final (i, s) in Section.sidebar.indexed)
            SingleActivator(_digits[i], control: true): () => _go(s),
          const SingleActivator(LogicalKeyboardKey.keyT, control: true): () =>
              _go(Section.log),
          const SingleActivator(LogicalKeyboardKey.keyL, control: true): () =>
              showWeightForm(context, ref),
        },
        child: Focus(autofocus: true, child: body),
      ),
    );
  }

  static const _digits = [
    LogicalKeyboardKey.digit1,
    LogicalKeyboardKey.digit2,
    LogicalKeyboardKey.digit3,
    LogicalKeyboardKey.digit4,
    LogicalKeyboardKey.digit5,
    LogicalKeyboardKey.digit6,
    LogicalKeyboardKey.digit7,
  ];
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.current, required this.onSelect});
  final Section current;
  final ValueChanged<Section> onSelect;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      width: 224,
      color: c.surface,
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 22, 12, 16),
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 12),
              child: Text(
                AppInfo.name,
                style: archivo(
                  19,
                  weight: 700,
                  width: 120,
                  tracking: .01,
                  color: c.text,
                ),
              ),
            ),
            const SizedBox(height: 22),
            Tooltip(
              message: 'Ctrl+T',
              child: OutlinedButton.icon(
                style: current == Section.log
                    ? OutlinedButton.styleFrom(
                        backgroundColor: c.accentSoft,
                        side: BorderSide(color: c.accent),
                      )
                    : null,
                onPressed: () => onSelect(Section.log),
                icon: const Icon(Icons.edit_note_rounded, size: 20),
                label: const Text('Log today'),
              ),
            ),
            const SizedBox(height: 14),
            for (final (i, s) in Section.sidebar.indexed)
              _SidebarItem(
                section: s,
                shortcut: 'Ctrl+${i + 1}',
                selected: s == current,
                onTap: () => onSelect(s),
              ),
          ],
        ),
      ),
    );
  }
}

class _SidebarItem extends StatelessWidget {
  const _SidebarItem({
    required this.section,
    required this.shortcut,
    required this.selected,
    required this.onTap,
  });

  final Section section;
  final String shortcut;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Tooltip(
        message: shortcut,
        child: Semantics(
          selected: selected,
          child: Material(
            color: selected ? c.raised : Colors.transparent,
            borderRadius: BorderRadius.circular(Radii.control),
            child: InkWell(
              borderRadius: BorderRadius.circular(Radii.control),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Icon(
                      selected ? section.selectedIcon : section.icon,
                      size: 20,
                      color: selected ? c.accent : c.muted,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        section.label,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.labelLarge!.copyWith(
                          color: selected ? c.text : c.muted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
