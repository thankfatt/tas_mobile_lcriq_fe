import 'package:material_ui/material_ui.dart';

import '../controller.dart';

class LogsDatabasePage extends StatefulWidget {
  const LogsDatabasePage({super.key, required this.c, required this.deviceId});

  final LcrController c;
  final String deviceId;

  @override
  State<LogsDatabasePage> createState() => _LogsDatabasePageState();
}

class _LogsDatabasePageState extends State<LogsDatabasePage> {
  late Future<(List<Map<String, dynamic>>, List<Map<String, dynamic>>)> _logs;

  @override
  void initState() {
    super.initState();
    _logs = _loadLogs();
  }

  Future<(List<Map<String, dynamic>>, List<Map<String, dynamic>>)>
  _loadLogs() async {
    final results = await Future.wait([
      widget.c.readSystemLogs(),
      widget.c.readDeviceLogs(),
    ]);
    return (results[0], results[1]);
  }

  void _refresh() {
    setState(() => _logs = _loadLogs());
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Log từ database'),
        actions: [
          IconButton(
            tooltip: 'Tải lại',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Text(
                'LCR.iQ Serial ID: ${widget.deviceId}',
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ),
            Expanded(
              child:
                  FutureBuilder<
                    (List<Map<String, dynamic>>, List<Map<String, dynamic>>)
                  >(
                    future: _logs,
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return _LoadError(
                          message: '${snapshot.error}',
                          onRetry: _refresh,
                        );
                      }
                      if (!snapshot.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }

                      final (systemLogs, deviceLogs) = snapshot.data!;
                      return DefaultTabController(
                        length: 2,
                        child: Column(
                          children: [
                            const TabBar(
                              tabs: [
                                Tab(text: 'SYSTEM LOGS'),
                                Tab(text: 'DEVICE LOGS'),
                              ],
                            ),
                            Expanded(
                              child: TabBarView(
                                children: [
                                  _LogList(
                                    logs: systemLogs,
                                    isSystemLog: true,
                                    emptyMessage:
                                        'Chưa có system log cho thiết bị này.',
                                  ),
                                  _LogList(
                                    logs: deviceLogs,
                                    isSystemLog: false,
                                    emptyMessage:
                                        'Chưa có device log cho thiết bị này.',
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
              child: Text(
                'Device logs là lịch sử request API trao đổi với thiết bị; '
                'không phải Audit Trail nội bộ trên màn hình LCR.iQ.',
                style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline, size: 36),
          const SizedBox(height: 8),
          Text('Không tải được log: $message', textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
            label: const Text('THỬ LẠI'),
          ),
        ],
      ),
    ),
  );
}

class _LogList extends StatelessWidget {
  const _LogList({
    required this.logs,
    required this.isSystemLog,
    required this.emptyMessage,
  });

  final List<Map<String, dynamic>> logs;
  final bool isSystemLog;
  final String emptyMessage;

  @override
  Widget build(BuildContext context) {
    if (logs.isEmpty) return Center(child: Text(emptyMessage));
    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: logs.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final log = logs[index];
        final title =
            log[isSystemLog ? 'message' : 'action']?.toString() ??
            'Không có nội dung';
        final detail = isSystemLog
            ? '${log['source'] ?? 'system'} · ${log['level'] ?? 'INFO'}'
            : '${log['result'] ?? 'UNKNOWN'} · ${log['details'] ?? ''}';
        return Card(
          elevation: 0,
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          child: ListTile(
            leading: Icon(
              isSystemLog ? Icons.settings_outlined : Icons.memory_outlined,
            ),
            title: Text(title),
            subtitle: Text(
              '${log['logged_at'] ?? '—'}\n$detail',
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
            isThreeLine: true,
          ),
        );
      },
    );
  }
}
