import 'package:material_ui/material_ui.dart';

import 'controller.dart';
import 'ui/home_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final controller = LcrController();
  await controller.loadSettings();
  runApp(LcrApp(controller: controller));
}

class LcrApp extends StatelessWidget {
  const LcrApp({super.key, required this.controller});
  final LcrController controller;

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF1B4FB8);
    return MaterialApp(
      title: 'LCRiQ Reader ver 1.0',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: seed),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme:
            ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.dark),
      ),
      home: HomePage(c: controller),
    );
  }
}
