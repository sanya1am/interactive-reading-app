import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class StoredGuestSession {
  const StoredGuestSession({
    required this.refreshToken,
    required this.sessionExpiresAt,
  });

  final String refreshToken;
  final DateTime sessionExpiresAt;
}

class GuestSessionStorage {
  GuestSessionStorage(this._storage);

  static const _refreshTokenKey = 'guest_refresh_token';
  static const _sessionExpiresAtKey = 'guest_session_expires_at';

  final FlutterSecureStorage _storage;

  Future<StoredGuestSession?> read() async {
    final refreshToken = await _storage.read(key: _refreshTokenKey);
    final sessionExpiresAtRaw =
    await _storage.read(key: _sessionExpiresAtKey);

    if (refreshToken == null ||
        refreshToken.isEmpty ||
        sessionExpiresAtRaw == null ||
        sessionExpiresAtRaw.isEmpty) {
      return null;
    }

    final sessionExpiresAt = DateTime.tryParse(sessionExpiresAtRaw);

    if (sessionExpiresAt == null) {
      await clear();
      return null;
    }

    return StoredGuestSession(
      refreshToken: refreshToken,
      sessionExpiresAt: sessionExpiresAt.toUtc(),
    );
  }

  Future<void> write({
    required String refreshToken,
    required DateTime sessionExpiresAt,
  }) async {
    await Future.wait([
      _storage.write(
        key: _refreshTokenKey,
        value: refreshToken,
      ),
      _storage.write(
        key: _sessionExpiresAtKey,
        value: sessionExpiresAt.toUtc().toIso8601String(),
      ),
    ]);
  }

  Future<void> clear() async {
    await Future.wait([
      _storage.delete(key: _refreshTokenKey),
      _storage.delete(key: _sessionExpiresAtKey),
    ]);
  }
}