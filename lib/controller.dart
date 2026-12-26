import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';
import 'services/command_history_store.dart';
import 'services/python_backend.dart';

class LcrController extends ChangeNotifier {
  ConnectionSettings settings = const ConnectionSettings();
  LinkState deviceConnection = LinkState.disconnected;
  String deliveryState = 'UNKNOWN';
  double? grossQuantity;
  double? grossPreset;
  String? grossQuantityDisplay;
  String? grossPresetDisplay;
  String? currentTemperatureDisplay;
  LatestTransaction? latestTransaction;
  String? deviceId;
  String dataQuality = 'UNKNOWN';
  DateTime? lastUpdated;
  String? lastError;
  bool commandInProgress = false;
  final List<String> logs = <String>[];
  List<CommandHistoryEntry> commandHistory = <CommandHistoryEntry>[];

  /// Được gọi khi BE trả 401 (token hết hạn/không hợp lệ) để UI quay về login.
  VoidCallback? onSessionExpired;

  String? _accessToken;
  String? _role;
  PythonBackendApi? _api;
  final CommandHistoryStore _commandHistoryStore = CommandHistoryStore();
  bool _refreshing = false;

  bool get isConnected => deviceConnection == LinkState.connected;
  bool get isConnecting => deviceConnection == LinkState.connecting;
  bool get isAdmin => _accessToken != null && _role == 'ADMIN';
  bool get canStart =>
      isAdmin && isConnected && deliveryState == 'IDLE' && !commandInProgress;
  bool get canStop =>
      isAdmin && isConnected && _deliveryActive && !commandInProgress;
  bool get canSetPreset =>
      isAdmin && isConnected && deliveryState == 'IDLE' && !commandInProgress;
  bool get canSelectProduct =>
      isAdmin && isConnected && deliveryState == 'IDLE' && !commandInProgress;
  bool get canEnd => canStop;
  bool get _deliveryActive =>
      deliveryState == 'ACTIVE' || deliveryState == 'ACTIVE_NO_FLOW';

  String get title => 'LCRiQ Reader';

  Future<void> loadSettings() async {
    final preferences = await SharedPreferences.getInstance();
    settings = ConnectionSettings(
      serverHost: preferences.getString('serverHost') ?? '10.0.2.2',
      serverPort: preferences.getInt('serverPort') ?? 5001,
    );
    commandHistory = await _commandHistoryStore.readAll();
    notifyListeners();
  }

  Future<void> refreshCommandHistory() async {
    commandHistory = await _commandHistoryStore.readAll();
    notifyListeners();
  }

  void setAuthSession({String? accessToken, String? role}) {
    _accessToken = accessToken;
    _role = role;
    notifyListeners();
  }

  Future<void> applySettings(ConnectionSettings value) async {
    if (isConnected || isConnecting) {
      throw const BackendException('Hãy ngắt kết nối trước khi đổi server');
    }
    settings = value;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString('serverHost', value.serverHost);
    await preferences.setInt('serverPort', value.serverPort);
    _log('Đã lưu Python server ${value.serverHost}:${value.serverPort}');
    notifyListeners();
  }

  /// Trả true nếu [error] là 401 và đã yêu cầu UI đăng nhập lại.
  bool _handleUnauthorized(Object error) {
    if (error is BackendException && error.isUnauthorized) {
      _log('Phiên đăng nhập đã hết hạn, cần đăng nhập lại');
      onSessionExpired?.call();
      return true;
    }
    return false;
  }

