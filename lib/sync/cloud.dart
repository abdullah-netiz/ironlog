import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../core/utilities/explained.dart';

/// Which Firebase project sync uses, given at build time:
///   flutter build ... --dart-define-from-file=firebase.json
/// Without it the app builds and works, but does not offer sync.
abstract final class CloudConfig {
  static const apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const database = String.fromEnvironment('FIREBASE_DATABASE_URL');
}

enum CloudProblem {
  offline,

  /// This device has to sign in again.
  signedOut,
  other,
}

class CloudException implements Explained {
  const CloudException(this.message, [this.problem = CloudProblem.other]);
  @override
  final String message;
  final CloudProblem problem;
  @override
  String toString() => message;
}

class CloudSession {
  const CloudSession({
    required this.uid,
    required this.refreshToken,
    this.idToken = '',
    this.expires,
  });
  final String uid;
  final String refreshToken;
  final String idToken;
  final DateTime? expires;
}

/// One record as stored online. The server sees when it changed, not what it is.
class CloudRecord {
  const CloudRecord(this.changedAt, this.box, [this.storedAt = 0]);
  final int changedAt;
  final String box;

  /// Server time, used to ask only for what is new.
  final int storedAt;
}

/// Firebase over plain HTTPS. Google's own Flutter plugins do not support Linux.
class Cloud {
  Cloud({
    this.apiKey = CloudConfig.apiKey,
    this.database = CloudConfig.database,
    this.accounts = 'https://identitytoolkit.googleapis.com',
    this.tokens = 'https://securetoken.googleapis.com',
  });

  final String apiKey;
  final String database;
  final String accounts;
  final String tokens;

  bool get configured => apiKey.isNotEmpty && database.isNotEmpty;

  static const _timeout = Duration(seconds: 25);
  final _http = HttpClient()..connectionTimeout = const Duration(seconds: 12);

  void close() => _http.close(force: true);

  Future<CloudSession> signUp(String email, String password) =>
      _account('signUp', email, password);

  Future<CloudSession> signIn(String email, String password) =>
      _account('signInWithPassword', email, password);

  Future<CloudSession> _account(
    String method,
    String email,
    String password,
  ) async {
    final r = await _send(
      'POST',
      Uri.parse('$accounts/v1/accounts:$method?key=$apiKey'),
      {'email': email, 'password': password, 'returnSecureToken': true},
    );
    return CloudSession(
      uid: r['localId']! as String,
      idToken: r['idToken']! as String,
      refreshToken: r['refreshToken']! as String,
      expires: _expiry(r['expiresIn']),
    );
  }

  Future<CloudSession> refresh(CloudSession s) async {
    final r = await _send('POST', Uri.parse('$tokens/v1/token?key=$apiKey'), {
      'grant_type': 'refresh_token',
      'refresh_token': s.refreshToken,
    });
    return CloudSession(
      uid: r['user_id']! as String,
      idToken: r['id_token']! as String,
      refreshToken: r['refresh_token']! as String,
      expires: _expiry(r['expires_in']),
    );
  }

  static DateTime _expiry(Object? seconds) =>
      DateTime.now().add(Duration(seconds: int.parse('$seconds')));

  Uri _data(
    CloudSession s,
    String path, [
    Map<String, String> query = const {},
  ]) => Uri.parse(
    '$database/users/${s.uid}$path.json',
  ).replace(queryParameters: {'auth': s.idToken, ...query});

  /// Records stored since [since] (server time), or all of them when it is 0.
  Future<Map<String, CloudRecord>> pull(CloudSession s, int since) async {
    Map<String, Object?> raw;
    try {
      raw = await _send(
        'GET',
        _data(
          s,
          '/records',
          since == 0 ? const {} : {'orderBy': '"s"', 'startAt': '$since'},
        ),
      );
    } on _MissingIndex {
      // Works without the index rule too, only with a larger download.
      raw = await _send('GET', _data(s, '/records'));
    }
    return {
      for (final MapEntry(:key, :value) in raw.entries)
        if (value case {
          't': final int t,
          's': final int at,
          'c': final String c,
        })
          if (at >= since) key: CloudRecord(t, c, at),
    };
  }

  /// Stores [records] and tells other devices, all in one step.
  Future<void> push(
    CloudSession s,
    Map<String, CloudRecord> records,
    String device,
  ) async {
    const now = {'.sv': 'timestamp'};
    await _send('PATCH', _data(s, '', const {'print': 'silent'}), {
      for (final MapEntry(:key, :value) in records.entries)
        'records/$key': {'t': value.changedAt, 's': now, 'c': value.box},
      'head': {'s': now, 'd': device},
    });
  }

