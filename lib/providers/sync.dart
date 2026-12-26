import 'dart:async';
import 'dart:math';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/utilities/explained.dart';
import '../sync/cloud.dart';
import '../sync/sync_engine.dart';
import '../sync/sync_store.dart';
import 'app_data.dart';

class SyncStatus {
  const SyncStatus({
    this.email,
    this.lastSync,
    this.busy = false,
    this.offline = false,
    this.waiting = 0,
    this.problem,
  });

  /// Null when sync is off.
  final String? email;
  final DateTime? lastSync;
  final bool busy;
  final bool offline;

  /// Changes made here that are not online yet.
  final int waiting;

  /// Something the person has to act on. Being offline is not a problem.
  final String? problem;

  bool get on => email != null;
}

final cloudProvider = Provider<Cloud>((ref) {
  final cloud = Cloud();
  ref.onDispose(cloud.close);
  return cloud;
});

/// Decides when to sync: after a change, when the app opens or comes back, when
/// another device says it stored something, and again after a failure.
class SyncController extends Notifier<SyncStatus> {
  late final SyncEngine _engine;
  Timer? _timer;
  Timer? _reconnect;
  StreamSubscription<void>? _live;
  Future<void>? _running;
  bool _again = false;
  bool _visible = true;
  int _failures = 0;

  @override
  SyncStatus build() {
    _engine = SyncEngine(
      SyncStore(ref.watch(databaseProvider).db),
      ref.watch(cloudProvider),
    );
    ref.listen(revisionProvider, (_, _) => _soon());
    final lifecycle = AppLifecycleListener(
      onShow: () {
        _visible = true;
        _start();
      },
      onHide: () {
        _visible = false;
        _stopListening();
        // Phones may end a hidden app at any time, so send what is waiting now.
        if (state.waiting > 0 || _timer != null) unawaited(sync());
      },
      onExitRequested: () async {
        if (_engine.linked && await _engine.pending() > 0) {
          await sync().timeout(const Duration(seconds: 3), onTimeout: () {});
        }
        return AppExitResponse.exit;
      },
    );
    ref.onDispose(() {
      lifecycle.dispose();
      _timer?.cancel();
      _stopListening();
    });
    unawaited(_load());
    return const SyncStatus();
  }

  Future<void> _load() async {
    try {
      await _engine.load();
    } catch (e) {
      debugPrint('Sync settings could not be read: $e');
    }
    if (!ref.mounted || !_engine.linked) return;
    await _show();
    _start();
  }

  void _start() {
    if (!_engine.linked) return;
    unawaited(sync());
    unawaited(_listen());
  }

  /// Waits for a pause in the edits, so typing does not send every few letters.
  void _soon([Duration delay = const Duration(seconds: 2)]) {
    if (!_engine.linked) return;
    _timer?.cancel();
    _timer = Timer(delay, () => unawaited(sync()));
  }

  /// Safe to call at any time: a call during a sync runs one more afterwards.
  Future<void> sync() {
    if (!_engine.linked) return Future.value();
    _timer?.cancel();
    _timer = null;
    if (_running case final running?) {
      _again = true;
      return running;
    }
    return _running = _run().whenComplete(() => _running = null);
  }

  Future<void> _run() async {
    await _show(busy: true);
    String? problem;
    var offline = false;
    do {
      _again = false;
      try {
        final changed = await _engine.run();
        _failures = 0;
        if (changed > 0 && ref.mounted) {
          ref.read(revisionProvider.notifier).bump();
        }
      } catch (e, stack) {
        _failures++;
        offline = e is CloudException && e.problem == CloudProblem.offline;
        if (e is! Explained) debugPrint('Sync failed: $e\n$stack');
        problem = e is Explained ? e.message : 'Sync failed unexpectedly.';
        final signedOut =
            e is CloudException && e.problem == CloudProblem.signedOut;
        if (ref.mounted && !signedOut) {
          _soon(Duration(seconds: min(600, 15 * pow(2, _failures).toInt())));
        }
        break;
      }
    } while (_again && ref.mounted);
    await _show(problem: offline ? null : problem, offline: offline);
  }

  Future<void> _show({
    bool busy = false,
    bool offline = false,
    String? problem,
  }) async {
    final waiting = _engine.linked ? await _engine.pending() : 0;
    if (!ref.mounted) return;
    state = SyncStatus(
      email: _engine.email,
      lastSync: _engine.lastSync,
      waiting: waiting,
      busy: busy,
      offline: offline,
      // Keep showing the last problem until a sync has succeeded.
      problem: problem ?? (busy ? state.problem : null),
    );
  }

  Future<void> _listen() async {
    if (!_visible || !_engine.linked || _live != null) return;
    _reconnect?.cancel();
    void retry() {
      _live = null;
      if (!ref.mounted || !_visible || !_engine.linked) return;
      _reconnect = Timer(
        Duration(seconds: 20 + 20 * min(_failures, 10)),
        () => unawaited(_listen()),
      );
    }

    try {
      final changes = await _engine.changes();
      if (!ref.mounted || !_visible || _live != null) return;
      _live = changes.listen((_) => unawaited(sync()), onDone: retry);
    } on Exception {
      retry();
    }
  }

  void _stopListening() {
    _reconnect?.cancel();
    unawaited(_live?.cancel());
    _live = null;
  }

  Future<void> signIn(
    String email,
    String password, {
    required bool create,
  }) async {
    await _halt();
    await _engine.signIn(email, password, create: create);
    unawaited(_listen());
    await sync();
  }

  Future<void> signOut() async {
    await _halt();
    await _engine.signOut();
    await _show();
  }

  Future<void> deleteOnline(String password) async {
    await _halt();
    try {
      await _engine.deleteOnline(password);
    } finally {
      await _show();
      _start();
    }
  }

  /// Lets a sync in progress finish, so it cannot write afterwards.
  Future<void> _halt() async {
    _stopListening();
    _again = false;
    await _running;
    _timer?.cancel();
    _timer = null;
  }
}

final syncProvider = NotifierProvider<SyncController, SyncStatus>(
  SyncController.new,
);
