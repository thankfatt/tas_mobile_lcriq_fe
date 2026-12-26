import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../controller.dart';
import '../models.dart';
import '../services/auth_service.dart';
import 'connect_page.dart';
import 'measurement_sessions_page.dart';

Color linkColor(LinkState state) {
  switch (state) {
    case LinkState.connected:
      return const Color(0xFF1B8A5A);
    case LinkState.connecting:
      return const Color(0xFFC77700);
    case LinkState.error:
      return const Color(0xFFC62828);
    case LinkState.disconnected:
      return const Color(0xFF5F6B7A);
  }
}

Future<void> openConnectPage(BuildContext context, LcrController controller) =>
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => ConnectPage(c: controller)));

class HomePage extends StatelessWidget {
  const HomePage({
    super.key,
    required this.c,
    required this.user,
    required this.onOpenUserPage,
  });

  final LcrController c;
  final AuthUser user;
  final VoidCallback onOpenUserPage;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final colors = Theme.of(context).colorScheme;
        return Scaffold(
          appBar: AppBar(
            backgroundColor: colors.primary,
            foregroundColor: colors.onPrimary,
            title: Text(c.title),
            actions: [
              IconButton(
                tooltip: 'Measurement sessions',
                icon: const Icon(Icons.storage_outlined),
                onPressed: c.isConnected
                    ? () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => MeasurementSessionsPage(c: c),
                        ),
                      )
                    : null,
              ),
              IconButton(
                tooltip: 'Python server settings',
                icon: const Icon(Icons.settings),
                onPressed: (c.isConnected || c.isConnecting)
                    ? null
                    : () => openConnectPage(context, c),
              ),
              IconButton(
                tooltip: 'Tài khoản ${user.username}',
                icon: const Icon(Icons.account_circle_outlined),
                onPressed: onOpenUserPage,
              ),
            ],
          ),
          body: SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                    children: [
                      _DeliveryCard(c: c),
                      const SizedBox(height: 10),
                      _DataCard(c: c),
                      const SizedBox(height: 10),
                      _LatestTransactionCard(c: c),
                    ],
                  ),
                ),
                _LogPanel(logs: c.logs),
                _Controls(c: c),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _DeliveryCard extends StatelessWidget {
  const _DeliveryCard({required this.c});
  final LcrController c;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final qty = c.grossQuantity;
    final preset = c.grossPreset;
    final progress = (qty != null && preset != null && preset > 0)
        ? (qty / preset).clamp(0.0, 1.0).toDouble()
        : null;
    final active =
        c.deliveryState == 'ACTIVE' || c.deliveryState == 'ACTIVE_NO_FLOW';
    final statusColor = active
        ? const Color(0xFF1B8A5A)
        : c.deliveryState == 'IDLE'
        ? const Color(0xFF1B4FB8)
        : const Color(0xFF5F6B7A);

    return Card(
      elevation: 0,
      color: colors.primaryContainer,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _StatusPill(
                  text: c.deviceConnection.label,
                  color: linkColor(c.deviceConnection),
                ),
                const Spacer(),
                _StatusPill(text: c.deliveryState, color: statusColor),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              'Gross quantity',
              style: TextStyle(color: colors.onPrimaryContainer, fontSize: 13),
            ),
            const SizedBox(height: 2),
            Text(
              c.grossQuantityDisplay ?? '—',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: colors.onPrimaryContainer,
                fontSize: 34,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 12),
            LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              borderRadius: BorderRadius.circular(8),
            ),
            const SizedBox(height: 8),
            Text(
              'Gross preset: ${c.grossPresetDisplay ?? '—'}',
              style: TextStyle(color: colors.onPrimaryContainer),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.text, required this.color});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      text,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

class _DataCard extends StatelessWidget {
  const _DataCard({required this.c});
  final LcrController c;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final updated = c.lastUpdated;
    final updatedText = updated == null
        ? '—'
        : '${updated.hour.toString().padLeft(2, '0')}:'
              '${updated.minute.toString().padLeft(2, '0')}:'
              '${updated.second.toString().padLeft(2, '0')}';
    final rows = <(String, String)>[
      ('Python server', '${c.settings.serverHost}:${c.settings.serverPort}'),
      ('Delivery state', c.deliveryState),
      ('Current Temperature', c.currentTemperatureDisplay ?? '—'),
      ('Data quality', c.dataQuality),
      ('Updated', updatedText),
    ];

    return Card(
      elevation: 0,
      color: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) Divider(height: 1, color: colors.outlineVariant),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      rows[i].$1,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      rows[i].$2,
                      textAlign: TextAlign.end,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _LatestTransactionCard extends StatelessWidget {
  const _LatestTransactionCard({required this.c});

  final LcrController c;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final transaction = c.latestTransaction;
    final rows = transaction == null
        ? const <(String, String)>[]
        : <(String, String)>[
            ('Số giao dịch', transaction.saleNumber ?? '—'),
            ('Mã sản phẩm', transaction.productNumber ?? '—'),
            ('Thời gian bắt đầu', transaction.startTime ?? '—'),
            ('Thời gian kết thúc', transaction.finishTime ?? '—'),
            ('Sản lượng Gross', transaction.grossQuantity ?? '—'),
            ('Sản lượng Net', transaction.netQuantity ?? '—'),
          ];

    return Card(
      elevation: 0,
      color: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text(
                'Giao dịch mới nhất',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            if (transaction == null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Text(
                  c.isConnected
                      ? 'Backend chưa trả thông tin giao dịch'
                      : 'Kết nối thiết bị để tải thông tin giao dịch',
                  style: TextStyle(color: colors.onSurfaceVariant),
                ),
              )
            else
              for (var i = 0; i < rows.length; i++) ...[
                if (i > 0) Divider(height: 1, color: colors.outlineVariant),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          rows[i].$1,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          rows[i].$2,
                          textAlign: TextAlign.end,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
          ],
        ),
      ),
    );
  }
}

