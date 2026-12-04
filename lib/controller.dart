import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';
import 'services/command_history_store.dart';
import 'services/python_backend.dart';

class LcrController extends ChangeNotifier {
  // Keep uncertain keys longer than the server TTL to cover request transit.
  static const Duration _pendingCommandRetention = Duration(hours: 25);

  ConnectionSettings settings = const ConnectionSettings();
  LinkState deviceConnection = LinkState.disconnected;
  String deliveryState = 'UNKNOWN';
  double? grossQuantity;
  double? grossPreset;
  String? grossQuantityDisplay;
  String? grossPresetDisplay;
  String? currentTemperatureDisplay;
  String? lastDeliveryQuantityDisplay;
  String? lastDeliveryFlowDisplay;
  String? lastDeliveryStartReadingDisplay;
  String? lastDeliveryEndReadingDisplay;
  String? lastDeliveryStartTime;
  String? lastDeliveryEndTime;
  String? lastDeliveryAverageTemperatureDisplay;
  String? lastDeliveryProductNameDisplay;
  String? lastDeliveryProductCodeDisplay;
  String? lastDeliveryProductDescriptorDisplay;
  String? lastDeliverySaleNumberDisplay;
  String? deviceId;
  String dataQuality = 'UNKNOWN';
  DateTime? lastUpdated;
  String? lastError;
  bool commandInProgress = false;
  final List<String> logs = <String>[];
  List<CommandHistoryEntry> commandHistory = <CommandHistoryEntry>[];

  PythonBackendApi? _api;
  final CommandHistoryStore _commandHistoryStore = CommandHistoryStore();
  Timer? _pollTimer;
  bool _refreshing = false;

  bool get isConnected => deviceConnection == LinkState.connected;
  bool get isConnecting => deviceConnection == LinkState.connecting;
  bool get canStart =>
      isConnected && deliveryState == 'IDLE' && !commandInProgress;
  bool get canStop => isConnected && _deliveryActive && !commandInProgress;
  bool get canSetPreset =>
      isConnected && deliveryState == 'IDLE' && !commandInProgress;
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

