import 'dart:async';
import 'dart:typed_data';

import '../models.dart';
import 'lcr_link.dart';

/// Register giả lập để chạy/thử giao diện trên điện thoại khi chưa có LCR.iQ.
class SimulatedLink implements LcrLink {
  final _msgs = StreamController<LcpMessage>.broadcast();
  final _closed = StreamController<String>.broadcast();
  Timer? _tick;

  double _preset = 0;
  double _qty = 0;
  double _flow = 0;
  DeviceState _state = DeviceState.idle;
  final SwitchState _switch = SwitchState.run;

  @override
  Stream<LcpMessage> get messages => _msgs.stream;
  @override
  Stream<String> get closed => _closed.stream;
  @override
  String get address => 'LCRIQ-f8-dc-7a-18-92-sim';

  @override
  Future<void> open() async {
    await Future<void>.delayed(const Duration(milliseconds: 900));
    _tick = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (_state != DeviceState.run) return;
      _flow = 95 + (DateTime.now().millisecond % 120) / 10;
      _qty += _flow / 60 * 0.5;
      if (_preset > 0 && _qty >= _preset) {
        _qty = _preset;
        _flow = 0;
        _state = DeviceState.idle;
        _msgs.add(DeviceStateMsg(_state));
      }
    });
  }

  @override
  Future<void> close() async {
    _tick?.cancel();
  }

  @override
  Future<void> readField(String field) async {
    final double v;
    switch (field.toUpperCase()) {
      case 'GROSSPRESET':
        v = _preset;
        break;
      case 'GROSSQTY':
        v = _qty;
        break;
      case 'FLOWRATE':
        v = _flow;
        break;
      default:
        return;
    }
    _msgs.add(FieldValueMsg(field.toUpperCase(), v.toStringAsFixed(2)));
  }

  @override
  Future<void> writeField(String field, String value) async {
    if (field.toUpperCase() == 'GROSSPRESET') {
      if (_state == DeviceState.run) {
        throw const LcrException('Không thể đặt preset khi đang giao hàng');
      }
      _preset = double.tryParse(value) ?? _preset;
    }
  }

  @override
  Future<void> sendCommand(LcrCommand command) async {
    switch (command) {
      case LcrCommand.run:
        if (_preset > 0 && _qty >= _preset) _qty = 0;
        _state = DeviceState.run;
        break;
      case LcrCommand.pause:
        _state = DeviceState.pause;
        _flow = 0;
        break;
      case LcrCommand.print:
      case LcrCommand.endDelivery:
        _state = DeviceState.idle;
        _flow = 0;
        break;
      default:
        break;
    }
    _msgs.add(DeviceStateMsg(_state));
  }

  @override
  Future<void> printPassThrough(Uint8List data) async {}

  @override
  Future<void> requestStatus() async {
    _msgs.add(DeviceStateMsg(_state));
    _msgs.add(SwitchStateMsg(_switch));
  }
}
