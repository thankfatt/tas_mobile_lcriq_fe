import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../models.dart';

class AuthException implements Exception {
  const AuthException(
    this.message, {
    this.statusCode,
    this.unreachable = false,
  });

  final String message;
  final int? statusCode;

  /// true khi không liên lạc được với backend (mất mạng, timeout, sai host).
  final bool unreachable;

  @override
  String toString() => message;
}

class AuthUser {
  const AuthUser({
    required this.id,
    required this.username,
    required this.role,
    this.accessToken,
  });

  final int? id;
  final String username;
  final String role;
  final String? accessToken;

  factory AuthUser.fromJson(Map<String, dynamic> json, {String? accessToken}) {
    final id = json['id'];
    final username = json['username'];
    final role = json['role'];
    if ((id != null && id is! int) || username is! String || role is! String) {
      throw const AuthException('Thông tin tài khoản từ backend không hợp lệ');
    }
    return AuthUser(
      id: id as int?,
      username: username,
      role: role,
      accessToken: accessToken,
    );
  }
}

class RememberedCredentials {
  const RememberedCredentials({
    required this.identifier,
    required this.password,
  });

  final String identifier;
  final String password;
}

class AuthService {
  static const _tokenKey = 'lcr.auth.session_token';
  static const _rememberedIdentifierKey = 'lcr.auth.remembered_identifier';
  static const _rememberedPasswordKey = 'lcr.auth.remembered_password';
  static const _localTestUsername = 'admin';
  static const _localTestPassword = 'admin123';
  static const _localTestSessionToken = 'local-test-admin-session';

  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  final HttpClient _client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 8);

  Future<AuthUser?> restoreSession(ConnectionSettings settings) async {
    final token = await _storage.read(key: _tokenKey);
    if (token == null || token.isEmpty) return null;
    if (token == _localTestSessionToken) {
      if (kDebugMode) return _localTestUser;
      await _storage.delete(key: _tokenKey);
      return null;
    }
    try {
      final response = await _request(
        settings,
        'GET',
        '/api/v1/auth/me',
        token: token,
      );
      return AuthUser.fromJson(response, accessToken: token);
    } on AuthException catch (error) {
      if (error.statusCode == 401) {
        await _storage.delete(key: _tokenKey);
        return null;
      }
      rethrow;
    }
  }

  Future<RememberedCredentials?> readRememberedCredentials() async {
    final identifier = await _storage.read(key: _rememberedIdentifierKey);
    final password = await _storage.read(key: _rememberedPasswordKey);
    if (identifier == null || password == null) return null;
    return RememberedCredentials(identifier: identifier, password: password);
  }

  Future<AuthUser> login(
    ConnectionSettings settings,
    String identifier,
    String password, {
    required bool rememberPassword,
  }) async {
    // Luôn thử backend trước để tài khoản thật (kể cả tên "admin") được xác
    // thực bằng JWT. Tài khoản thử cục bộ chỉ dùng ở debug khi backend không
    // liên lạc được.
    final Map<String, dynamic> response;
    try {
      response = await _request(
        settings,
        'POST',
        '/api/v1/auth/token',
        body: {'username': identifier.trim(), 'password': password},
      );
    } on AuthException catch (error) {
      if (kDebugMode &&
          error.unreachable &&
          identifier.trim() == _localTestUsername &&
          password == _localTestPassword) {
        await _storage.write(key: _tokenKey, value: _localTestSessionToken);
        await _saveRememberedCredentials(
          identifier.trim(),
          password,
          rememberPassword,
        );
        return _localTestUser;
      }
      rethrow;
    }
    final token = response['access_token'];
    final username = response['username'];
    final role = response['role'];
    if (token is! String ||
        token.isEmpty ||
        username is! String ||
        role is! String) {
      throw const AuthException('Backend không trả phiên đăng nhập hợp lệ');
    }
    final user = AuthUser(
      id: null,
      username: username,
      role: role,
      accessToken: token,
    );
    await _storage.write(key: _tokenKey, value: token);
    await _saveRememberedCredentials(
      identifier.trim(),
      password,
      rememberPassword,
    );
    return user;
  }

  Future<void> register(
    ConnectionSettings settings, {
    required String username,
    required String phone,
    required String password,
  }) async {
    throw const AuthException(
      'Backend không hỗ trợ tự đăng ký; hãy yêu cầu ADMIN cấp tài khoản.',
    );
  }

  Future<void> requestPasswordReset(
    ConnectionSettings settings,
    String phone,
  ) async {
    throw const AuthException(
      'Backend hiện không hỗ trợ yêu cầu đặt lại mật khẩu.',
    );
  }

  Future<void> confirmPasswordReset(
    ConnectionSettings settings, {
    required String phone,
    required String code,
    required String newPassword,
  }) async {
    throw const AuthException('Backend hiện không hỗ trợ đặt lại mật khẩu.');
  }

  Future<void> logout(ConnectionSettings settings) async {
    await _storage.delete(key: _tokenKey);
  }

  Future<void> _saveRememberedCredentials(
    String identifier,
    String password,
    bool rememberPassword,
  ) async {
    if (rememberPassword) {
      await _storage.write(key: _rememberedIdentifierKey, value: identifier);
      await _storage.write(key: _rememberedPasswordKey, value: password);
    } else {
      await _storage.delete(key: _rememberedIdentifierKey);
      await _storage.delete(key: _rememberedPasswordKey);
    }
  }

  static const _localTestUser = AuthUser(
    id: 0,
    username: _localTestUsername,
    role: 'LOCAL_TEST',
  );

  Future<Map<String, dynamic>> _request(
    ConnectionSettings settings,
    String method,
    String path, {
    String? token,
    Map<String, Object?>? body,
  }) async {
    final uri = Uri(
      scheme: 'http',
      host: settings.serverHost,
      port: settings.serverPort,
      path: path,
    );
    try {
      final request = await _client.openUrl(method, uri);
      request.headers.contentType = ContentType.json;
      if (token != null) {
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      }
      if (body != null) request.write(jsonEncode(body));
      final response = await request.close().timeout(
        const Duration(seconds: 15),
      );
      final text = await utf8.decoder
          .bind(response)
          .join()
          .timeout(const Duration(seconds: 15));
      final decoded = jsonDecode(text);
      if (decoded is! Map<String, dynamic>) {
        throw const AuthException('Backend trả phản hồi không hợp lệ');
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final error = decoded['error'];
        final message = error is Map ? error['message'] : decoded['detail'];
        throw AuthException(
          message is String ? message : 'HTTP ${response.statusCode}',
          statusCode: response.statusCode,
        );
      }
      return decoded;
    } on AuthException {
      rethrow;
    } on TimeoutException {
      throw const AuthException(
        'Hết thời gian chờ phản hồi từ backend',
        unreachable: true,
      );
    } on SocketException catch (error) {
      throw AuthException(
        'Không kết nối được backend: ${error.message}',
        unreachable: true,
      );
    } on HttpException catch (error) {
      throw AuthException('Lỗi HTTP từ backend: ${error.message}');
    } on FormatException catch (error) {
      throw AuthException('Backend trả JSON không hợp lệ: ${error.message}');
    }
  }

  void close() => _client.close(force: true);
}
