import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart' as android;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'app.dart';
import 'core/database/app_database.dart';
import 'core/theme/app_theme.dart';
import 'providers/app_data.dart';
import 'providers/notifications.dart';
import 'shared/widgets/basics.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(const [
      'Archivo',
    ], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  await _start();
}

Future<void> _start() async {
  try {
    final database = await _openDatabase();
    final prefs = await SharedPreferences.getInstance();
    final notifications = NotificationService();
    await notifications.initialize();
    runApp(
      ProviderScope(
        // A failed read shows an error with a retry button; retrying on its own
        // would leave the screen blank instead.
        retry: (_, _) => null,
        overrides: [
          databaseProvider.overrideWithValue(database),
          prefsProvider.overrideWithValue(prefs),
          notificationsProvider.overrideWithValue(notifications),
        ],
        child: const IronlogApp(),
      ),
    );
  } catch (error, stack) {
    debugPrint('Start-up failed: $error\n$stack');
    runApp(_StartupError(error: error));
  }
}

/// Linux: ~/.local/share/app.ironlog. Android: the app's private storage. Both
/// are left alone by app updates.
Future<AppDatabase> _openDatabase() async {
  final DatabaseFactory factory;
  if (Platform.isAndroid) {
    factory = android.databaseFactory;
  } else {
    sqfliteFfiInit();
    factory = databaseFactoryFfi;
  }
  final folder = await getApplicationSupportDirectory();
  await folder.create(recursive: true);
  return AppDatabase.open(factory, '${folder.path}/${AppDatabase.fileName}');
}

class _StartupError extends StatelessWidget {
  const _StartupError({required this.error});
  final Object error;

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: buildTheme(Brightness.dark),
    home: Scaffold(
      body: Center(
        child: EmptyState(
          icon: Icons.error_outline_rounded,
          title: 'IRONLOG could not open your records',
          message:
              '${error is StateError ? (error as StateError).message : error}\n\nYour data has not been changed.',
          action: const FilledButton(
            onPressed: _start,
            child: Text('Try again'),
          ),
        ),
      ),
    ),
  );
}