  String _timestamp() {
    final now = DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(now.hour)}:${two(now.minute)}:${two(now.second)}';
  }

  void _log(String message) {
    logs.add('${_timestamp()}  $message');
    if (logs.length > 300) logs.removeRange(0, logs.length - 300);
  }

  void _reportError(String message) {
    lastError = message;
    _log('Lỗi: $message');
    notifyListeners();
  }

  Future<void> connect() async {
    if (isConnected || isConnecting) return;
    final accessToken = _accessToken;
    if (accessToken == null || accessToken.isEmpty) {
      deviceConnection = LinkState.error;
      _reportError(
        'Tài khoản kiểm thử cục bộ không có phiên Backend. '
        'Hãy đăng nhập bằng tài khoản do Backend cấp.',
      );
      return;
    }
    _api?.close();
    final api = PythonBackendApi(settings, accessToken: accessToken);
    _api = api;
    deviceConnection = LinkState.connecting;
    deviceId = null;
    lastError = null;
    _log(
      'Đang kết nối Python server ${settings.serverHost}:${settings.serverPort}',
    );
    notifyListeners();

    try {
      await api.checkServerHealth();
      await _refreshDashboard(api);
      deviceConnection = LinkState.connected;
      _log('Backend và thiết bị đã phản hồi; dùng REFRESH để đọc lại');
      notifyListeners();
    } catch (e) {
      api.close();
      if (identical(_api, api)) _api = null;
      deviceConnection = LinkState.error;
      _reportError('$e');
      _handleUnauthorized(e);
    }
  }

  Future<void> disconnect() async {
    _api?.close();
    _api = null;
    deviceConnection = LinkState.disconnected;
    deliveryState = 'UNKNOWN';
    grossQuantity = null;
    grossPreset = null;
    grossQuantityDisplay = null;
    grossPresetDisplay = null;
    currentTemperatureDisplay = null;
    latestTransaction = null;
    deviceId = null;
    dataQuality = 'UNKNOWN';
    lastUpdated = null;
    lastError = null;
    _log('Đã ngắt kết nối với Python server');
    notifyListeners();
  }

  Future<void> refreshData() async {
    final api = _api;
    if (api == null || _refreshing) return;
    try {
      await _refreshDashboard(api);
      if (deviceConnection != LinkState.connected) {
        deviceConnection = LinkState.connected;
        _log('Đã khôi phục kết nối tới thiết bị');
      }
      lastError = null;
      notifyListeners();
    } catch (e) {
      deviceConnection = LinkState.error;
      _reportError('$e');
      _handleUnauthorized(e);
    }
  }

  Future<void> _refreshDashboard(PythonBackendApi api) async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      final response = await api.readDashboard();
      final dashboard = _map(response['data'], 'data');
      final device = _map(dashboard['device'], 'device');
      final identity = _map(device['identity'], 'device.identity');
      final measurements = _map(dashboard['measurements'], 'measurements');
      final status = _map(dashboard['status'], 'status');
      final delivery = _map(dashboard['delivery'], 'delivery');
      final deliveryStatus = _map(
        delivery['delivery_status'],
        'delivery.delivery_status',
      );
      final transaction = delivery['latest_transaction'];
      latestTransaction = transaction == null
          ? null
          : LatestTransaction.fromJson(
              _map(transaction, 'delivery.latest_transaction'),
            );
      final productId = identity['product_id'];
      final productName = identity['product_name'];
      deviceId = productId == null && productName == null
          ? 'LCR.iQ'
          : '${productName ?? 'LCR.iQ'} #${productId ?? '—'}';

      final quantityField = _field(measurements, 'gross_quantity');
      grossQuantity = _number(quantityField?['value']);
      grossQuantityDisplay = _display(quantityField, grossQuantity);
      currentTemperatureDisplay = _displayField(
        _field(measurements, 'temperature'),
      );
      final preset = _map(measurements['preset'], 'measurements.preset');
      final presetValue = preset['gross_value'];
      grossPreset = _number(presetValue);
      grossPresetDisplay = _display({
        'value': presetValue,
        'unit': preset['unit'],
      }, grossPreset);

      final isDeliveryActive = deliveryStatus['delivery_active'];
      final isFlowActive = deliveryStatus['flow_active'];
      if (isDeliveryActive is! bool || isFlowActive is! bool) {
        deliveryState = 'UNKNOWN';
      } else if (deliveryStatus['beginning'] == true) {
        deliveryState = 'STARTING';
      } else if (deliveryStatus['queued'] == true) {
        deliveryState = 'QUEUED';
      } else if (isDeliveryActive && isFlowActive) {
        deliveryState = 'ACTIVE';
      } else if (isDeliveryActive) {
        deliveryState = 'ACTIVE_NO_FLOW';
      } else {
        deliveryState = 'IDLE';
      }

      dataQuality = '${status['data_quality'] ?? 'UNKNOWN'}'.toUpperCase();
      lastUpdated = DateTime.now();
    } finally {
      _refreshing = false;
    }
  }

  static Map<String, dynamic>? _field(Map<String, dynamic> data, String name) {
    final field = data[name];
    return field is Map<String, dynamic> ? field : null;
  }

  static Map<String, dynamic> _map(Object? value, String field) {
    if (value is Map<String, dynamic>) return value;
    throw BackendException('Dashboard thiếu object "$field"');
  }

  static double? _number(Object? value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value);
    return null;
  }

  static String? _display(Map<String, dynamic>? field, double? value) {
    final displayValue = field?['displayValue'];
    final text =
        displayValue is String &&
            displayValue.isNotEmpty &&
            displayValue != 'UNKNOWN' &&
            displayValue != 'ERROR'
        ? displayValue
        : value?.toStringAsFixed(2);
    return _withUnit(text, field?['unit']);
  }

  static String? _displayField(Map<String, dynamic>? field) {
    final displayValue = field?['displayValue'];
    if (displayValue is String && displayValue.isNotEmpty) {
      if (displayValue.startsWith('UNKNOWN')) return 'Chưa xác định';
      if (displayValue == 'ERROR') return 'Lỗi đọc dữ liệu';
      return _withUnit(displayValue, field?['unit']);
    }
    final value = field?['value'];
    if (value != null) return _withUnit('$value', field?['unit']);
    return null;
  }

  static String? _withUnit(String? value, Object? unit) {
    if (value == null) return null;
    return unit is String && unit.isNotEmpty ? '$value $unit' : value;
  }

  Future<void> setPreset(double value) =>
      _sendCommand('Set Gross Preset', (api) => api.setGrossPreset(value));

  Future<void> setProductId(int productId) =>
      _sendCommand('Select Product', (api) => api.setProductId(productId));

  Future<List<Map<String, dynamic>>> readMeasurementSessions() async {
    final api = _api;
    if (api == null) {
      throw const BackendException(
        'Hãy kết nối Backend trước khi xem measurement session',
      );
    }
    try {
      return await api.readMeasurementSessions();
    } catch (error) {
      _handleUnauthorized(error);
      rethrow;
    }
  }

  Future<void> startDelivery() =>
      _sendCommand('START', (api) => api.startDelivery(), recordHistory: true);

  Future<void> stopDelivery() =>
      _sendCommand('STOP', (api) => api.stopDelivery(), recordHistory: true);

  Future<void> endDelivery() =>
      _sendCommand('END', (api) => api.endDelivery(), recordHistory: true);

  static String _newCommandId() {
    final bytes = List<int>.generate(16, (_) => Random.secure().nextInt(256));
    bytes[6] = (bytes[6] & 0x0F) | 0x40;
    bytes[8] = (bytes[8] & 0x3F) | 0x80;
    final hex = bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
        '${hex.substring(20)}';
  }

  Future<void> _sendCommand(
    String label,
    Future<Map<String, dynamic>> Function(PythonBackendApi api) command, {
    bool recordHistory = false,
  }) async {
    final api = _api;
    if (api == null || !isConnected || commandInProgress) return;
    commandInProgress = true;
    lastError = null;
    _log('Gửi lệnh $label');
    notifyListeners();
    String? historyAttemptId;
    var requestMayHaveReachedBackend = false;
    try {
      if (recordHistory) {
        final commandDeviceId = deviceId;
        if (commandDeviceId == null) {
          throw const BackendException('Chưa đọc được thông tin thiết bị');
        }
        historyAttemptId = _newCommandId();
        commandHistory = await _commandHistoryStore.add(
          CommandHistoryEntry(
            attemptId: historyAttemptId,
            deviceId: commandDeviceId,
            operation: label,
            commandId: historyAttemptId,
            timestamp: DateTime.now().toIso8601String(),
            status: 'SENDING',
            detail: 'Đang gửi yêu cầu đến Python backend',
          ),
        );
        notifyListeners();
      }
      requestMayHaveReachedBackend = true;
      final result = await command(api);
      final state = result['state'];
      final message = result['message'];
      final stateName = '$state'.toUpperCase();
      final outcomeUnknown = stateName == 'UNKNOWN' || stateName == 'QUEUED';
      final resultDetail =
          '${message ?? state ?? 'Backend đã nhận lệnh'}'
          '${state == null ? '' : ' [$state]'}';
      if (historyAttemptId != null) {
        commandHistory = await _commandHistoryStore.update(
          historyAttemptId,
          status: outcomeUnknown
              ? 'UNKNOWN'
              : result['success'] == false
              ? 'FAILED'
              : 'ACKNOWLEDGED',
          detail: resultDetail,
        );
        notifyListeners();
      }
      if (outcomeUnknown || result['success'] == false) {
        _reportError(
          '$label: ${message ?? 'Backend chưa xác nhận kết quả'}'
          '${state == null ? '' : ' [$state]'}',
        );
      } else {
        _log('$label: $resultDetail');
      }
      await refreshData();
    } catch (e) {
      final ambiguous = e is! BackendException || e.ambiguous;
      if (historyAttemptId != null) {
        try {
          commandHistory = await _commandHistoryStore.update(
            historyAttemptId,
            status: ambiguous ? 'UNKNOWN' : 'FAILED',
            detail: '$e',
          );
          notifyListeners();
        } catch (historyError) {
          _log('Không thể cập nhật lịch sử lệnh: $historyError');
        }
      }
      _reportError('$label thất bại: $e');
      if (_handleUnauthorized(e)) return;
      final mayHaveExecuted = e is! BackendException || e.ambiguous;
      if (requestMayHaveReachedBackend && mayHaveExecuted) await refreshData();
    } finally {
      commandInProgress = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _api?.close();
    super.dispose();
  }
}