class _LogPanel extends StatelessWidget {
  const _LogPanel({required this.logs});
  final List<String> logs;

  @override
  Widget build(BuildContext context) => Container(
    height: 92,
    width: double.infinity,
    margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
    padding: const EdgeInsets.all(8),
    decoration: BoxDecoration(
      color: const Color(0xFF0F1722),
      borderRadius: BorderRadius.circular(12),
    ),
    child: logs.isEmpty
        ? const Text(
            'Trạng thái kết nối và phản hồi lệnh',
            style: TextStyle(color: Color(0xFF7D8A9C), fontSize: 11),
          )
        : ListView.builder(
            reverse: true,
            itemCount: logs.length,
            itemBuilder: (_, index) => Text(
              logs[logs.length - 1 - index],
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 10.5,
                height: 1.3,
                color: Color(0xFFB8E6C9),
              ),
            ),
          ),
  );
}

class _Controls extends StatelessWidget {
  const _Controls({required this.c});
  final LcrController c;

  Future<void> _setPreset(BuildContext context) async {
    final value = await showDialog<double>(
      context: context,
      builder: (_) => _PresetDialog(initial: c.grossPreset),
    );
    if (value != null) await c.setPreset(value);
  }

  Future<void> _selectProduct(BuildContext context) async {
    final productId = await showDialog<int>(
      context: context,
      builder: (_) => const _ProductDialog(),
    );
    if (productId != null) await c.setProductId(productId);
  }

  @override
  Widget build(BuildContext context) {
    final connected = c.isConnected;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (connected && !c.isAdmin)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Tài khoản chỉ xem; thao tác điều khiển yêu cầu quyền ADMIN.',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          Row(
            children: [
              Expanded(
                child: _ActionButton(
                  label: connected
                      ? 'DISCONNECT'
                      : c.isConnecting
                      ? 'CONNECTING…'
                      : 'CONNECT',
                  icon: connected ? Icons.link_off : Icons.link,
                  primary: !connected,
                  onPressed: c.commandInProgress || c.isConnecting
                      ? null
                      : connected
                      ? c.disconnect
                      : c.connect,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ActionButton(
                  label: 'REFRESH',
                  icon: Icons.refresh,
                  onPressed: connected && !c.commandInProgress
                      ? c.refreshData
                      : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _ActionButton(
                  label: 'SET PRESET',
                  icon: Icons.tune,
                  onPressed: c.canSetPreset ? () => _setPreset(context) : null,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ActionButton(
                  label: 'SELECT PRODUCT',
                  icon: Icons.category,
                  onPressed: c.canSelectProduct
                      ? () => _selectProduct(context)
                      : null,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ActionButton(
                  label: 'START',
                  icon: Icons.play_arrow,
                  primary: true,
                  onPressed: c.canStart ? c.startDelivery : null,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ActionButton(
                  label: 'STOP',
                  icon: Icons.stop,
                  onPressed: c.canStop ? c.stopDelivery : null,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ActionButton(
                  label: 'END',
                  icon: Icons.flag,
                  onPressed: c.canEnd ? c.endDelivery : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.primary = false,
  });

  final String label;
  final IconData icon;
  final Future<void> Function()? onPressed;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final style = FilledButton.styleFrom(
      minimumSize: const Size.fromHeight(54),
      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    );
    final child = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 19),
        const SizedBox(height: 3),
        Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 1,
          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700),
        ),
      ],
    );
    return primary
        ? FilledButton(onPressed: onPressed, style: style, child: child)
        : FilledButton.tonal(onPressed: onPressed, style: style, child: child);
  }
}

class _ProductDialog extends StatefulWidget {
  const _ProductDialog();

  @override
  State<_ProductDialog> createState() => _ProductDialogState();
}

class _ProductDialogState extends State<_ProductDialog> {
  int _productId = 1;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Chọn Product'),
    content: DropdownButtonFormField<int>(
      initialValue: _productId,
      decoration: const InputDecoration(
        labelText: 'Product Number',
        border: OutlineInputBorder(),
      ),
      items: List.generate(
        16,
        (index) => DropdownMenuItem(
          value: index + 1,
          child: Text('Product ${index + 1}'),
        ),
      ),
      onChanged: (value) {
        if (value != null) setState(() => _productId = value);
      },
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('HỦY'),
      ),
      FilledButton(
        onPressed: () => Navigator.of(context).pop(_productId),
        child: const Text('GỬI LỆNH'),
      ),
    ],
  );
}

class _PresetDialog extends StatefulWidget {
  const _PresetDialog({this.initial});
  final double? initial;

  @override
  State<_PresetDialog> createState() => _PresetDialogState();
}

class _PresetDialogState extends State<_PresetDialog> {
  late final TextEditingController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _controller = TextEditingController(
      text: initial == null ? '' : initial.toStringAsFixed(2),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final value = double.tryParse(_controller.text.trim());
    if (value == null || !value.isFinite || value <= 0) {
      setState(() => _error = 'Nhập giá trị lớn hơn 0');
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Cài Gross Preset'),
    content: TextField(
      controller: _controller,
      autofocus: true,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
      decoration: InputDecoration(
        labelText: 'Preset',
        errorText: _error,
        border: const OutlineInputBorder(),
      ),
      onChanged: (_) {
        if (_error != null) setState(() => _error = null);
      },
      onSubmitted: (_) => _submit(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('HỦY'),
      ),
      FilledButton(onPressed: _submit, child: const Text('GỬI LỆNH')),
    ],
  );
}