  Future<int> clearPendingCommandIds() async {
    if (commandInProgress) {
      throw const BackendException('Không thể xóa ID khi đang gửi lệnh');
    }

    final preferences = await SharedPreferences.getInstance();
    final keysToRemove = preferences.getKeys().where((key) {
      const prefix = 'lcr.pending_command.';
      if (!key.startsWith(prefix)) return false;
      final pendingKey = key.endsWith('.created_at')
          ? key.substring(0, key.length - '.created_at'.length)
          : key;
      return pendingKey.endsWith('.START') ||
          pendingKey.endsWith('.PAUSE') ||
          pendingKey.endsWith('.END');
    }).toList();
    final idCount = keysToRemove
        .where((key) => !key.endsWith('.created_at'))
        .length;

    for (final key in keysToRemove) {
      await preferences.remove(key);
    }

    _log('Đã xóa $idCount ID lệnh đang giữ trên app');
    notifyListeners();
    return idCount;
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
    _pollTimer?.cancel();
    _api?.close();
    final api = PythonBackendApi(settings);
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
      _log('Backend và thiết bị đã phản hồi');
      _pollTimer = Timer.periodic(
        const Duration(seconds: 5),
        (_) => refreshData(),
      );
      notifyListeners();
    } catch (e) {
      api.close();
      if (identical(_api, api)) _api = null;
      deviceConnection = LinkState.error;
      _reportError('$e');
    }
  }

  Future<void> disconnect() async {
    _pollTimer?.cancel();
    _pollTimer = null;
    _api?.close();
    _api = null;
    deviceConnection = LinkState.disconnected;
    deliveryState = 'UNKNOWN';
    grossQuantity = null;
    grossPreset = null;
    grossQuantityDisplay = null;
    grossPresetDisplay = null;
    currentTemperatureDisplay = null;
    lastDeliveryQuantityDisplay = null;
    lastDeliveryFlowDisplay = null;
    lastDeliveryStartReadingDisplay = null;
    lastDeliveryEndReadingDisplay = null;
    lastDeliveryStartTime = null;
    lastDeliveryEndTime = null;
    lastDeliveryAverageTemperatureDisplay = null;
    lastDeliveryProductNameDisplay = null;
    lastDeliveryProductCodeDisplay = null;
    lastDeliveryProductDescriptorDisplay = null;
    lastDeliverySaleNumberDisplay = null;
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
    }
  }

  Future<void> _refreshDashboard(PythonBackendApi api) async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      final response = await api.readDashboard();
      final dashboard = _map(response['data'], 'data');
      final rawDeviceId = dashboard['device_id'];
      deviceId = rawDeviceId is String && rawDeviceId.trim().isNotEmpty
          ? rawDeviceId.trim()
          : null;
      final measurements = _map(dashboard['measurements'], 'measurements');
      final details = _map(dashboard['delivery_details'], 'delivery_details');
      final status = _map(dashboard['device_status'], 'device_status');
      final lastDelivery = _map(dashboard['last_delivery'], 'last_delivery');
      final quantityField = _field(measurements, 'gross_quantity');
      final presetField = _field(details, 'gross_preset');
      final delivery = status['delivery_state'];
      deliveryState = delivery is Map
          ? '${delivery['value'] ?? 'UNKNOWN'}'.toUpperCase()
          : 'UNKNOWN';
      grossQuantity = _number(quantityField?['value']);
      grossPreset = _number(presetField?['value']);
      grossQuantityDisplay = _display(quantityField, grossQuantity);
      grossPresetDisplay = _display(presetField, grossPreset);
      currentTemperatureDisplay = _displayField(
        _field(measurements, 'temperature'),
      );
      lastDeliveryQuantityDisplay = _displayField(
        _field(lastDelivery, 'gross_quantity'),
      );
      lastDeliveryFlowDisplay = _displayField(
        _field(lastDelivery, 'average_flow_rate'),
      );
      lastDeliveryStartReadingDisplay = _displayField(
        _field(lastDelivery, 'gross_start_reading'),
      );
      lastDeliveryEndReadingDisplay = _displayField(
        _field(lastDelivery, 'gross_end_reading'),
      );
      lastDeliveryStartTime = _displayField(_field(lastDelivery, 'start_time'));
      lastDeliveryEndTime = _displayField(_field(lastDelivery, 'end_time'));
      lastDeliveryAverageTemperatureDisplay = _displayField(
        _field(lastDelivery, 'average_temperature'),
      );
      lastDeliveryProductNameDisplay = _displayField(
        _field(lastDelivery, 'product_name'),
      );
      lastDeliveryProductCodeDisplay = _displayField(
        _field(lastDelivery, 'product_code'),
      );
      lastDeliveryProductDescriptorDisplay = _displayField(
        _field(lastDelivery, 'product_descriptor'),
      );
      lastDeliverySaleNumberDisplay = _displayField(
        _field(lastDelivery, 'sale_number'),
      );
      final meta = _map(response['meta'], 'meta');
      dataQuality = '${meta['data_quality'] ?? 'UNKNOWN'}'.toUpperCase();
      lastUpdated = DateTime.now();
      await _resolvePendingCommands();
    } finally {
      _refreshing = false;
    }
  }

  Future<void> _resolvePendingCommands() async {
    if (deviceId == null) return;
    final state = deliveryState.toUpperCase();
    final resolved = <String>[
      if (state == 'ACTIVE' || state == 'ACTIVE_NO_FLOW') 'START',
      if (state == 'ACTIVE_NO_FLOW' || state == 'IDLE') 'PAUSE',
      if (state == 'IDLE') 'END',
    ];
    for (final operation in resolved) {
      await _clearCommandId(operation);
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
    if (displayValue is String &&
        displayValue.isNotEmpty &&
        displayValue != 'UNKNOWN' &&
        displayValue != 'ERROR') {
      return displayValue;
    }
    return value?.toStringAsFixed(2);
  }

  static String? _displayField(Map<String, dynamic>? field) {
    final displayValue = field?['displayValue'];
    if (displayValue is String && displayValue.isNotEmpty) {
      if (displayValue.startsWith('UNKNOWN')) return 'Chưa xác định';
      if (displayValue == 'ERROR') return 'Lỗi đọc dữ liệu';
      return displayValue;
    }
    final value = field?['value'];
    if (value != null) return '$value';
    return null;
  }

  Future<void> setPreset(double value) =>
      _sendCommand('Set Gross Preset', (api, _) => api.setGrossPreset(value));

  Future<List<Map<String, dynamic>>> readSystemLogs() {
    final api = _api;
    final id = deviceId;
    if (api == null || !isConnected || id == null) {
      throw const BackendException('Chưa kết nối hoặc chưa đọc được Serial ID');
    }
    return api.readSystemLogs(id);
  }

  Future<List<Map<String, dynamic>>> readDeviceLogs() {
    final api = _api;
    final id = deviceId;
    if (api == null || !isConnected || id == null) {
      throw const BackendException('Chưa kết nối hoặc chưa đọc được Serial ID');
    }
    return api.readDeviceLogs(id);
  }

  Future<void> startDelivery() => _sendCommand(
    'START',
    (api, commandId) => api.startDelivery(commandId!),
    commandOperation: 'START',
  );

  Future<void> stopDelivery() => _sendCommand(
    'STOP',
    (api, commandId) => api.stopDelivery(commandId!),
    commandOperation: 'PAUSE',
  );

  Future<void> pauseDelivery() => _sendCommand(
    'PAUSE',
    (api, commandId) => api.pauseDelivery(commandId!),
    commandOperation: 'PAUSE',
  );

  Future<void> endDelivery() => _sendCommand(
    'END',
    (api, commandId) => api.endDelivery(commandId!),
    commandOperation: 'END',
  );

  String _pendingCommandIdKey(String operation) {
    final id = deviceId;
    if (id == null || id.isEmpty) {
      throw const BackendException('Chưa đọc được Serial ID của thiết bị');
    }
    return 'lcr.pending_command.${Uri.encodeComponent(id)}.$operation';
  }

  Future<String> _commandIdFor(String operation) async {
    final preferences = await SharedPreferences.getInstance();
    final key = _pendingCommandIdKey(operation);
    final createdAtKey = '$key.created_at';
    final now = DateTime.now().millisecondsSinceEpoch;
    final existingId = preferences.getString(key);
    final createdAt = preferences.getInt(createdAtKey);
    if (existingId != null &&
        createdAt != null &&
        now - createdAt <= _pendingCommandRetention.inMilliseconds) {
      return existingId;
    }

    await preferences.remove(key);
    await preferences.remove(createdAtKey);
    final commandId = _newCommandId();
    await preferences.setInt(createdAtKey, now);
    await preferences.setString(key, commandId);
    return commandId;
  }

  Future<void> _clearCommandId(String operation) async {
    final preferences = await SharedPreferences.getInstance();
    final key = _pendingCommandIdKey(operation);
    await preferences.remove(key);
    await preferences.remove('$key.created_at');
  }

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
    Future<Map<String, dynamic>> Function(
      PythonBackendApi api,
      String? commandId,
    )
    command, {
    String? commandOperation,
  }) async {
    final api = _api;
    if (api == null || !isConnected || commandInProgress) return;
    commandInProgress = true;
    lastError = null;
    _log('Gửi lệnh $label');
    notifyListeners();
    String? commandId;
    String? historyAttemptId;
    var requestMayHaveReachedBackend = false;
    try {
      if (commandOperation != null) {
        final commandDeviceId = deviceId;
        if (commandDeviceId == null) {
          throw const BackendException('Chưa đọc được Serial ID của thiết bị');
        }
        commandId = await _commandIdFor(commandOperation);
        historyAttemptId = _newCommandId();
        commandHistory = await _commandHistoryStore.add(
          CommandHistoryEntry(
            attemptId: historyAttemptId,
            deviceId: commandDeviceId,
            operation: label,
            commandId: commandId,
            timestamp: DateTime.now().toIso8601String(),
            status: 'SENDING',
            detail: 'Đang gửi yêu cầu đến Python backend',
          ),
        );
        notifyListeners();
      }
      requestMayHaveReachedBackend = true;
      final result = await command(api, commandId);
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
      if (commandOperation != null && !outcomeUnknown) {
        await _clearCommandId(commandOperation);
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
      if (commandOperation != null &&
          commandId != null &&
          requestMayHaveReachedBackend &&
          !ambiguous) {
        await _clearCommandId(commandOperation);
      }
      _reportError('$label thất bại: $e');
      if (requestMayHaveReachedBackend) await refreshData();
    } finally {
      commandInProgress = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _api?.close();
    super.dispose();
  }
}
