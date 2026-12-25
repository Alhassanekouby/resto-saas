import 'i18n.dart';

/// Un pays d'Afrique de l'Ouest pris en charge.
/// Doit correspondre à functions/src/domain/countries.ts (taux, devise…).
class WestAfricanCountry {
  const WestAfricanCountry({
    required this.code,
    required this.flag,
    required this.names,
    required this.currency,
    required this.language,
    required this.timezone,
    required this.utcOffsetMinutes,
    required this.phonePrefix,
    required this.taxIdLabel,
    required this.registryLabel,
  });

  final String code;
  final String flag;

  /// Nom du pays dans chaque langue de l'application.
  final Map<String, String> names;
  final String currency;

  /// Langue officielle utilisée par défaut (fr, en, pt).
  final String language;
  final String timezone;

  /// Décalage horaire fixe (aucun de ces pays ne change d'heure).
  final int utcOffsetMinutes;
  final String phonePrefix;
  final String taxIdLabel;
  final String registryLabel;

  String get name => names[appLanguage.value] ?? names['fr']!;
}

/// Les 16 pays d'Afrique de l'Ouest (CEDEAO + Mauritanie).
const List<WestAfricanCountry> westAfricanCountries = [
  WestAfricanCountry(code: 'BJ', flag: '🇧🇯', names: {'fr': 'Bénin', 'en': 'Benin', 'es': 'Benín', 'pt': 'Benim'}, currency: 'XOF', language: 'fr', timezone: 'Africa/Porto-Novo', utcOffsetMinutes: 60, phonePrefix: '+229', taxIdLabel: 'IFU', registryLabel: 'RCCM'),
  WestAfricanCountry(code: 'BF', flag: '🇧🇫', names: {'fr': 'Burkina Faso', 'en': 'Burkina Faso', 'es': 'Burkina Faso', 'pt': 'Burkina Faso'}, currency: 'XOF', language: 'fr', timezone: 'Africa/Ouagadougou', utcOffsetMinutes: 0, phonePrefix: '+226', taxIdLabel: 'IFU', registryLabel: 'RCCM'),
  WestAfricanCountry(code: 'CV', flag: '🇨🇻', names: {'fr': 'Cap-Vert', 'en': 'Cape Verde', 'es': 'Cabo Verde', 'pt': 'Cabo Verde'}, currency: 'CVE', language: 'pt', timezone: 'Atlantic/Cape_Verde', utcOffsetMinutes: -60, phonePrefix: '+238', taxIdLabel: 'NIF', registryLabel: 'Registo comercial'),
  WestAfricanCountry(code: 'CI', flag: '🇨🇮', names: {'fr': "Côte d'Ivoire", 'en': "Côte d'Ivoire", 'es': 'Costa de Marfil', 'pt': 'Costa do Marfim'}, currency: 'XOF', language: 'fr', timezone: 'Africa/Abidjan', utcOffsetMinutes: 0, phonePrefix: '+225', taxIdLabel: 'NCC', registryLabel: 'RCCM'),
  WestAfricanCountry(code: 'GM', flag: '🇬🇲', names: {'fr': 'Gambie', 'en': 'The Gambia', 'es': 'Gambia', 'pt': 'Gâmbia'}, currency: 'GMD', language: 'en', timezone: 'Africa/Banjul', utcOffsetMinutes: 0, phonePrefix: '+220', taxIdLabel: 'TIN', registryLabel: "N° d'enregistrement"),
  WestAfricanCountry(code: 'GH', flag: '🇬🇭', names: {'fr': 'Ghana', 'en': 'Ghana', 'es': 'Ghana', 'pt': 'Gana'}, currency: 'GHS', language: 'en', timezone: 'Africa/Accra', utcOffsetMinutes: 0, phonePrefix: '+233', taxIdLabel: 'TIN', registryLabel: "N° d'enregistrement (ORC)"),
  WestAfricanCountry(code: 'GN', flag: '🇬🇳', names: {'fr': 'Guinée', 'en': 'Guinea', 'es': 'Guinea', 'pt': 'Guiné'}, currency: 'GNF', language: 'fr', timezone: 'Africa/Conakry', utcOffsetMinutes: 0, phonePrefix: '+224', taxIdLabel: 'NIF', registryLabel: 'RCCM'),
  WestAfricanCountry(code: 'GW', flag: '🇬🇼', names: {'fr': 'Guinée-Bissau', 'en': 'Guinea-Bissau', 'es': 'Guinea-Bisáu', 'pt': 'Guiné-Bissau'}, currency: 'XOF', language: 'pt', timezone: 'Africa/Bissau', utcOffsetMinutes: 0, phonePrefix: '+245', taxIdLabel: 'NIF', registryLabel: 'RCCM'),
  WestAfricanCountry(code: 'LR', flag: '🇱🇷', names: {'fr': 'Libéria', 'en': 'Liberia', 'es': 'Liberia', 'pt': 'Libéria'}, currency: 'LRD', language: 'en', timezone: 'Africa/Monrovia', utcOffsetMinutes: 0, phonePrefix: '+231', taxIdLabel: 'TIN', registryLabel: "N° d'enregistrement"),
  WestAfricanCountry(code: 'ML', flag: '🇲🇱', names: {'fr': 'Mali', 'en': 'Mali', 'es': 'Malí', 'pt': 'Mali'}, currency: 'XOF', language: 'fr', timezone: 'Africa/Bamako', utcOffsetMinutes: 0, phonePrefix: '+223', taxIdLabel: 'NIF', registryLabel: 'RCCM'),
  WestAfricanCountry(code: 'MR', flag: '🇲🇷', names: {'fr': 'Mauritanie', 'en': 'Mauritania', 'es': 'Mauritania', 'pt': 'Mauritânia'}, currency: 'MRU', language: 'fr', timezone: 'Africa/Nouakchott', utcOffsetMinutes: 0, phonePrefix: '+222', taxIdLabel: 'NIF', registryLabel: 'RC'),
  WestAfricanCountry(code: 'NE', flag: '🇳🇪', names: {'fr': 'Niger', 'en': 'Niger', 'es': 'Níger', 'pt': 'Níger'}, currency: 'XOF', language: 'fr', timezone: 'Africa/Niamey', utcOffsetMinutes: 60, phonePrefix: '+227', taxIdLabel: 'NIF', registryLabel: 'RCCM'),
  WestAfricanCountry(code: 'NG', flag: '🇳🇬', names: {'fr': 'Nigeria', 'en': 'Nigeria', 'es': 'Nigeria', 'pt': 'Nigéria'}, currency: 'NGN', language: 'en', timezone: 'Africa/Lagos', utcOffsetMinutes: 60, phonePrefix: '+234', taxIdLabel: 'TIN', registryLabel: 'RC (CAC)'),
  WestAfricanCountry(code: 'SN', flag: '🇸🇳', names: {'fr': 'Sénégal', 'en': 'Senegal', 'es': 'Senegal', 'pt': 'Senegal'}, currency: 'XOF', language: 'fr', timezone: 'Africa/Dakar', utcOffsetMinutes: 0, phonePrefix: '+221', taxIdLabel: 'NINEA', registryLabel: 'RCCM'),
  WestAfricanCountry(code: 'SL', flag: '🇸🇱', names: {'fr': 'Sierra Leone', 'en': 'Sierra Leone', 'es': 'Sierra Leona', 'pt': 'Serra Leoa'}, currency: 'SLE', language: 'en', timezone: 'Africa/Freetown', utcOffsetMinutes: 0, phonePrefix: '+232', taxIdLabel: 'TIN', registryLabel: "N° d'enregistrement"),
  WestAfricanCountry(code: 'TG', flag: '🇹🇬', names: {'fr': 'Togo', 'en': 'Togo', 'es': 'Togo', 'pt': 'Togo'}, currency: 'XOF', language: 'fr', timezone: 'Africa/Lome', utcOffsetMinutes: 0, phonePrefix: '+228', taxIdLabel: 'NIF', registryLabel: 'RCCM'),
];

