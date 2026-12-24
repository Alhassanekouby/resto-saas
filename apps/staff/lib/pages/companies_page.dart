import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../services/api.dart';
import '../services/session.dart';
import '../widgets/form_dialog.dart';

/// Écran du super administrateur : liste et création des entreprises (F1).
class CompaniesPage extends StatelessWidget {
  const CompaniesPage({super.key, required this.session});
  final Session session;

  @override
  Widget build(BuildContext context) {
    final companies = FirebaseFirestore.instance
        .collection('companies')
        .orderBy('createdAt', descending: true)
        .snapshots();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Administration SaaS — Entreprises clientes'),
        actions: [
          Center(child: Text(session.user.email ?? '')),
          IconButton(
            tooltip: 'Se déconnecter',
            icon: const Icon(Icons.logout),
            onPressed: () => FirebaseAuth.instance.signOut(),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _create(context),
        icon: const Icon(Icons.add_business),
        label: const Text('Nouvelle entreprise'),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: companies,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Erreur : ${snapshot.error}'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final docs = snapshot.data!.docs;
          if (docs.isEmpty) {
            return const Center(
                child: Text('Aucune entreprise. Créez la première.'));
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: docs.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final c = docs[i].data();
              return ListTile(
                leading: const Icon(Icons.business),
                title: Text('${c['commercialName'] ?? ''}'),
                subtitle: Text(
                    '${c['legalName'] ?? ''} · ${c['taxIdLabel'] ?? 'ID fiscal'} ${c['taxId'] ?? ''} · ${c['country'] ?? ''} · ${c['currency'] ?? ''}'),
                trailing: Chip(
                    label: Text(subscriptionLabels[c['subscriptionStatus']] ??
                        '${c['subscriptionStatus'] ?? ''}')),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _create(BuildContext context) async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => const _CreateCompanyDialog(),
    );
    if (result != null && context.mounted) {
      await showInvitationLink(
          context, 'Entreprise créée', result['invitationLink']);
    }
  }
}

/// Statuts d'abonnement (cahier des charges, § 11).
const Map<String, String> subscriptionLabels = {
  'trial': 'Essai gratuit',
  'active': 'Actif',
  'pending_payment': 'En attente de paiement',
  'payment_failed': 'Paiement échoué',
  'suspended': 'Suspendu',
  'cancelled': 'Résilié',
  'expired': 'Expiré',
};

/// Pays pris en charge (doit correspondre à functions/src/domain/countries.ts).
const Map<String, ({String name, String taxIdLabel, String phoneHint})>
    supportedCountries = {
  'GN': (name: 'Guinée', taxIdLabel: 'NIF', phoneHint: '+224 …'),
  'SN': (name: 'Sénégal', taxIdLabel: 'NINEA', phoneHint: '+221 …'),
};

class _CreateCompanyDialog extends StatefulWidget {
  const _CreateCompanyDialog();

  @override
  State<_CreateCompanyDialog> createState() => _CreateCompanyDialogState();
}

class _CreateCompanyDialogState extends State<_CreateCompanyDialog> {
  String _country = 'GN';
  final _legalName = TextEditingController();
  final _commercialName = TextEditingController();
  final _taxId = TextEditingController();
  final _rccm = TextEditingController();
  final _address = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _representative = TextEditingController();
  final _adminFirst = TextEditingController();
  final _adminLast = TextEditingController();
  final _adminEmail = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final country = supportedCountries[_country]!;
    return FormDialog(
      title: 'Nouvelle entreprise',
      submitLabel: 'Créer',
      fieldsBuilder: (_) => [
        DropdownButtonFormField<String>(
          initialValue: _country,
          decoration: const InputDecoration(labelText: 'Pays'),
          items: [
            for (final e in supportedCountries.entries)
              DropdownMenuItem(value: e.key, child: Text(e.value.name)),
          ],
          onChanged: (c) => setState(() => _country = c ?? _country),
        ),
        requiredField(_legalName, 'Raison sociale'),
        requiredField(_commercialName, 'Nom commercial'),
        requiredField(_taxId, country.taxIdLabel, minLength: 5),
        requiredField(_rccm, 'RCCM', minLength: 5),
        requiredField(_address, 'Adresse du siège', minLength: 5),
        requiredField(_phone, 'Téléphone',
            minLength: 6,
            keyboardType: TextInputType.phone,
            hint: country.phoneHint),
        requiredField(_email, 'E-mail de l\'entreprise',
            keyboardType: TextInputType.emailAddress),
        requiredField(_representative, 'Responsable légal'),
        const Divider(),
        const Text('Administrateur du compte'),
        requiredField(_adminFirst, 'Prénom', minLength: 1),
        requiredField(_adminLast, 'Nom', minLength: 1),
        requiredField(_adminEmail, 'E-mail de l\'administrateur',
            keyboardType: TextInputType.emailAddress),
      ],
      onSubmit: () => Api.instance.createCompany({
        'legalName': _legalName.text,
        'commercialName': _commercialName.text,
        'country': _country,
        'taxId': _taxId.text,
        'rccm': _rccm.text,
        'headOfficeAddress': _address.text,
        'phone': _phone.text,
        'email': _email.text,
        'legalRepresentative': _representative.text,
        'admin': {
          'firstName': _adminFirst.text,
          'lastName': _adminLast.text,
          'email': _adminEmail.text,
        },
      }),
    );
  }
}
