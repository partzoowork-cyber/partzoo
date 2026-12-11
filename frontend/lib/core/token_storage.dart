import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

class TokenStorage {
  static const _secure = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  static const _kAccess = 'partzzo_access_token';
  static const _kRefresh = 'partzzo_refresh_token';
  static const _kRole = 'partzzo_role';
  static const _kUser = 'partzzo_user_json';

  static Future<void> _write(String key, String value) async {
    if (kIsWeb) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, value);
      return;
    }
    try {
      await _secure.write(key: key, value: value);
    } catch (_) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, value);
    }
  }

  static Future<String?> _read(String key) async {
    if (kIsWeb) {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(key);
    }
    try {
      return await _secure.read(key: key);
    } catch (_) {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(key);
    }
  }

  static Future<void> saveSession({
    required String accessToken,
    String? refreshToken,
    required String role,
    Map<String, dynamic>? user,
  }) async {
    await _write(_kAccess, accessToken);
    if (refreshToken != null && refreshToken.isNotEmpty) {
      await _write(_kRefresh, refreshToken);
    }
    await _write(_kRole, role.toLowerCase());
    if (user != null) {
      await _write(_kUser, json.encode(user));
    }
  }

  static Future<String?> getAccessToken() => _read(_kAccess);
  static Future<String?> getRefreshToken() => _read(_kRefresh);
  static Future<String?> getRole() => _read(_kRole);

  static Future<Map<String, dynamic>?> getUser() async {
    final raw = await _read(_kUser);
    if (raw == null || raw.isEmpty) return null;
    try {
      return json.decode(raw) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  static Future<void> clear() async {
    if (!kIsWeb) {
      try {
        await _secure.deleteAll();
      } catch (_) {}
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kAccess);
    await prefs.remove(_kRefresh);
    await prefs.remove(_kRole);
    await prefs.remove(_kUser);
  }
}