  Future<void> deleteEverything(CloudSession s) async {
    await _send('DELETE', _data(s, '', const {'print': 'silent'}));
    await _send('POST', Uri.parse('$accounts/v1/accounts:delete?key=$apiKey'), {
      'idToken': s.idToken,
    });
  }

  /// Emits the id of the device that stored something, until the connection
  /// ends. Cancelling closes the connection at once, even while it is idle.
  Stream<String> changes(CloudSession s) {
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 12);
    late final StreamController<String> out;

    Future<void> listen() async {
      final request = await http.getUrl(_data(s, '/head'));
      request.headers.set(HttpHeaders.acceptHeader, 'text/event-stream');
      final response = await request.close().timeout(_timeout);
      if (response.statusCode != 200) return;
      var event = '';
      // The server sends a keep-alive every 30 seconds; silence means the
      // connection has died without saying so.
      final lines = response
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .timeout(const Duration(seconds: 75));
      await for (final line in lines) {
        if (line.startsWith('event:')) {
          event = line.substring(6).trim();
          if (event == 'cancel' || event == 'auth_revoked') return;
        } else if (line.startsWith('data:') &&
            (event == 'put' || event == 'patch')) {
          if (jsonDecode(line.substring(5)) case {
            'data': {'d': final String device},
          }) {
            if (!out.isClosed) out.add(device);
          }
        }
      }
    }

    out = StreamController(
      onListen: () => listen()
          // However it ends, the caller connects again later.
          .catchError((Object _) {})
          .whenComplete(() {
            http.close(force: true);
            unawaited(out.close());
          }),
      onCancel: () => http.close(force: true),
    );
    return out.stream;
  }

  Future<Map<String, Object?>> _send(
    String method,
    Uri uri, [
    Map<String, Object?>? body,
  ]) async {
    final int status;
    final String text;
    try {
      (status, text) = await () async {
        final request = await _http.openUrl(method, uri);
        if (body != null) {
          final bytes = utf8.encode(jsonEncode(body));
          request.headers.contentType = ContentType.json;
          request.contentLength = bytes.length;
          request.add(bytes);
        }
        final response = await request.close();
        return (
          response.statusCode,
          await response.transform(utf8.decoder).join(),
        );
      }().timeout(_timeout);
    } on Exception catch (e) {
      // Never include the address: it carries the access token.
      if (e is IOException || e is TimeoutException) {
        throw const CloudException(
          'Could not reach the sync service. Check your internet connection.',
          CloudProblem.offline,
        );
      }
      rethrow;
    }
    Object? json;
    try {
      json = text.isEmpty ? null : jsonDecode(text);
    } on FormatException {
      json = null;
    }
    if (status >= 200 && status < 300) {
      return json is Map<String, Object?> ? json : const {};
    }
    throw _explain(status, json);
  }

  static Exception _explain(int status, Object? json) {
    final code = switch (json) {
      {'error': {'message': final String m}} => m,
      {'error': final String m} => m,
      _ => '',
    };
    bool has(String s) => code.contains(s);
    if (has('Index not defined')) return const _MissingIndex();
    if (has('EMAIL_EXISTS')) {
      return const CloudException(
        'There is already an account with this email. Choose Sign in instead.',
      );
    }
    if (has('INVALID_LOGIN_CREDENTIALS') ||
        has('EMAIL_NOT_FOUND') ||
        has('INVALID_PASSWORD')) {
      return const CloudException(
        'That email and password do not match an account.',
      );
    }
    if (has('INVALID_EMAIL')) {
      return const CloudException('That email address is not valid.');
    }
    if (has('TOO_MANY_ATTEMPTS')) {
      return const CloudException('Too many attempts. Wait a few minutes.');
    }
    if (has('ADMIN_ONLY_OPERATION') || has('OPERATION_NOT_ALLOWED')) {
      return const CloudException(
        'New accounts are turned off in the Firebase project.',
      );
    }
    if (has('TOKEN_EXPIRED') ||
        has('USER_NOT_FOUND') ||
        has('USER_DISABLED') ||
        has('INVALID_REFRESH_TOKEN') ||
        has('Auth token')) {
      return const CloudException(
        'This device was signed out. Sign in again to keep syncing.',
        CloudProblem.signedOut,
      );
    }
    if (has('Permission denied')) {
      return const CloudException(
        'The sync database refused access. Check its rules in Firebase.',
      );
    }
    if (status == 402 || status == 429 || has('quota') || has('QUOTA')) {
      return const CloudException(
        'The free sync limit has been reached. It will try again later.',
      );
    }
    return CloudException('The sync service had a problem (error $status).');
  }
}

class _MissingIndex implements Exception {
  const _MissingIndex();
}
