import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:get/get.dart';

/// Secure persistent storage for authentication tokens.
///
/// Tokens are stored in the platform keystore (Keychain / EncryptedSharedPrefs)
/// — never in SharedPreferences or SQLite. Plaintext passwords are never stored.
class SecureStorageService extends GetxService {
  static const _tokenKey = 'auth_access_token';
  static const _roleKey = 'auth_role';

  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  String? _memoryFallbackToken;

  Future<void> saveSession({
    required String token,
    required String role,
  }) async {
    _memoryFallbackToken = token;
    try {
      await _storage.write(key: _tokenKey, value: token);
      await _storage.write(key: _roleKey, value: role);
    } catch (_) {
      // Platform keystore unavailable (web/tests) — keep memory-only fallback.
    }
  }

  Future<String?> readToken() async {
    try {
      final stored = await _storage.read(key: _tokenKey);
      return stored ?? _memoryFallbackToken;
    } catch (_) {
      return _memoryFallbackToken;
    }
  }

  Future<String?> readRole() async {
    try {
      return await _storage.read(key: _roleKey);
    } catch (_) {
      return null;
    }
  }

  Future<void> clearSession() async {
    _memoryFallbackToken = null;
    try {
      await _storage.delete(key: _tokenKey);
      await _storage.delete(key: _roleKey);
    } catch (_) {}
  }
}
