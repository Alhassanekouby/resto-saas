import 'package:material_ui/material_ui.dart';
import 'package:resto_core/resto_core.dart';

import 'pages/auth_gate.dart';

class StaffApp extends StatelessWidget {
  const StaffApp({super.key});

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF0B6E4F); // vert, modifiable par le designer
    return LanguageScope(
      child: MaterialApp(
      title: tr('Resto SaaS — Back-office'),
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: seed),
        useMaterial3: true,
        inputDecorationTheme: const InputDecorationTheme(
          border: OutlineInputBorder(),
        ),
      ),
      home: const LanguageGate(child: AuthGate()),
      ),
    );
  }
}
