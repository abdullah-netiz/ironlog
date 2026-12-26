import 'package:material_ui/material_ui.dart';

import '../../core/constants/defaults.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utilities/explained.dart';

void showMessage(BuildContext context, String text, {SnackBarAction? action}) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(text),
        action: action,
        persist: false,
        duration: Duration(seconds: action == null ? 3 : 6),
      ),
    );
}

/// Runs a write and reports a failure instead of losing it silently.
/// Returns true when it succeeded.
Future<bool> guard(
  BuildContext context,
  Future<void> Function() action, {
  String? success,
}) async {
  try {
    await action();
    if (success != null && context.mounted) showMessage(context, success);
    return true;
  } on Explained catch (e) {
    if (context.mounted) showMessage(context, e.message);
  } catch (e, stack) {
    debugPrint('Action failed: $e\n$stack');
    if (context.mounted) {
      showMessage(
        context,
        'That was not saved. Check free storage and try again.',
      );
    }
  }
  return false;
}

/// Runs [action] for a form that shows its own errors. Null when it succeeded.
Future<String?> explain(Future<void> Function() action) async {
  try {
    await action();
    return null;
  } on Explained catch (e) {
    return e.message;
  } catch (e, stack) {
    debugPrint('Action failed: $e\n$stack');
    return 'Something went wrong. Nothing was changed.';
  }
}

Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
  bool destructive = true,
}) async {
  final c = context.colors;
  return await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Text(message),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: destructive
                  ? FilledButton.styleFrom(
                      backgroundColor: c.danger,
                      foregroundColor: Theme.of(context).colorScheme.onError,
                    )
                  : null,
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;
}

/// A form in a dialog on desktop, or a bottom sheet within thumb reach on a
/// phone.
Future<T?> showForm<T>(
  BuildContext context, {
  required String title,
  required Widget child,
}) {
  final wide = MediaQuery.sizeOf(context).width >= Breakpoints.sidebar;
  if (wide) {
    return showDialog<T>(
      context: context,
      builder: (context) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: _FormFrame(title: title, showClose: true, child: child),
        ),
      ),
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    useRootNavigator: true,
    builder: (context) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: _FormFrame(title: title, showClose: false, child: child),
    ),
  );
}

class _FormFrame extends StatelessWidget {
  const _FormFrame({
    required this.title,
    required this.showClose,
    required this.child,
  });
  final String title;
  final bool showClose;
  final Widget child;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(
      Insets.xl,
      showClose ? Insets.xl : 0,
      Insets.xl,
      Insets.xl,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(title, style: context.text.headlineSmall)),
            if (showClose)
              IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded),
              ),
          ],
        ),
        const SizedBox(height: Insets.l),
        child,
      ],
    ),
  );
}
