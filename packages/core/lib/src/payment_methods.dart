import 'package:material_ui/material_ui.dart';

import 'i18n.dart';

/// Libellés des moyens de paiement (espèces, mobile money, carte).
String paymentMethodLabel(String id) => switch (id) {
      'cash' => tr('Espèces'),
      'orange_money' => 'Orange Money',
      'mtn_momo' => 'MTN MoMo',
      'moov_money' => 'Moov Money',
      'wave' => 'Wave',
      'free_money' => 'Free Money',
      'airtel_money' => 'Airtel Money',
      'tmoney' => 'T-Money',
      'afrimoney' => 'Afrimoney',
      'card' => tr('Carte bancaire'),
      _ => id,
    };

IconData paymentMethodIcon(String id) => switch (id) {
      'cash' => Icons.payments,
      'card' => Icons.credit_card,
      _ => Icons.phone_android,
    };

/// Ouverture d'une page externe (page de paiement sécurisée du prestataire).
/// Renseignée par chaque application (navigateur web, Android…).
void Function(String url)? openExternalUrl;
