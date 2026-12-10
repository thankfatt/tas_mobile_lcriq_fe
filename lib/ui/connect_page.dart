import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../controller.dart';
import '../models.dart';
import 'command_history_page.dart';

class ConnectPage extends StatefulWidget {
  const ConnectPage({super.key, required this.c});
  final LcrController c;

  @override
  State<ConnectPage> createState() => _ConnectPageState();
}

class _ConnectPageState extends State<ConnectPage> {
  late final TextEditingController _host;
  late final TextEditingController _port;
  String? _hostError;
  String? _portError;

  @override
  void initState() {
    super.initState();
    _host = TextEditingController(text: widget.c.settings.serverHost);
    _port = TextEditingController(
      text: widget.c.settings.serverPort.toString(),
    );
  }

  @override
  void dispose() {
    _host.dispose();
    _port.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final host = _host.text.trim();
    final port = int.tryParse(_port.text.trim());
    final hostValid =
        host.isNotEmpty && !host.contains('://') && !host.contains('/');
    final portValid = port != null && port >= 1 && port <= 65535;
    setState(() {
      _hostError = hostValid ? null : 'Nhập hostname hoặc IP của Python server';
      _portError = portValid ? null : 'Port phải từ 1 đến 65535';
    });
    if (!hostValid || !portValid) return;

    await widget.c.applySettings(
      ConnectionSettings(serverHost: host, serverPort: port),
    );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: colors.primary,
        foregroundColor: colors.onPrimary,
        title: const Text('Python Server'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextField(
              controller: _host,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(
                labelText: 'IP / Hostname',
                hintText: 'IP LAN máy tính hoặc 127.0.0.1 qua adb reverse',
                errorText: _hostError,
                border: const OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() => _hostError = null),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _port,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: 'Port',
                errorText: _portError,
                border: const OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() => _portError = null),
            ),
            const SizedBox(height: 16),
            Card(
              elevation: 0,
              color: colors.surfaceContainerLow,
              child: const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Đây là địa chỉ HTTP API của Python server. '
                  'Android Emulator dùng 10.0.2.2. Với điện thoại Android thật, '
                  'không dùng 10.0.2.2:\n'
                  '• USB: chạy adb reverse tcp:5001 tcp:5001 trên máy tính và '
                  'nhập 127.0.0.1.\n'
                  '• Wi-Fi: nhập IP LAN của máy tính; chạy Python server với '
                  '--host 0.0.0.0 và cho phép port 5001 qua firewall mạng riêng.\n'
                  'Điện thoại và máy tính phải cùng mạng. Đăng nhập bằng tài '
                  'khoản Backend để nhận JWT; chỉ ADMIN mới được điều khiển. '
                  'Không mở API ra Internet/mạng công cộng. IP/Port của '
                  'LCR.iQ được cấu hình riêng ở Python server.',
                ),
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => CommandHistoryPage(c: widget.c),
                  ),
                ),
                icon: const Icon(Icons.history),
                label: const Text('XEM LỊCH SỬ YÊU CẦU TRÊN APP'),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _save,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              child: const Text('LƯU'),
            ),
          ],
        ),
      ),
    );
  }
}
