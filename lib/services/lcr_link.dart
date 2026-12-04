import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models.dart';
import 'lcp_codec.dart';

/// Mức "thông điệp" giữa app và register (tương đương LcrSdk trong Android SDK).
abstract class LcrLink {
  Stream<LcpMessage> get messages;
  Stream<String> get closed;
  String get address;

  Future<void> open();
  Future<void> close();
  Future<void> readField(String field);
  Future<void> writeField(String field, String value);
  Future<void> sendCommand(LcrCommand command);
  Future<void> printPassThrough(Uint8List data);
  Future<void> requestStatus();
}

/// Mức "byte" (TCP hoặc Bluetooth SPP).
abstract class LcrTransport {
  Stream<Uint8List> get incoming;
  Stream<String> get closed;
  String get address;

  Future<void> open();
  Future<void> send(Uint8List data);
  Future<void> close();
}

class RealLink implements LcrLink {
  RealLink(this._transport, this._codec);

  final LcrTransport _transport;
  final LcpCodec _codec;
  final _msgs = StreamController<LcpMessage>.broadcast();
  final _closed = StreamController<String>.broadcast();
  StreamSubscription<Uint8List>? _inSub;
  StreamSubscription<String>? _closedSub;

  @override
  Stream<LcpMessage> get messages => _msgs.stream;
  @override
  Stream<String> get closed => _closed.stream;
  @override
  String get address => _transport.address;

  @override
  Future<void> open() async {
    _codec.reset();
    await _transport.open();
    _inSub = _transport.incoming.listen((chunk) {
      try {
        for (final m in _codec.decode(chunk)) {
          _msgs.add(m);
        }
      } catch (e) {
        _msgs.addError(e);
      }
    });
    _closedSub = _transport.closed.listen(_closed.add);
  }

  @override
  Future<void> close() async {
    await _inSub?.cancel();
    await _closedSub?.cancel();
    await _transport.close();
  }

  Future<void> _send(Uint8List bytes) async {
    if (bytes.isEmpty) return;
    await _transport.send(bytes);
  }

  @override
  Future<void> readField(String field) => _send(_codec.encodeFieldRead(field));
  @override
  Future<void> writeField(String field, String value) =>
      _send(_codec.encodeFieldWrite(field, value));
  @override
  Future<void> sendCommand(LcrCommand command) =>
      _send(_codec.encodeCommand(command));
  @override
  Future<void> printPassThrough(Uint8List data) =>
      _send(_codec.encodePassThroughPrint(data));
  @override
  Future<void> requestStatus() => _send(_codec.encodeStatusRead());
}

// ───────────────────────── Wi-Fi (TCP) ─────────────────────────

class TcpTransport implements LcrTransport {
  TcpTransport(this.host, this.port);

  final String host;
  final int port;
  Socket? _socket;
  bool _closing = false;
  final _in = StreamController<Uint8List>.broadcast();
  final _closed = StreamController<String>.broadcast();

  @override
  String get address => '$host:$port';
  @override
  Stream<Uint8List> get incoming => _in.stream;
  @override
  Stream<String> get closed => _closed.stream;

  @override
  Future<void> open() async {
    _closing = false;
    final s = await Socket.connect(host, port,
        timeout: const Duration(seconds: 8));
    s.setOption(SocketOption.tcpNoDelay, true);
    _socket = s;
    s.listen(
      (d) => _in.add(Uint8List.fromList(d)),
      onError: (Object e) {
        if (!_closing) _closed.add('Socket error: $e');
      },
      onDone: () {
        if (!_closing) _closed.add('Register đã đóng kết nối');
      },
      cancelOnError: true,
    );
  }

  @override
  Future<void> send(Uint8List data) async {
    final s = _socket;
    if (s == null) throw const LcrException('Socket chưa mở');
    s.add(data);
    await s.flush();
  }

  @override
  Future<void> close() async {
    _closing = true;
    try {
      await _socket?.close();
    } catch (_) {}
    _socket?.destroy();
    _socket = null;
  }
}

// ───────────────────── Bluetooth Classic (SPP) ─────────────────────

class BluetoothApi {
  static const MethodChannel _m = MethodChannel('lcr/bt');
  static const EventChannel _disc = EventChannel('lcr/bt/discovery');

  static Future<bool> ensurePermissions() async {
    final res = await [
      Permission.bluetoothConnect,
      Permission.bluetoothScan,
      Permission.locationWhenInUse,
    ].request();
    final connect = res[Permission.bluetoothConnect];
    final location = res[Permission.locationWhenInUse];
    return (connect?.isGranted ?? false) || (location?.isGranted ?? false);
  }

  static Future<bool> isEnabled() async =>
      (await _m.invokeMethod<bool>('isEnabled')) ?? false;

  static Future<void> requestEnable() => _m.invokeMethod<void>('requestEnable');

  static Future<List<BtDeviceInfo>> bondedDevices() async {
    final raw = await _m.invokeListMethod<dynamic>('bondedDevices') ?? [];
    return raw.map((e) {
      final m = e as Map;
      return BtDeviceInfo(name: '${m['name'] ?? ''}', address: '${m['address']}');
    }).toList();
  }

  static Stream<BtDeviceInfo> discovery() =>
      _disc.receiveBroadcastStream().map((e) {
        final m = e as Map;
        return BtDeviceInfo(
            name: '${m['name'] ?? ''}', address: '${m['address']}');
      });

  static Future<void> startDiscovery() => _m.invokeMethod<void>('startDiscovery');
  static Future<void> stopDiscovery() => _m.invokeMethod<void>('stopDiscovery');
}

class BluetoothTransport implements LcrTransport {
  BluetoothTransport(this.btAddress);

  final String btAddress;
  static const MethodChannel _m = MethodChannel('lcr/bt');
  static const EventChannel _data = EventChannel('lcr/bt/data');

  final _in = StreamController<Uint8List>.broadcast();
  final _closed = StreamController<String>.broadcast();
  StreamSubscription<dynamic>? _sub;
  bool _closing = false;

  @override
  String get address => btAddress;
  @override
  Stream<Uint8List> get incoming => _in.stream;
  @override
  Stream<String> get closed => _closed.stream;

  @override
  Future<void> open() async {
    _closing = false;
    _m.setMethodCallHandler((call) async {
      if (call.method == 'onClosed' && !_closing) {
        _closed.add('Liên kết Bluetooth đã đóng');
      }
    });
    _sub = _data.receiveBroadcastStream().listen((e) {
      if (e is Uint8List) _in.add(e);
    });
    try {
      await _m.invokeMethod<void>('connect', {'address': btAddress});
    } catch (e) {
      await _sub?.cancel();
      rethrow;
    }
  }

  @override
  Future<void> send(Uint8List data) =>
      _m.invokeMethod<void>('write', {'data': data});

  @override
  Future<void> close() async {
    _closing = true;
    await _sub?.cancel();
    try {
      await _m.invokeMethod<void>('disconnect');
    } catch (_) {}
  }
}
