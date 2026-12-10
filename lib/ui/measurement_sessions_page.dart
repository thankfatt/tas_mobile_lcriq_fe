import 'package:material_ui/material_ui.dart';

import '../controller.dart';

class MeasurementSessionsPage extends StatefulWidget {
  const MeasurementSessionsPage({super.key, required this.c});

  final LcrController c;

  @override
  State<MeasurementSessionsPage> createState() =>
      _MeasurementSessionsPageState();
}

class _MeasurementSessionsPageState extends State<MeasurementSessionsPage> {
  List<Map<String, dynamic>> _sessions = const [];
  Object? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadSessions();
  }

  Future<void> _loadSessions() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final sessions = await widget.c.readMeasurementSessions();
      if (!mounted) return;
      setState(() {
        _sessions = sessions;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: colors.primary,
        foregroundColor: colors.onPrimary,
        title: const Text('Measurement sessions'),
        actions: [
          IconButton(
            tooltip: 'Tải lại',
            onPressed: _loading ? null : _loadSessions,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Không thể tải measurement sessions:\n$_error',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: _loadSessions,
                        icon: const Icon(Icons.refresh),
                        label: const Text('THỬ LẠI'),
                      ),
                    ],
                  ),
                ),
              )
            : _sessions.isEmpty
            ? const Center(child: Text('Chưa có measurement session'))
            : RefreshIndicator(
                onRefresh: _loadSessions,
                child: ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: _sessions.length,
                  itemBuilder: (context, index) =>
                      _SessionCard(session: _sessions[index]),
                ),
              ),
      ),
    );
  }
}

class _SessionCard extends StatelessWidget {
  const _SessionCard({required this.session});

  final Map<String, dynamic> session;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final rows = <(String, String)>[
      ('Trạng thái', _value(session['status'])),
      ('Capture', _value(session['capture_status'])),
      ('Operator ID', _value(session['operator_id'])),
      ('Driver ID', _value(session['driver_id'])),
      ('Vehicle ID', _value(session['vehicle_id'])),
      ('Device ID', _value(session['device_id'])),
      ('Preset', _value(session['preset'])),
      ('Mục tiêu', _target(session)),
      ('Bắt đầu', _value(session['started_at'])),
      ('Kết thúc', _value(session['completed_at'])),
    ];

    return Card(
      elevation: 0,
      color: colors.surfaceContainerLow,
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _value(session['session_code']),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            for (final row in rows)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    SizedBox(
                      width: 110,
                      child: Text(
                        row.$1,
                        style: TextStyle(color: colors.onSurfaceVariant),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        row.$2,
                        textAlign: TextAlign.end,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// BE: target_quantity (Decimal dạng string) + target_quantity_unit.
  static String _target(Map<String, dynamic> session) {
    final quantity = session['target_quantity'];
    if (quantity == null || quantity.toString().isEmpty) return '—';
    final unit = session['target_quantity_unit'];
    return unit == null || unit.toString().isEmpty
        ? quantity.toString()
        : '$quantity $unit';
  }

  static String _value(Object? value) =>
      value == null || value.toString().isEmpty ? '—' : value.toString();
}
