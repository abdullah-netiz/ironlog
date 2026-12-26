import 'dart:convert';
import 'dart:isolate';

import 'package:cryptography/cryptography.dart';

import '../core/utilities/explained.dart';

class VaultException implements Explained {
  const VaultException(this.message);
  @override
  final String message;
  @override
  String toString() => message;
}

/// Encrypts records before they leave the device.
///
/// One password gives three unrelated secrets: the sign-in secret, which is all
/// Firebase ever receives, and the two keys here, which never leave the device.
class Vault {
  Vault._(this._recordKey, this._idKey);

  factory Vault.fromJson(Map<String, Object?> j) => Vault._(
    base64Decode(j['records']! as String),
    base64Decode(j['ids']! as String),
  );

  final List<int> _recordKey;
  final List<int> _idKey;
  late final _secret = SecretKey(_recordKey);
  static final _aes = AesGcm.with256bits();

  Map<String, Object?> toJson() => {
    'records': base64Encode(_recordKey),
    'ids': base64Encode(_idKey),
  };

  /// Deliberately slow, so that guessing passwords is slow too. Runs in the
  /// background to keep the screen responsive.
  static Future<(String signInSecret, Vault)> unlock(
    String email,
    String password,
  ) async {
    final keys = await Isolate.run(() => _derive(email, password));
    return (base64UrlEncode(keys[0]), Vault._(keys[1], keys[2]));
  }

  static Future<List<List<int>>> _derive(String email, String password) async {
    final salt = await Sha256().hash(
      utf8.encode('ironlog-sync-1|${email.trim().toLowerCase()}'),
    );
    final master = await Argon2id(
      parallelism: 1,
      memory: 19 * 1024,
      iterations: 2,
      hashLength: 32,
    ).deriveKeyFromPassword(password: password, nonce: salt.bytes);
    final hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 32);
    return [
      for (final use in ['sign-in', 'records', 'ids'])
        await (await hkdf.deriveKey(
          secretKey: master,
          nonce: salt.bytes,
          info: utf8.encode(use),
        )).extractBytes(),
    ];
  }

  /// The name a record gets online. Hides which day or kind it belongs to.
  Future<String> idFor(String kind, String key) async {
    final mac = await Hmac.sha256().calculateMac(
      utf8.encode('$kind|$key'),
      secretKey: SecretKey(_idKey),
    );
    return base64UrlEncode(mac.bytes.sublist(0, 18));
  }

  /// [id] and [changedAt] are sealed in, so they cannot be swapped or altered.
  Future<String> seal(String id, int changedAt, Object? content) async {
    final box = await _aes.encrypt(
      utf8.encode(jsonEncode(content)),
      secretKey: _secret,
      aad: utf8.encode('$id|$changedAt'),
    );
    return base64Encode(box.concatenation());
  }

  Future<Object?> open(String id, int changedAt, String sealed) async {
    try {
      final bytes = await _aes.decrypt(
        SecretBox.fromConcatenation(
          base64Decode(sealed),
          nonceLength: _aes.nonceLength,
          macLength: _aes.macAlgorithm.macLength,
        ),
        secretKey: _secret,
        aad: utf8.encode('$id|$changedAt'),
      );
      return jsonDecode(utf8.decode(bytes));
    } catch (_) {
      throw const VaultException(
        'A synced record could not be decrypted, so nothing was changed.',
      );
    }
  }
}
