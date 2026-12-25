import 'package:firebase_auth/firebase_auth.dart';
import 'package:resto_core/resto_core.dart';

/// Ce que l'application sait de l'utilisateur connecté,
/// lu dans les custom claims posés par les Cloud Functions.
class Session {
  Session({
    required this.user,
    required this.role,
    this.companyId,
    this.restaurantIds = const [],
  });

  final User user;
  final String? role;
  final String? companyId;
  final List<String> restaurantIds;

  bool get isSuperAdmin => role == 'super_admin';
  bool get canManageCompany => role == 'company_admin' || role == 'owner';
  bool get isManager => role == 'manager';
  bool get canEditCatalog => canManageCompany || isManager;

  /// Encaisser, ouvrir et clôturer la caisse.
  bool get canCash => canEditCatalog || role == 'cashier';

  /// Rembourser et annuler une commande en préparation : responsables seulement.
  bool get canRefund => canEditCatalog;

  static Future<Session> load(User user) async {
    // true = force le rafraîchissement, pour récupérer un rôle tout juste attribué.
    final token = await user.getIdTokenResult(true);
    final claims = token.claims ?? const <String, dynamic>{};
    final ids = claims['restaurantIds'];
    return Session(
      user: user,
      role: claims['role'] as String?,
      companyId: claims['companyId'] as String?,
      restaurantIds: ids is List ? ids.whereType<String>().toList() : const [],
    );
  }
}

/// Libellés des rôles affichés à l'écran.
Map<String, String> get roleLabels => {
  'super_admin': tr('Super administrateur'),
  'company_admin': tr('Administrateur'),
  'owner': tr('Propriétaire'),
  'manager': tr('Gérant'),
  'server': tr('Serveur'),
  'cook': tr('Cuisinier'),
  'cashier': tr('Caissier'),
};
