import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:ironlog/sync/cloud.dart';

/// A small local server that answers like Firebase does, so the tests run the
/// app's real network code without touching the real project.
class FakeFirebase {
  FakeFirebase._(this._server);
  final HttpServer _server;

  final passwords = <String, String>{};
  final records = <String, Map<String, Object?>>{};
  final requests = <String>[];
  bool hasIndex = true;
  bool rejectTokens = false;
  int _clock = 1000000;
  final _listeners = <HttpResponse>[];

  static Future<FakeFirebase> start() async {
    final f = FakeFirebase._(
      await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
    );
    f._server.listen(f._handle);
    return f;
  }

  Future<void> stop() => _server.close(force: true);

  Cloud cloud() {
    final base = 'http://127.0.0.1:${_server.port}';
    return Cloud(apiKey: 'k', database: base, accounts: base, tokens: base);
  }

  String get everythingStored => jsonEncode(records);

  Future<void> _handle(HttpRequest q) async {
    final body = await utf8.decoder.bind(q).join();
    final json = body.isEmpty ? const {} : jsonDecode(body) as Map;
    final path = q.uri.path;
    requests.add('${q.method} $path');
    void reply(int status, Object? value) {
      q.response.statusCode = status;
      if (value != null) q.response.write(jsonEncode(value));
      unawaited(q.response.close());
    }

    Map<String, Object?> error(String m) => {
      'error': {'message': m},
    };
    Map<String, Object?> session(String email) => {
      'localId': 'uid-$email',
      'idToken': 'id-uid-$email',
      'refreshToken': 'refresh-uid-$email',
      'expiresIn': '3600',
    };

    if (path.endsWith('accounts:signUp')) {
      final email = json['email'] as String;
      if (passwords.containsKey(email)) {
        return reply(400, error('EMAIL_EXISTS'));
      }
      passwords[email] = json['password'] as String;
      return reply(200, session(email));
    }
    if (path.endsWith('accounts:signInWithPassword')) {
      final email = json['email'] as String;
      if (passwords[email] != json['password']) {
        return reply(400, error('INVALID_LOGIN_CREDENTIALS'));
      }
      return reply(200, session(email));
    }
    if (path.endsWith('accounts:delete')) {
      passwords.remove((json['idToken'] as String).substring('id-uid-'.length));
      return reply(200, const {});
    }
    if (path == '/v1/token') {
      if (rejectTokens) return reply(400, error('TOKEN_EXPIRED'));
      final uid = (json['refresh_token'] as String).substring(8);
      return reply(200, {
        'user_id': uid,
        'id_token': 'id-$uid',
        'refresh_token': 'refresh-$uid',
        'expires_in': '3600',
      });
    }

    final uid = q.uri.pathSegments[1].replaceAll('.json', '');
    if (q.uri.queryParameters['auth'] != 'id-$uid') {
      return reply(401, {'error': 'Permission denied'});
    }
    final mine = records[uid] ??= {};
    if (path.endsWith('/head.json')) {
      q.response.headers.contentType = ContentType('text', 'event-stream');
      q.response.bufferOutput = false;
      q.response.write('event: put\ndata: {"path":"/","data":null}\n\n');
      _listeners.add(q.response);
      return;
    }
    switch (q.method) {
      case 'GET':
        final order = q.uri.queryParameters['orderBy'];
        if (order != null && !hasIndex) {
          return reply(400, {'error': 'Index not defined, add ".indexOn"'});
        }
        final from = int.parse(q.uri.queryParameters['startAt'] ?? '0');
        reply(200, {
          for (final e in mine.entries)
            if (((e.value! as Map)['s'] as int) >= from) e.key: e.value,
        });
      case 'PATCH':
        _clock += 10000;
        for (final e in json.entries) {
          if (e.key == 'head') continue;
          mine[(e.key as String).substring('records/'.length)] = {
            ...e.value as Map,
            's': _clock,
          };
        }
        final event = {
          'path': '/',
          'data': {'s': _clock, 'd': (json['head'] as Map)['d']},
        };
        for (final l in _listeners) {
          l.write('event: put\ndata: ${jsonEncode(event)}\n\n');
        }
        reply(204, null);
      case 'DELETE':
        records.remove(uid);
        reply(204, null);
    }
  }
}
