import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resto_core/resto_core.dart';

import '../services/session.dart';
import 'password_pages.dart';

/// Serveurs, cuisiniers, caissiers : leurs écrans arrivent aux sprints 3 à 6.
class LimitedAccessPage extends StatelessWidget {
  const LimitedAccessPage({super.key, required this.session});
  final Session session;

  @override
  Widget build(BuildContext context) {
    final role = roleLabels[session.role] ?? tr('aucun rôle');
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Resto SaaS')),
        actions: [
          const LanguageButton(),
          const ChangePasswordButton(),
          IconButton(
            tooltip: tr('Se déconnecter'),
            icon: const Icon(Icons.logout),
            onPressed: () => FirebaseAuth.instance.signOut(),
          ),
        ],
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            tr('Connecté en tant que {0} ({1}).\nLes écrans de votre poste seront disponibles prochainement.', [session.user.email, role]),
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}
