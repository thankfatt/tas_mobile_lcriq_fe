import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../models.dart';

class BackendException implements Exception {
  const BackendException(
    this.message, {
    this.ambiguous = false,
    this.statusCode,
    this.code,
  });

  final String message;

  /// true khi request có thể đã tới thiết bị nhưng kết quả chưa rõ
  /// (timeout, mất kết nối, 5xx, COMMAND_OUTCOME_UNKNOWN...).
  final bool ambiguous;
  final int? statusCode;

  /// `error.code` trong envelope lỗi của BE (VALIDATION_ERROR, DEVICE_BUSY...).
  final String? code;

  /// Token thiếu/sai/hết hạn: cần đăng nhập lại.
  bool get isUnauthorized => statusCode == 401;

  @override
  String toString() {
    final details = <String>[
      ?code,
      if (statusCode != null) 'HTTP $statusCode',
    ];
    return details.isEmpty ? message : '$message (${details.join(', ')})';
  }
}

/// Lỗi mà BE từ chối trước khi gửi lệnh xuống thiết bị, nên chắc chắn lệnh
/// chưa được thực thi và có thể báo FAILED thay vì UNKNOWN.
const _notExecutedCodes = <String>{
  'VALIDATION_ERROR',
  'DEVICE_BUSY',
  'PENDING_DEVICE_REQUEST',
  'DEVICE_NOT_CONNECTED',
  'DEVICE_ACCESS_TIMEOUT',
  'DELIVERY_PRECONDITION_FAILED',
  'DEVICE_COMMAND_REJECTED',
};

bool _isDefinitelyNotExecuted(int status, String? code) {
  if (status == 401 || status == 403 || status == 404 || status == 422) {
    return true;
  }
  return code != null && _notExecutedCodes.contains(code);
}

class PythonBackendApi {
  PythonBackendApi(ConnectionSettings settings, {required this.accessToken})
    : _baseUri = Uri(
        scheme: 'http',
        host: settings.serverHost,
        port: settings.serverPort,
      ) {
    _client.connectionTimeout = const Duration(seconds: 5);
  }

  final Uri _baseUri;
  final String accessToken;
  final HttpClient _client = HttpClient();

  Future<void> checkServerHealth() async {
    final response = await _request('GET', '/health');
    if (response['api'] != 'UP') {
      throw const BackendException('Python server không báo trạng thái UP');
    }
  }

  Future<Map<String, dynamic>> readDashboard() async {
    return _request('GET', '/api/v1/dashboard');
  }

  Future<Map<String, dynamic>> readDeviceStatus() =>
      _request('GET', '/api/v1/device/status');

  Future<Map<String, dynamic>> readDeliveryDetails() =>
      _request('GET', '/api/v1/device/delivery-details');

  Future<List<Map<String, dynamic>>> readMeasurementSessions() async {
    final response = await _request(
      'GET',
      '/api/v1/measurements/sessions?skip=0&limit=100',
    );
    final items = response['items'];
    if (items is! List) {
      throw const BackendException(
        'Backend không trả danh sách measurement session hợp lệ',
      );
    }
    return items.map((entry) {
      if (entry is! Map<String, dynamic>) {
        throw const BackendException(
          'Backend trả một measurement session không hợp lệ',
        );
      }
      return entry;
    }).toList();
  }

  /// BE nhận Decimal tối đa 4 chữ số thập phân (PresetRequest); làm tròn
  /// để tránh lỗi 422 do sai số dấu phẩy động (vd 0.30000000000000004).
  Future<Map<String, dynamic>> setGrossPreset(double value) => _command(
    'POST',
    '/api/delivery/preset',
    {'value': double.parse(value.toStringAsFixed(4)), 'field_number': 5},
  );

  Future<Map<String, dynamic>> setProductId(int productId) => _command(
    'POST',
    '/api/v1/device/product-id',
    {'product_id': productId},
  );

  Future<Map<String, dynamic>> startDelivery() =>
      _command('POST', '/api/delivery/start', {});

  Future<Map<String, dynamic>> stopDelivery() =>
      _command('POST', '/api/delivery/stop');

  Future<Map<String, dynamic>> endDelivery() =>
      _command('POST', '/api/delivery/end');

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
      request.headers.set(
        HttpHeaders.authorizationHeader,
        'Bearer $accessToken',
      );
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
        // BE trả {"success": false, "error": {"code", "message"}, "meta": {...}}
        final error = decoded['error'];
        final message = error is Map ? error['message'] : decoded['detail'];
        final code = error is Map && error['code'] is String
            ? error['code'] as String
            : null;
        throw BackendException(
          message is String ? message : 'HTTP ${response.statusCode}',
          ambiguous: !_isDefinitelyNotExecuted(response.statusCode, code),
          statusCode: response.statusCode,
          code: code,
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
