import 'package:material_ui/material_ui.dart';

import 'onboarding/first_run_gate.dart';
import 'shell/main_shell.dart';

class BujoApp extends StatelessWidget {
  const BujoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'adhd_bujo',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.deepPurple,
          brightness: Brightness.dark,
        ),
      ),
      themeMode: ThemeMode.system,
      home: const FirstRunGate(child: MainShell()),
    );
  }
}
