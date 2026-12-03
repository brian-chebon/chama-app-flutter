import 'dart:convert';

import 'package:chama_ledger/features/auth/data/auth_dtos.dart';
import 'package:chama_ledger/features/auth/domain/auth.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Keeps the session in the Android Keystore or iOS Keychain, through flutter_secure_storage.
final class SecureSessionStore implements SessionStore {
  new([this._storage = const FlutterSecureStorage()]);

  final FlutterSecureStorage _storage;

  static const _key = 'session';

  /// A value that can't be read (a backup restored to another phone, whose Keystore can't decrypt it, or an older app
  /// version's format) counts as signed out and is removed, so the person just signs in again.
  @override
  Future<Session?> read() async {
    try {
      final value = await _storage.read(key: _key);
      if (value == null) {
        return null;
      }

      return SessionDto.fromJson(jsonDecode(value) as Map<String, dynamic>).toDomain();
    } on Object {
      await clear();
      return null;
    }
  }

  @override
  Future<void> write(Session session) => _storage.write(key: _key, value: jsonEncode(SessionDto.fromDomain(session)));

  @override
  Future<void> clear() async {
    try {
      await _storage.delete(key: _key);
    } on Object {
      // Nothing more to do: the next read fails the same way and counts as signed out.
    }
  }
}
