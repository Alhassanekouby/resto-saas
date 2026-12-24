import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../services/session.dart';

/// Serveurs, cuisiniers, caissiers : leurs écrans arrivent aux sprints 3 à 6.
class LimitedAccessPage extends StatelessWidget {
  const LimitedAccessPage({super.key, required this.session});
  final Session session;

  @override
  Widget build(BuildContext context) {
    final role = roleLabels[session.role] ?? 'aucun rôle';
    return Scaffold(
      appBar: AppBar(
        title: const Text('Resto SaaS'),
        actions: [
          IconButton(
            tooltip: 'Se déconnecter',
            icon: const Icon(Icons.logout),
            onPressed: () => FirebaseAuth.instance.signOut(),
          ),
        ],
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Connecté en tant que ${session.user.email} ($role).\n'
            'Les écrans de votre poste seront disponibles prochainement.',
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}
