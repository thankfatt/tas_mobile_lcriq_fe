import 'package:material_ui/material_ui.dart';

import '../controller.dart';
import '../models.dart';

class CommandHistoryPage extends StatelessWidget {
  const CommandHistoryPage({super.key, required this.c});

  final LcrController c;

  Future<void> _clearPendingIds(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xóa command_id đang giữ?'),
        content: const Text(
          'Thao tác này chỉ xóa ID lưu trên app, không hủy lệnh hoặc xóa '
          'bản ghi ở Python backend. Lần gửi sau sẽ tạo ID mới và backend '
          'có thể xem đó là một lệnh mới để gửi tới thiết bị. Chỉ tiếp tục '
          'sau khi đã xác minh trạng thái thực tế của LCRiQ.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('HỦY'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('XÓA ID'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    try {
      final count = await c.clearPendingCommandIds();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            count == 0
                ? 'Không có command_id đang chờ'
                : 'Đã xóa $count command_id lưu trên app',
          ),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Không thể xóa command_id: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: colors.primary,
        foregroundColor: colors.onPrimary,
        title: const Text('Lịch sử lệnh'),
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: c,
          builder: (context, _) => ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                elevation: 0,
                color: colors.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    'Lịch sử được lưu trên app. Trạng thái “BE đã phản hồi” '
                    'không đồng nghĩa thiết bị chắc chắn đã thực hiện lệnh. '
                    'Xóa ID không xóa lệnh đã ghi ở backend.',
                    style: TextStyle(color: colors.onErrorContainer),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: c.commandInProgress
                      ? null
                      : () => _clearPendingIds(context),
                  icon: const Icon(Icons.delete_sweep_outlined),
                  label: const Text('XÓA COMMAND_ID ĐANG GIỮ'),
                ),
              ),
              const SizedBox(height: 8),
              if (c.commandHistory.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 32),
                  child: Center(child: Text('Chưa có lệnh START / STOP / END')),
                )
              else
                for (final entry in c.commandHistory)
                  _HistoryCard(entry: entry),
            ],
          ),
        ),
      ),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({required this.entry});

  final CommandHistoryEntry entry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final statusColor = switch (entry.status) {
      'UNKNOWN' || 'SENDING' => colors.tertiary,
      'FAILED' => colors.error,
      _ => colors.primary,
    };
    final localTime =
        DateTime.tryParse(entry.timestamp)?.toLocal().toString() ??
        entry.timestamp;

    return Card(
      elevation: 0,
      color: colors.surfaceContainerLow,
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    entry.operation,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                Text(
                  _statusLabel(entry.status),
                  style: TextStyle(
                    color: statusColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(localTime, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 8),
            _HistoryValue(label: 'Thiết bị', value: entry.deviceId),
            _HistoryValue(label: 'command_id', value: entry.commandId),
            if (entry.detail.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(entry.detail),
              ),
          ],
        ),
      ),
    );
  }

  String _statusLabel(String status) => switch (status) {
    'SENDING' => 'ĐANG GỬI',
    'UNKNOWN' => 'CHƯA RÕ',
    'FAILED' => 'LỖI',
    _ => 'BE ĐÃ PHẢN HỒI',
  };
}

class _HistoryValue extends StatelessWidget {
  const _HistoryValue({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 92,
          child: Text(label, style: Theme.of(context).textTheme.bodySmall),
        ),
        Expanded(
          child: SelectableText(
            value,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          ),
        ),
      ],
    ),
  );
}
