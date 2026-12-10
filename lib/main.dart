import 'package:material_ui/material_ui.dart';

import 'controller.dart';
import 'services/auth_service.dart';
import 'ui/auth_pages.dart';
import 'ui/connect_page.dart';
import 'ui/home_page.dart';
import 'ui/user_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final controller = LcrController();
  await controller.loadSettings();
  runApp(LcrApp(controller: controller));
}

class LcrApp extends StatefulWidget {
  const LcrApp({super.key, required this.controller});
  final LcrController controller;

  @override
  State<LcrApp> createState() => _LcrAppState();
}

class _LcrAppState extends State<LcrApp> {
  final AuthService _auth = AuthService();
  // State.context nằm phía trên MaterialApp nên không có Navigator;
  // dùng navigatorKey để push/pop route từ đây.
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  AuthUser? _user;
  bool _loadingSession = true;
  String? _sessionError;

  @override
  void initState() {
    super.initState();
    widget.controller.onSessionExpired = _onSessionExpired;
    _restoreSession();
  }

  /// BE trả 401: xoá token đã lưu rồi quay về màn hình đăng nhập.
  Future<void> _onSessionExpired() async {
    if (_user == null) return;
    await _auth.logout(widget.controller.settings);
    await _signOut();
  }

  Future<void> _restoreSession() async {
    setState(() {
      _loadingSession = true;
      _sessionError = null;
    });
    try {
      final user = await _auth.restoreSession(widget.controller.settings);
      if (!mounted) return;
      widget.controller.setAuthSession(
        accessToken: user?.accessToken,
        role: user?.role,
      );
      setState(() {
        _user = user;
        _loadingSession = false;
      });
    } on AuthException catch (error) {
      if (!mounted) return;
      setState(() {
        _sessionError = error.message;
        _loadingSession = false;
      });
    }
  }

  void _signIn(AuthUser user) {
    widget.controller.setAuthSession(
      accessToken: user.accessToken,
      role: user.role,
    );
    setState(() => _user = user);
  }

  Future<void> _signOut() async {
    await widget.controller.disconnect();
    widget.controller.setAuthSession();
    _navigatorKey.currentState?.popUntil((route) => route.isFirst);
    if (mounted) setState(() => _user = null);
  }

  Future<void> _configureServer() async {
    await _navigatorKey.currentState?.push(
      MaterialPageRoute<void>(
        builder: (_) => ConnectPage(c: widget.controller),
      ),
    );
    if (mounted) await _restoreSession();
  }

  @override
  void dispose() {
    widget.controller.onSessionExpired = null;
    _auth.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF1B4FB8);
    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: 'LCRiQ Reader ver 1.0',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: seed),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: seed,
          brightness: Brightness.dark,
        ),
      ),
      home: _loadingSession
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : _sessionError != null
          ? Scaffold(
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Không thể xác thực phiên đăng nhập: $_sessionError',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: _restoreSession,
                        child: const Text('THỬ LẠI'),
                      ),
                      TextButton(
                        onPressed: _configureServer,
                        child: const Text('CẤU HÌNH PYTHON SERVER'),
                      ),
                    ],
                  ),
                ),
              ),
            )
          : _user == null
          ? LoginPage(
              controller: widget.controller,
              auth: _auth,
              onAuthenticated: _signIn,
              onConfigureServer: _configureServer,
            )
          : HomePage(
              c: widget.controller,
              user: _user!,
              onOpenUserPage: () => _navigatorKey.currentState?.push(
                MaterialPageRoute<void>(
                  builder: (_) => UserPage(
                    controller: widget.controller,
                    auth: _auth,
                    user: _user!,
                    onLogout: _signOut,
                  ),
                ),
              ),
            ),
    );
  }
}
