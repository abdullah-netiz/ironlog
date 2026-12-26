import 'dart:convert';
import 'dart:math';

import '../core/utilities/explained.dart';
import '../core/utilities/ids.dart';
import 'cloud.dart';
import 'sync_store.dart';
import 'vault.dart';

class NewerFormatException implements Explained {
  const NewerFormatException();
  @override
  String get message =>
      'Your other device has a newer IRONLOG. Update this one to keep syncing.';
  @override
  String toString() => message;
}

/// One device's side of sync. Knows nothing about screens or timers.
class SyncEngine {
  SyncEngine(this._store, this._cloud);
  final SyncStore _store;
  final Cloud _cloud;

  /// Raise it when older versions could misread what this one writes.
  static const _format = 1;
  static const _batch = 100;

  /// Reads this far back again each time, in case two devices stored records
  /// at nearly the same moment.
  static const _overlapMs = 5000;

  String? email;
  DateTime? lastSync;
  String _device = '';
  CloudSession? _session;
  Vault? _vault;

  bool get linked => _session != null;

  Future<void> load() async {
    final account = await _store.read('account');
    if (account == null) return;
    final j = jsonDecode(account) as Map<String, Object?>;
    email = j['email']! as String;
    _device = j['device']! as String;
    _session = CloudSession(
      uid: j['uid']! as String,
      refreshToken: j['refresh']! as String,
    );
    _vault = Vault.fromJson(j['keys']! as Map<String, Object?>);
    lastSync = DateTime.tryParse(await _store.read('last_sync') ?? '');
  }

  String _account(String email, CloudSession s, Vault v, String device) =>
      jsonEncode({
        'email': email,
        'device': device,
        'uid': s.uid,
        'refresh': s.refreshToken,
        'keys': v.toJson(),
      });

  Future<void> signIn(
    String address,
    String password, {
    required bool create,
  }) async {
    final name = address.trim().toLowerCase();
    final (secret, vault) = await Vault.unlock(name, password);
    final session = create
        ? await _cloud.signUp(name, secret)
        : await _cloud.signIn(name, secret);
    final device = newId();
    final account = _account(name, session, vault, device);
    // Signing in again to the same account carries on where it left off.
    if (session.uid == _session?.uid) {
      await _store.write('account', account);
    } else {
      await _store.link({'account': account});
      lastSync = null;
    }
    email = name;
    _device = device;
    _session = session;
    _vault = vault;
  }

  /// Stops syncing here. Records stay on this device and online.
  Future<void> signOut() async {
    await _store.unlink();
    email = null;
    lastSync = null;
    _session = null;
    _vault = null;
  }

  /// Deletes the online copy and the account. Asks for the password again,
  /// because Firebase accepts this only right after signing in.
  Future<void> deleteOnline(String password) async {
    final (secret, _) = await Vault.unlock(email!, password);
    await _cloud.deleteEverything(await _cloud.signIn(email!, secret));
    await signOut();
  }

  Future<CloudSession> _fresh() async {
    final s = _session!;
    final expires = s.expires;
    if (expires != null &&
        expires.isAfter(DateTime.now().add(const Duration(minutes: 5)))) {
      return s;
    }
    final next = await _cloud.refresh(s);
    if (next.refreshToken != s.refreshToken) {
      await _store.write('account', _account(email!, next, _vault!, _device));
    }
    return _session = next;
  }

  Future<int> pending() => _store.pending();

  /// Emits whenever another device has stored something.
  Future<Stream<void>> changes() async =>
      _cloud.changes(await _fresh()).where((device) => device != _device);

  /// Fetches, merges, then sends. Returns how many records changed here.
  Future<int> run() async {
    final session = await _fresh();
    final vault = _vault!;
    final cursor = int.parse(await _store.read('cursor') ?? '0');
    final incoming = await _cloud.pull(session, max(0, cursor - _overlapMs));
    final docs = <SyncDoc>[];
    var newest = cursor;
    for (final (i, MapEntry(key: id, value: r)) in incoming.entries.indexed) {
      docs.add(_read(await vault.open(id, r.changedAt, r.box), r.changedAt));
      newest = max(newest, r.storedAt);
      await _breathe(i);
    }
    final changed = await _store.apply(
      docs,
      cursor: newest,
      joining: cursor == 0,
    );

    final outgoing = await _store.outgoing();
    for (var i = 0; i < outgoing.length; i += _batch) {
      final part = outgoing.sublist(i, min(i + _batch, outgoing.length));
      final sealed = <String, CloudRecord>{};
      for (final (n, d) in part.indexed) {
        final id = await vault.idFor(d.kind.name, d.key);
        sealed[id] = CloudRecord(
          d.changedAt,
          await vault.seal(id, d.changedAt, {
            'v': _format,
            'kind': d.kind.name,
            'key': d.key,
            'content': d.content,
          }),
        );
        await _breathe(n);
      }
      await _cloud.push(session, sealed, _device);
      await _store.markSent(part);
    }
    lastSync = DateTime.now();
    await _store.write('last_sync', lastSync!.toIso8601String());
    return changed;
  }

  static SyncDoc _read(Object? json, int changedAt) {
    if (json case {
      'v': final int v,
      'kind': final String kind,
      'key': final String key,
      'content': final Map<String, Object?>? content,
    }) {
      final known = SyncKind.values.asNameMap()[kind];
      if (v <= _format && known != null) {
        return SyncDoc(known, key, changedAt, content);
      }
    }
    throw const NewerFormatException();
  }

  /// Lets the screen draw during a long first sync.
  static Future<void> _breathe(int i) async {
    if (i % 25 == 24) await Future<void>.delayed(Duration.zero);
  }
}
