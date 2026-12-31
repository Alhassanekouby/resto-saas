import 'package:cloud_functions/cloud_functions.dart';
import 'package:resto_core/resto_core.dart';

import 'firebase_config.dart';

/// Erreur lisible renvoyée par une Cloud Function.
class ApiException implements Exception {
  ApiException(this.message, [this.details = const []]);
  final String message;
  final List<String> details;

  @override
  String toString() =>
      details.isEmpty ? message : '$message\n• ${details.join('\n• ')}';
}

/// Appels aux Cloud Functions : toutes les écritures sensibles passent ici.
class Api {
  Api._();
  static final Api instance = Api._();

  final FirebaseFunctions _functions =
      FirebaseFunctions.instanceFor(region: FirebaseConfig.functionsRegion);

  Future<Map<String, dynamic>> _call(
      String name, Map<String, dynamic> data) async {
    try {
      // La langue choisie : le serveur répond dans cette langue.
      final result = await _functions
          .httpsCallable(name)
          .call(<String, dynamic>{...data, 'lang': appLanguage.value});
      final raw = result.data;
      return raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
    } on FirebaseFunctionsException catch (e) {
      final details = <String>[];
      final d = e.details;
      if (d is Map && d['details'] is List) {
        details.addAll((d['details'] as List).map((x) => x.toString()));
      }
      throw ApiException(e.message ?? tr('Erreur inconnue ({0}).', [e.code]), details);
    }
  }

  Future<Map<String, dynamic>> createCompany(Map<String, dynamic> data) =>
      _call('createCompany', data);

  Future<Map<String, dynamic>> createRestaurant(Map<String, dynamic> data) =>
      _call('createRestaurant', data);

  Future<Map<String, dynamic>> inviteEmployee(Map<String, dynamic> data) =>
      _call('inviteEmployee', data);

  /// Commande prête remise au client : elle quitte l'écran public.
  Future<Map<String, dynamic>> markOrderServed({
    required String companyId,
    required String restaurantId,
    required String orderId,
  }) =>
      _call('markOrderServed', {
        'companyId': companyId,
        'restaurantId': restaurantId,
        'orderId': orderId,
      });

  /// action : 'start' (commencer) ou 'done' (prêt).
  Future<Map<String, dynamic>> updateKitchenTask({
    required String companyId,
    required String restaurantId,
    required String taskId,
    required String action,
  }) =>
      _call('updateKitchenTask', {
        'companyId': companyId,
        'restaurantId': restaurantId,
        'taskId': taskId,
        'action': action,
      });

  // ---------- Sprint 6 — Caisse et paiements ----------

  Future<Map<String, dynamic>> openCashSession(Map<String, dynamic> data) =>
      _call('openCashSession', data);

  Future<Map<String, dynamic>> closeCashSession(Map<String, dynamic> data) =>
      _call('closeCashSession', data);

  Future<Map<String, dynamic>> recordCashPayment(Map<String, dynamic> data) =>
      _call('recordCashPayment', data);

  Future<Map<String, dynamic>> initiateMobilePayment(Map<String, dynamic> data) =>
      _call('initiateMobilePayment', data);

  /// Émulateur uniquement : joue le rôle d'Orange Money / MTN MoMo.
  Future<Map<String, dynamic>> simulateMobilePayment(Map<String, dynamic> data) =>
      _call('simulateMobilePayment', data);

  /// Comptes marchands d'un établissement (Orange Money, Wave, MTN MoMo).
  Future<Map<String, dynamic>> listMerchantAccounts(Map<String, dynamic> data) => _call('listMerchantAccounts', data);
  Future<Map<String, dynamic>> saveMerchantAccount(Map<String, dynamic> data) => _call('saveMerchantAccount', data);
  Future<Map<String, dynamic>> testMerchantAccount(Map<String, dynamic> data) => _call('testMerchantAccount', data);
  Future<Map<String, dynamic>> deleteMerchantAccount(Map<String, dynamic> data) => _call('deleteMerchantAccount', data);
  Future<Map<String, dynamic>> checkPaymentStatus(Map<String, dynamic> data) => _call('checkPaymentStatus', data);

  /// Identifiants / mot de passe d'un compte (responsable).
  Future<Map<String, dynamic>> setUserCredentials(Map<String, dynamic> data) => _call('setUserCredentials', data);
  Future<Map<String, dynamic>> passwordChanged() => _call('passwordChanged', {});
  Future<Map<String, dynamic>> companyAccounts(String companyId) => _call('companyAccounts', {'companyId': companyId});

  /// Solde des commissions à reverser d'un établissement (recalcul).
  Future<Map<String, dynamic>> commissionBalance(Map<String, dynamic> data) => _call('commissionBalance', data);

  /// Moyens électroniques disponibles dans le pays de l'établissement.
  Future<Map<String, dynamic>> paymentOptions(Map<String, dynamic> data) => _call('paymentOptions', data);

