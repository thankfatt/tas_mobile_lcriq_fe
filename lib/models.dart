enum ConnectionType { wifi, bluetooth }

extension ConnectionTypeX on ConnectionType {
  String get label => this == ConnectionType.wifi ? 'Wifi' : 'Bluetooth';
}

enum LinkState { disconnected, connecting, connected, error }

extension LinkStateX on LinkState {
  String get label => name.toUpperCase();
}

enum DeviceState { unknown, idle, run, pause, calibrate }

extension DeviceStateX on DeviceState {
  String get label =>
      this == DeviceState.unknown ? '-' : 'STATE_${name.toUpperCase()}';
}

enum SwitchState { unknown, run, calibrate }

extension SwitchStateX on SwitchState {
  String get label =>
      this == SwitchState.unknown ? '-' : 'SWITCH_${name.toUpperCase()}';
}

/// Tương ứng enum LCR_COMMAND trong SDK (mục 6.3 của tài liệu).
enum LcrCommand { aux, calibrate, endDelivery, pause, print, run, shift }

class LcrException implements Exception {
  const LcrException(this.message);
  final String message;
  @override
  String toString() => message;
}

String fmtQty(double? v, String unit) =>
    v == null ? '-' : '${v.toStringAsFixed(2)} $unit';

class BtDeviceInfo {
  const BtDeviceInfo({
    required this.name,
    required this.address,
    this.description = '',
  });

  final String name;
  final String address;
  final String description;

  factory BtDeviceInfo.fromJson(Map<String, dynamic> j) => BtDeviceInfo(
        name: '${j['name'] ?? ''}',
        address: '${j['baddr'] ?? j['address'] ?? ''}',
        description: '${j['description'] ?? ''}',
      );

  String get displayName => name.isEmpty ? address : name;
}

class ConnectionSettings {
  const ConnectionSettings({
    this.serverHost = '10.0.2.2',
    this.serverPort = 5001,
  });

  final String serverHost;
  final int serverPort;

  ConnectionSettings copyWith({
    String? serverHost,
    int? serverPort,
  }) =>
      ConnectionSettings(
        serverHost: serverHost ?? this.serverHost,
        serverPort: serverPort ?? this.serverPort,
      );
}

class CommandHistoryEntry {
      const CommandHistoryEntry({
        required this.attemptId,
        required this.deviceId,
        required this.operation,
        required this.commandId,
        required this.timestamp,
        required this.status,
        required this.detail,
      });

      final String attemptId;
      final String deviceId;
      final String operation;
      final String commandId;
      final String timestamp;
      final String status;
      final String detail;

      CommandHistoryEntry copyWith({String? status, String? detail}) =>
          CommandHistoryEntry(
            attemptId: attemptId,
            deviceId: deviceId,
            operation: operation,
            commandId: commandId,
            timestamp: timestamp,
            status: status ?? this.status,
            detail: detail ?? this.detail,
          );

      Map<String, Object?> toJson() => {
        'attempt_id': attemptId,
        'device_id': deviceId,
        'operation': operation,
        'command_id': commandId,
        'timestamp': timestamp,
        'status': status,
        'detail': detail,
      };

      factory CommandHistoryEntry.fromJson(Map<String, dynamic> json) =>
          CommandHistoryEntry(
            attemptId: json['attempt_id'] as String,
            deviceId: json['device_id'] as String,
            operation: json['operation'] as String,
            commandId: json['command_id'] as String,
            timestamp: json['timestamp'] as String,
            status: json['status'] as String,
            detail: json['detail'] as String,
          );
}

/// Thông điệp đã giải mã từ register.
abstract class LcpMessage {
  const LcpMessage();
}

class FieldValueMsg extends LcpMessage {
  const FieldValueMsg(this.field, this.value);
  final String field;
  final String value;
}

class DeviceStateMsg extends LcpMessage {
  const DeviceStateMsg(this.state);
  final DeviceState state;
}

class SwitchStateMsg extends LcpMessage {
  const SwitchStateMsg(this.state);
  final SwitchState state;
}
