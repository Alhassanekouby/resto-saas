import 'package:material_ui/material_ui.dart';
import 'package:resto_core/resto_core.dart';

import 'pages/auth_gate.dart';

class StaffApp extends StatelessWidget {
  const StaffApp({super.key});

  @override
  Widget build(BuildContext context) {
    return LanguageScope(
      child: MaterialApp(
      title: tr('Resto SaaS — Back-office'),
      debugShowCheckedModeBanner: false,
      // Thème commun : fond vert et bleu, cartes blanches, cadres jaunes.
      theme: restoTheme().copyWith(
        inputDecorationTheme: const InputDecorationTheme(
          border: OutlineInputBorder(),
          filled: true,
          fillColor: Colors.white,
        ),
      ),
      builder: (context, child) => RestoBackground(child: child ?? const SizedBox.shrink()),
      home: const LanguageGate(child: AuthGate()),
      ),
    );
  }
}
