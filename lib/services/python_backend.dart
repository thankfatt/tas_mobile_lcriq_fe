import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../models.dart';

class BackendException implements Exception {
  const BackendException(this.message, {this.ambiguous = false});

  final String message;
  final bool ambiguous;

  @override
  String toString() => message;
}

class PythonBackendApi {
  PythonBackendApi(ConnectionSettings settings)
    : _baseUri = Uri(
        scheme: 'http',
        host: settings.serverHost,
        port: settings.serverPort,
      ) {
    _client.connectionTimeout = const Duration(seconds: 5);
  }

  final Uri _baseUri;
  final HttpClient _client = HttpClient();

  Future<void> checkServerHealth() async {
    final response = await _request('GET', '/health');
    if (response['api'] != 'UP') {
      throw const BackendException('Python server không báo trạng thái UP');
    }
  }

  Future<Map<String, dynamic>> readDashboard() async {
    return _request('GET', '/api/v1/device/dashboard');
  }

  Future<List<Map<String, dynamic>>> readSystemLogs(String deviceId) =>
      _readLogs('system', deviceId);

  Future<List<Map<String, dynamic>>> readDeviceLogs(String deviceId) =>
      _readLogs('device', deviceId);

  Future<List<Map<String, dynamic>>> _readLogs(
    String logType,
    String deviceId,
  ) async {
    final path =
        '/api/v1/logs/$logType?device_id=${Uri.encodeQueryComponent(deviceId)}';
    final response = await _request('GET', path);
    final data = response['data'];
    if (data is! List) {
      throw const BackendException('Backend trả danh sách log không hợp lệ');
    }
    return data.map((entry) {
      if (entry is! Map<String, dynamic>) {
        throw const BackendException(
          'Backend trả một bản ghi log không hợp lệ',
        );
      }
      return entry;
    }).toList();
  }

  Future<Map<String, dynamic>> setGrossPreset(double value) => _command(
    'POST',
    '/api/delivery/preset',
    {'value': value, 'field_number': 5},
  );

  Future<Map<String, dynamic>> startDelivery(String commandId) =>
      _command('POST', '/api/delivery/start', {'command_id': commandId});

  Future<Map<String, dynamic>> stopDelivery(String commandId) =>
      _command('POST', '/api/delivery/stop', {'command_id': commandId});

  Future<Map<String, dynamic>> pauseDelivery(String commandId) =>
      _command('POST', '/api/delivery/pause', {'command_id': commandId});

  Future<Map<String, dynamic>> endDelivery(String commandId) =>
      _command('POST', '/api/delivery/end', {'command_id': commandId});

  Future<Map<String, dynamic>> _command(
    String method,
    String path, [
    Map<String, dynamic>? body,
  ]) async {
    return _request(method, path, body);
  }

  Future<Map<String, dynamic>> _request(
    String method,
    String path, [
    Map<String, dynamic>? body,
  ]) async {
    try {
      final request = await _client.openUrl(method, _baseUri.resolve(path));
      request.headers.contentType = ContentType.json;
      if (body != null) request.write(jsonEncode(body));

      final response = await request.close().timeout(
        const Duration(seconds: 60),
      );
      final text = await utf8.decoder
          .bind(response)
          .join()
          .timeout(const Duration(seconds: 60));
      final decoded = jsonDecode(text);
      if (decoded is! Map<String, dynamic>) {
        throw const BackendException(
          'Backend trả về JSON không đúng định dạng',
        );
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final error = decoded['error'];
        final message = error is Map ? error['message'] : null;
        throw BackendException(
          '${message ?? 'HTTP ${response.statusCode}'}',
          ambiguous: true,
        );
      }
      return decoded;
    } on BackendException {
      rethrow;
    } on TimeoutException {
      throw const BackendException(
        'Hết thời gian chờ phản hồi từ Python server',
        ambiguous: true,
      );
    } on SocketException catch (e) {
      throw BackendException(
        'Không kết nối được Python server: ${e.message}',
        ambiguous: true,
      );
    } on HttpException catch (e) {
      throw BackendException(
        'Lỗi HTTP từ Python server: ${e.message}',
        ambiguous: true,
      );
    } on FormatException catch (e) {
      throw BackendException(
        'Python server trả JSON không hợp lệ: ${e.message}',
        ambiguous: true,
      );
    }
  }

  void close() {
    _client.close(force: true);
  }
}
