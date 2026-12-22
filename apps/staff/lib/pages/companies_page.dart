import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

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
                    '${c['legalName'] ?? ''} · NINEA ${c['ninea'] ?? ''} · ${c['country'] ?? ''}'),
                trailing: Chip(label: Text('${c['subscriptionStatus'] ?? ''}')),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _create(BuildContext context) async {
    final legalName = TextEditingController();
    final commercialName = TextEditingController();
    final ninea = TextEditingController();
    final rccm = TextEditingController();
    final address = TextEditingController();
    final phone = TextEditingController();
    final email = TextEditingController();
    final representative = TextEditingController();
    final adminFirst = TextEditingController();
    final adminLast = TextEditingController();
    final adminEmail = TextEditingController();

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => FormDialog(
        title: 'Nouvelle entreprise (Sénégal)',
        submitLabel: 'Créer',
        fieldsBuilder: (_) => [
          requiredField(legalName, 'Raison sociale'),
          requiredField(commercialName, 'Nom commercial'),
          requiredField(ninea, 'NINEA', minLength: 7),
          requiredField(rccm, 'RCCM', minLength: 5),
          requiredField(address, 'Adresse du siège', minLength: 5),
          requiredField(phone, 'Téléphone', minLength: 6,
              keyboardType: TextInputType.phone, hint: '+221 …'),
          requiredField(email, 'E-mail de l\'entreprise',
              keyboardType: TextInputType.emailAddress),
          requiredField(representative, 'Responsable légal'),
          const Divider(),
          const Text('Administrateur du compte'),
          requiredField(adminFirst, 'Prénom', minLength: 1),
          requiredField(adminLast, 'Nom', minLength: 1),
          requiredField(adminEmail, 'E-mail de l\'administrateur',
              keyboardType: TextInputType.emailAddress),
        ],
        onSubmit: () => Api.instance.createCompany({
          'legalName': legalName.text,
          'commercialName': commercialName.text,
          'country': 'SN',
          'ninea': ninea.text,
          'rccm': rccm.text,
          'headOfficeAddress': address.text,
          'phone': phone.text,
          'email': email.text,
          'legalRepresentative': representative.text,
          'admin': {
            'firstName': adminFirst.text,
            'lastName': adminLast.text,
            'email': adminEmail.text,
          },
        }),
      ),
    );

    if (result != null && context.mounted) {
      await showInvitationLink(
          context, 'Entreprise créée', result['invitationLink']);
    }
  }
}
