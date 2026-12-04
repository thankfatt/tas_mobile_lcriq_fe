import 'dart:typed_data';

import '../models.dart';

/// Bộ mã hoá/giải mã giao thức LCP (Liquid Controls Protocol).
///
/// Đây là phần DUY NHẤT còn thiếu để app nói chuyện với register thật:
/// khung gói tin LCP (địa chỉ node, CRC-16, escape byte, mã field...) nằm trong
/// tài liệu "LCR API Internal Messages for LCR", KHÔNG nằm trong Android SDK
/// User Guide. Hãy viết một lớp implements [LcpCodec] rồi trả về nó ở
/// [createCodec] bên dưới.
abstract class LcpCodec {
  Uint8List encodeFieldRead(String fieldName);
  Uint8List encodeFieldWrite(String fieldName, String value);
  Uint8List encodeCommand(LcrCommand command);
  Uint8List encodePassThroughPrint(Uint8List data);

  /// Yêu cầu trạng thái thiết bị + switch. Trả về mảng rỗng nếu register tự đẩy.
  Uint8List encodeStatusRead();

  /// Nạp byte nhận được (có thể chưa đủ một khung), trả về các thông điệp đã đủ khung.
  List<LcpMessage> decode(Uint8List chunk);

  void reset();
}

LcpCodec createCodec() => const PendingLcpCodec();

class PendingLcpCodec implements LcpCodec {
  const PendingLcpCodec();

  Never _todo() => throw const LcrException(
      'LcpCodec chưa được cài đặt (lib/services/lcp_codec.dart). '
      'Hãy bật chế độ Simulator ở màn hình kết nối, hoặc viết codec LCP.');

  @override
  Uint8List encodeFieldRead(String fieldName) => _todo();
  @override
  Uint8List encodeFieldWrite(String fieldName, String value) => _todo();
  @override
  Uint8List encodeCommand(LcrCommand command) => _todo();
  @override
  Uint8List encodePassThroughPrint(Uint8List data) => _todo();
  @override
  Uint8List encodeStatusRead() => _todo();
  @override
  List<LcpMessage> decode(Uint8List chunk) => _todo();
  @override
  void reset() => _todo();
}
