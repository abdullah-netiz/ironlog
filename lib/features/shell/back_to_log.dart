import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/defaults.dart';

/// On phones the weight, workout and nutrition screens are reached from Log, so
/// they need a way back. The desktop sidebar already provides one.
Widget? backToLog(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= Breakpoints.sidebar
    ? null
    : IconButton(
        tooltip: 'Back to log',
        onPressed: () => context.go('/log'),
        icon: const Icon(Icons.arrow_back_rounded),
      );
