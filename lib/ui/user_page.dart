import 'package:material_ui/material_ui.dart';

import '../controller.dart';
import '../services/auth_service.dart';

class UserPage extends StatefulWidget {
  const UserPage({
    super.key,
    required this.controller,
    required this.auth,
    required this.user,
    required this.onLogout,
  });

  final LcrController controller;
  final AuthService auth;
  final AuthUser user;
  final Future<void> Function() onLogout;

  @override
  State<UserPage> createState() => _UserPageState();
}

class _UserPageState extends State<UserPage> {
  bool _busy = false;

  Future<void> _logout() async {
    setState(() => _busy = true);
    String? error;
    try {
      await widget.auth.logout(widget.controller.settings);
    } on AuthException catch (exception) {
      error = exception.message;
    } finally {
      await widget.onLogout();
    }
    if (!mounted || error == null) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Đã xóa phiên trên thiết bị; backend: $error')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Tài khoản')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Card(
              elevation: 0,
              color: colors.surfaceContainerLow,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    CircleAvatar(
                      radius: 38,
                      backgroundColor: colors.primary,
                      child: Text(
                        widget.user.username.substring(0, 1).toUpperCase(),
                        style: TextStyle(
                          color: colors.onPrimary,
                          fontSize: 28,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      widget.user.username,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Vai trò: ${widget.user.role}',
                      style: TextStyle(color: colors.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.tonalIcon(
              onPressed: _busy ? null : _logout,
              icon: const Icon(Icons.logout),
              label: Text(_busy ? 'Đang đăng xuất...' : 'Đăng xuất'),
            ),
          ],
        ),
      ),
    );
  }
}