WestAfricanCountry? countryByCode(String? code) {
  for (final c in westAfricanCountries) {
    if (c.code == code) return c;
  }
  return null;
}

/// Pays d'un établissement : le champ `country`, sinon déduit du fuseau horaire.
WestAfricanCountry? countryOfRestaurant(Map<String, dynamic>? restaurant) {
  final byCode = countryByCode(restaurant?['country'] as String?);
  if (byCode != null) return byCode;
  final tz = restaurant?['timezone'];
  for (final c in westAfricanCountries) {
    if (c.timezone == tz) return c;
  }
  return null;
}

/// Pays déduit des réglages du navigateur (ex. « fr-SN » → Sénégal).
WestAfricanCountry? countryFromLocale(String? locale) {
  final parts = (locale ?? '').split(RegExp('[-_]'));
  return parts.length > 1 ? countryByCode(parts.last.toUpperCase()) : null;
}

/// Langue officielle d'un pays ; français si le pays est inconnu.
String officialLanguageOf(String? countryCode) => countryByCode(countryCode)?.language ?? 'fr';

/// Jour d'activité (AAAA-MM-JJ) à l'heure locale du pays.
String businessDayKey(DateTime nowUtc, WestAfricanCountry? country) {
  final d = nowUtc.toUtc().add(Duration(minutes: country?.utcOffsetMinutes ?? 0));
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}
