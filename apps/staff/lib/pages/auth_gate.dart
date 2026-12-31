import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resto_core/resto_core.dart';

import '../services/session.dart';
import 'companies_page.dart';
import 'company_home_page.dart';
import 'limited_access_page.dart';
import 'kitchen_page.dart';
import 'login_page.dart';
import 'password_pages.dart';
import 'waiter_page.dart';

/// Aiguille l'utilisateur vers le bon écran selon son rôle.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    // authStateChanges (connexion / déconnexion uniquement) : le
    // rafraîchissement du jeton dans _SessionLoader ne relance pas ce flux.
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const _Loading();
        }
        final user = snapshot.data;
        if (user == null) return const LoginPage();
        return _SessionLoader(key: ValueKey(user.uid), user: user);
      },
    );
  }
}

/// Charge une seule fois les claims de l'utilisateur connecté.
class _SessionLoader extends StatefulWidget {
  const _SessionLoader({super.key, required this.user});
  final User user;

  @override
  State<_SessionLoader> createState() => _SessionLoaderState();
}

class _SessionLoaderState extends State<_SessionLoader> {
  late final Future<Session> _session = Session.load(widget.user);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Session>(
      future: _session,
      builder: (context, s) {
        if (s.hasError) {
          return Scaffold(
            body: Center(child: Text(tr('Impossible de charger le profil : {0}', [s.error]))),
          );
        }
        if (!s.hasData) return const _Loading();
        final session = s.data!;
        // Mot de passe provisoire : à remplacer avant d'accéder à l'application.
        return PasswordGuard(user: widget.user, child: _home(session));
      },
    );
  }

  Widget _home(Session session) {
        if (session.isSuperAdmin) {
          return CompaniesPage(session: session);
        }
        if (session.canEditCatalog && session.companyId != null) {
          return CompanyHomePage(session: session);
        }
        if ((session.role == 'server' || session.role == 'cashier') &&
            session.companyId != null) {
          return WaiterPage(session: session);
        }
        if (session.role == 'cook' && session.companyId != null) {
          return KitchenPage(session: session);
        }
        return LimitedAccessPage(session: session);
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: CircularProgressIndicator()));
}
