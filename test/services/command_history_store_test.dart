import 'package:flutter_test/flutter_test.dart';
import 'package:lcr_demo/models.dart';
import 'package:lcr_demo/services/command_history_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('persists command IDs and updates the result for an attempt', () async {
    final store = CommandHistoryStore();
    const entry = CommandHistoryEntry(
      attemptId: 'attempt-1',
      deviceId: 'LCR-123',
      operation: 'START',
      commandId: 'command-123',
      timestamp: '2026-11-20T10:00:00.000',
      status: 'SENDING',
      detail: 'Đang gửi',
    );

    await store.add(entry);
    final updated = await store.update(
      entry.attemptId,
      status: 'UNKNOWN',
      detail: 'Mất phản hồi',
    );

    expect(updated, hasLength(1));
    expect(updated.single.commandId, entry.commandId);
    expect(updated.single.status, 'UNKNOWN');
    expect(updated.single.detail, 'Mất phản hồi');
    expect((await store.readAll()).single.deviceId, entry.deviceId);
  });
}