  /// Super administrateur : prestataires de paiement (état, activation).
  Future<Map<String, dynamic>> paymentProvidersStatus() => _call('paymentProvidersStatus', {});
  Future<Map<String, dynamic>> savePaymentProviders(Map<String, dynamic> providers) =>
      _call('savePaymentProviders', {'providers': providers});

  /// Addition d'une commande (avant paiement), avec suggestions de pourboire.
  Future<Map<String, dynamic>> issueBill({
    required String companyId,
    required String restaurantId,
    required String orderId,
  }) =>
      _call('issueBill', {'companyId': companyId, 'restaurantId': restaurantId, 'orderId': orderId});

  /// Super administrateur : activer la galaxie partenaire.
  Future<Map<String, dynamic>> setPlatformSettings({required bool marketplaceEnabled}) =>
      _call('setPlatformSettings', {'marketplaceEnabled': marketplaceEnabled});

  /// Super administrateur : inclure ou retirer une entreprise de la galaxie.
  Future<Map<String, dynamic>> setCompanyMarketplace({required String companyId, required bool listed}) =>
      _call('setCompanyMarketplace', {'companyId': companyId, 'listed': listed});

  // ----- Commission de la plateforme -----
  Future<Map<String, dynamic>> saveCommissionSettings(Map<String, dynamic> data) =>
      _call('saveCommissionSettings', data);
  Future<Map<String, dynamic>> setCompanyCommission(Map<String, dynamic> data) =>
      _call('setCompanyCommission', data);
  Future<Map<String, dynamic>> createRemittance(Map<String, dynamic> data) => _call('createRemittance', data);
  Future<Map<String, dynamic>> runRemittanceCycle() => _call('runRemittanceCycle', {});
  Future<Map<String, dynamic>> declareRemittancePayment(Map<String, dynamic> data) =>
      _call('declareRemittancePayment', data);
  Future<Map<String, dynamic>> confirmRemittance(Map<String, dynamic> data) => _call('confirmRemittance', data);
  Future<Map<String, dynamic>> cancelRemittance(Map<String, dynamic> data) => _call('cancelRemittance', data);
  Future<Map<String, dynamic>> waiveCommission(Map<String, dynamic> data) => _call('waiveCommission', data);
  Future<Map<String, dynamic>> exportCommissions(Map<String, dynamic> data) => _call('exportCommissions', data);

  /// Super administrateur : suivi des versements (format json, xlsx ou pdf).
  Future<Map<String, dynamic>> remittanceTrackingReport(Map<String, dynamic> data) =>
      _call('remittanceTrackingReport', data);

  Future<Map<String, dynamic>> cancelOrder(Map<String, dynamic> data) =>
      _call('cancelOrder', data);

  Future<Map<String, dynamic>> refundPayment(Map<String, dynamic> data) =>
      _call('refundPayment', data);

  /// Super administrateur : suspend, reactivate, cancel ou delete.
  Future<Map<String, dynamic>> manageCompany({
    required String companyId,
    required String action,
    required String reason,
    String? confirmName,
  }) =>
      _call('manageCompany', {
        'companyId': companyId,
        'action': action,
        'reason': reason,
        if (confirmName != null) 'confirmName': confirmName,
      });

  /// Fidélité : créer ou modifier un coupon (public ou offert à un client).
  Future<Map<String, dynamic>> saveCoupon(Map<String, dynamic> data) => _call('saveCoupon', data);

  /// Fidélité : suspendre (« blocked ») ou rétablir (« active ») les avantages d'un client.
  /// Coordonnées complètes d'un client (consultation journalisée).
  Future<Map<String, dynamic>> revealCustomerContact({required String companyId, required String customerUid}) =>
      _call('revealCustomerContact', {'companyId': companyId, 'customerUid': customerUid});

  /// Super administrateur : chiffrer les données enregistrées en clair.
  Future<Map<String, dynamic>> encryptExistingData() => _call('encryptExistingData', {});

  Future<Map<String, dynamic>> setCustomerStatus({
    required String companyId,
    required String customerUid,
    required String status,
    required String reason,
  }) =>
      _call('setCustomerStatus', {
        'companyId': companyId,
        'customerUid': customerUid,
        'status': status,
        'reason': reason,
      });

  /// Fidélité : réglages du parrainage.
  Future<Map<String, dynamic>> saveLoyaltySettings(Map<String, dynamic> data) =>
      _call('saveLoyaltySettings', data);

  /// Extraction du tableau de bord : format « xlsx » ou « pdf ».
  Future<Map<String, dynamic>> exportDashboard({
    required String companyId,
    required String restaurantId,
    required String from,
    required String to,
    required String format,
  }) =>
      _call('exportDashboard', {
        'companyId': companyId,
        'restaurantId': restaurantId,
        'from': from,
        'to': to,
        'format': format,
      });
}
