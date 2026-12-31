import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resto_core/resto_core.dart';

import '../services/api.dart';
import '../services/session.dart';
import '../widgets/form_dialog.dart';
import 'remittance_tracking_page.dart';
import 'payments_admin_page.dart';
import 'commission_pages.dart';
import 'galaxy_admin_page.dart';
import 'password_pages.dart';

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

    return DefaultTabController(
      length: 5,
      child: Scaffold(
      appBar: AppBar(
        title: Text(tr('Administration SaaS')),
        bottom: TabBar(tabs: [
          Tab(icon: const Icon(Icons.business, color: RestoColors.blue), text: tr('Entreprises clientes')),
          Tab(icon: const Icon(Icons.travel_explore, color: RestoColors.purple), text: tr('Galaxie partenaire')),
          Tab(icon: const Icon(Icons.account_balance_wallet, color: RestoColors.green), text: tr('Commissions')),
          Tab(icon: const Icon(Icons.fact_check, color: RestoColors.teal), text: tr('Suivi des versements')),
          Tab(icon: const Icon(Icons.security, color: RestoColors.red), text: tr('Paiements et sécurité')),
        ]),
        actions: [
          const LanguageButton(),
          ProfileButton(login: session.user.email, role: tr('Super administrateur')),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _create(context),
        icon: const Icon(Icons.add_business),
        label: Text(tr('Nouvelle entreprise')),
      ),
      body: TabBarView(children: [
        SectionFrame(
          title: tr('Entreprises clientes'),
          icon: Icons.business,
          color: RestoColors.blue,
          child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: companies,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text(tr('Erreur : {0}', [snapshot.error])));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final docs = snapshot.data!.docs;
          if (docs.isEmpty) {
            return Center(
                child: Text(tr('Aucune entreprise. Créez la première.')));
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: docs.length,
            separatorBuilder: (context, index) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final c = docs[i].data();
              final status = '${c['status'] ?? 'active'}';
              final country = countryByCode(c['country'] as String?);
              final reason = c['statusReason'] as String?;
              return Opacity(
                opacity: status == 'deleted' ? 0.55 : 1,
                child: ListTile(
                  leading: Icon(status == 'active'
                      ? Icons.business
                      : status == 'deleted'
                          ? Icons.delete_forever
                          : Icons.pause_circle),
                  title: Text('${c['commercialName'] ?? ''}'),
                  subtitle: Text([
                    '${c['legalName'] ?? ''} · ${c['taxIdLabel'] ?? tr('ID fiscal')} ${c['taxId'] ?? ''} · ${country?.flag ?? ''} ${country?.name ?? c['country'] ?? ''} · ${c['currency'] ?? ''}',
                    if (status != 'active' && reason != null) tr('Motif : {0}', [reason]),
                  ].join('\n')),
                  isThreeLine: status != 'active' && reason != null,
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    Chip(
                      label: Text(status == 'deleted'
                          ? tr('Supprimé')
                          : subscriptionLabels[c['subscriptionStatus']] ?? '${c['subscriptionStatus'] ?? ''}'),
                    ),
                    if (status != 'deleted') _CompanyActions(company: docs[i]),
                  ]),
                ),
              );
            },
          );
        },
      ),
        ),
        SectionFrame(
          title: tr('Galaxie partenaire'),
          icon: Icons.travel_explore,
          color: RestoColors.purple,
          child: const GalaxyAdminTab(),
        ),
        SectionFrame(
          title: tr('Commissions'),
          icon: Icons.account_balance_wallet,
          color: RestoColors.green,
          child: const CommissionAdminTab(),
        ),
        SectionFrame(
          title: tr('Suivi des versements'),
          icon: Icons.fact_check,
          color: RestoColors.teal,
          child: const RemittanceTrackingTab(),
        ),
        SectionFrame(
          title: tr('Paiements et sécurité'),
          icon: Icons.security,
          color: RestoColors.red,
          child: const PaymentsAdminTab(),
        ),
      ]),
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
          context, tr('Entreprise créée'), result['invitationLink']);
    }
  }
}

/// Actions du super administrateur sur le compte d'une entreprise.
class _CompanyActions extends StatelessWidget {
  const _CompanyActions({required this.company});
  final QueryDocumentSnapshot<Map<String, dynamic>> company;

  @override
  Widget build(BuildContext context) {
    final c = company.data();
    final active = c['status'] == 'active';
    final cancelled = c['subscriptionStatus'] == 'cancelled';
    return PopupMenuButton<String>(
      tooltip: tr('Gérer le compte'),
      icon: const Icon(Icons.more_vert),
      onSelected: (action) => _run(context, action),
      itemBuilder: (_) => [
        if (active)
          PopupMenuItem(
            value: 'suspend',
            child: ListTile(leading: const Icon(Icons.pause_circle), title: Text(tr('Suspendre le compte'))),
          ),
        if (!active)
          PopupMenuItem(
            value: 'reactivate',
            child: ListTile(leading: const Icon(Icons.play_circle), title: Text(tr('Réactiver le compte'))),
          ),
        if (!cancelled)
          PopupMenuItem(
            value: 'cancel',
            child: ListTile(leading: const Icon(Icons.event_busy), title: Text(tr('Résilier l\'abonnement'))),
          ),
        PopupMenuItem(
          value: 'accounts',
          child: ListTile(leading: const Icon(Icons.manage_accounts), title: Text(tr('Comptes et mots de passe'))),
        ),
        PopupMenuItem(
          value: 'commission',
          child: ListTile(leading: const Icon(Icons.percent), title: Text(tr('Commission particulière'))),
        ),
        PopupMenuItem(
          value: 'delete',
          child: ListTile(
            leading: const Icon(Icons.delete_forever, color: Colors.red),
            title: Text(tr('Supprimer le compte'), style: const TextStyle(color: Colors.red)),
          ),
        ),
      ],
    );
  }

  Future<void> _run(BuildContext context, String action) async {
    if (action == 'accounts') {
      await showDialog<void>(
        context: context,
        builder: (_) => _CompanyAccountsDialog(companyId: company.id, companyName: '${company.data()['commercialName'] ?? ''}'),
      );
      return;
    }
    if (action == 'commission') {
      await showDialog<void>(context: context, builder: (_) => CompanyCommissionDialog(company: company));
      return;
    }
    final name = '${company.data()['commercialName'] ?? ''}';
    final done = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _CompanyActionDialog(companyId: company.id, companyName: name, action: action),
    );
    if (done != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(switch (action) {
        'suspend' => tr('Compte « {0} » suspendu.', [name]),
        'reactivate' => tr('Compte « {0} » réactivé.', [name]),
        'cancel' => tr('Abonnement de « {0} » résilié.', [name]),
        _ => tr('Compte « {0} » supprimé.', [name]),
      })));
    }
  }
}

class _CompanyActionDialog extends StatefulWidget {
  const _CompanyActionDialog({required this.companyId, required this.companyName, required this.action});
  final String companyId;
  final String companyName;
  final String action;

  @override
  State<_CompanyActionDialog> createState() => _CompanyActionDialogState();
}

class _CompanyActionDialogState extends State<_CompanyActionDialog> {
  final _reason = TextEditingController();
  final _confirm = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    _confirm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDelete = widget.action == 'delete';
    final (title, explanation, button) = switch (widget.action) {
      'suspend' => (
          tr('Suspendre le compte'),
          tr('Le personnel de « {0} » est déconnecté et ne peut plus se connecter. Les menus QR code et les bornes affichent « fermé ». Rien n\'est effacé : vous pourrez réactiver le compte.', [widget.companyName]),
          tr('Suspendre'),
        ),
      'reactivate' => (
          tr('Réactiver le compte'),
          tr('Le personnel de « {0} » retrouve son accès et les établissements rouvrent au public.', [widget.companyName]),
          tr('Réactiver'),
        ),
      'cancel' => (
          tr('Résilier l\'abonnement'),
          tr('L\'abonnement de « {0} » prend fin : l\'accès est coupé comme pour une suspension. Les données sont conservées ; une réactivation repart sur un abonnement actif.', [widget.companyName]),
          tr('Résilier'),
        ),
      _ => (
          tr('Supprimer le compte'),
          tr('Action définitive. Les comptes du personnel, leurs données personnelles et les photos de « {0} » sont effacés. Les pièces comptables (commandes, paiements, tickets, statistiques, journal d\'audit) sont conservées 10 ans, comme l\'exige la loi.', [widget.companyName]),
          tr('Supprimer définitivement'),
        ),
    };
    return FormDialog(
      title: title,
      submitLabel: button,
      fieldsBuilder: (_) => [
        Text(explanation,
            style: TextStyle(color: isDelete ? Colors.red.shade800 : null, fontWeight: isDelete ? FontWeight.w600 : null)),
        const SizedBox(height: 8),
        requiredField(_reason, tr('Motif (gardé dans le journal d\'audit)'), minLength: 3),
        if (isDelete)
          TextFormField(
            controller: _confirm,
            decoration: InputDecoration(
              labelText: tr('Pour confirmer, tapez le nom commercial : {0}', [widget.companyName]),
            ),
            validator: (v) => (v ?? '').trim().toLowerCase() == widget.companyName.trim().toLowerCase()
                ? null
                : tr('Le nom ne correspond pas.'),
          ),
      ],
      onSubmit: () => Api.instance.manageCompany(
        companyId: widget.companyId,
        action: widget.action,
        reason: _reason.text.trim(),
        confirmName: isDelete ? _confirm.text.trim() : null,
      ),
    );
  }
}

/// Statuts d'abonnement (cahier des charges, § 11).
Map<String, String> get subscriptionLabels => {
  'trial': tr('Essai gratuit'),
  'active': tr('Actif'),
  'pending_payment': tr('En attente de paiement'),
  'payment_failed': tr('Paiement échoué'),
  'suspended': tr('Suspendu'),
  'cancelled': tr('Résilié'),
  'expired': tr('Expiré'),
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
    final country = countryByCode(_country)!;
    return FormDialog(
      title: tr('Nouvelle entreprise'),
      submitLabel: tr('Créer'),
      fieldsBuilder: (_) => [
        DropdownButtonFormField<String>(
          initialValue: _country,
          decoration: InputDecoration(labelText: tr('Pays')),
          items: [
            // Les 16 pays d'Afrique de l'Ouest, triés par nom dans la langue active.
            for (final c in [...westAfricanCountries]..sort((a, b) => a.name.compareTo(b.name)))
              DropdownMenuItem(value: c.code, child: Text('${c.flag}  ${c.name}  ·  ${c.currency}')),
          ],
          onChanged: (c) => setState(() => _country = c ?? _country),
        ),
        requiredField(_legalName, tr('Raison sociale')),
        requiredField(_commercialName, tr('Nom commercial')),
        requiredField(_taxId, country.taxIdLabel, minLength: 5),
        requiredField(_rccm, country.registryLabel, minLength: 5),
        requiredField(_address, tr('Adresse du siège'), minLength: 5),
        requiredField(_phone, tr('Téléphone'),
            minLength: 6,
            keyboardType: TextInputType.phone,
            hint: '${country.phonePrefix} …'),
        requiredField(_email, tr('E-mail de l\'entreprise'),
            keyboardType: TextInputType.emailAddress),
        requiredField(_representative, tr('Responsable légal')),
        const Divider(),
        Text(tr('Administrateur du compte')),
        requiredField(_adminFirst, tr('Prénom'), minLength: 1),
        requiredField(_adminLast, tr('Nom'), minLength: 1),
        requiredField(_adminEmail, tr('E-mail de l\'administrateur'),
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

/// Super administrateur : comptes d'une entreprise cliente, avec la
/// modification de leurs identifiants et mots de passe.
class _CompanyAccountsDialog extends StatefulWidget {
  const _CompanyAccountsDialog({required this.companyId, required this.companyName});
  final String companyId;
  final String companyName;

  @override
  State<_CompanyAccountsDialog> createState() => _CompanyAccountsDialogState();
}

class _CompanyAccountsDialogState extends State<_CompanyAccountsDialog> {
  late Future<Map<String, dynamic>> _accounts = Api.instance.companyAccounts(widget.companyId);

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(tr('Comptes de « {0} »', [widget.companyName])),
      content: SizedBox(
        width: 560,
        child: FutureBuilder<Map<String, dynamic>>(
          future: _accounts,
          builder: (context, s) {
            if (s.hasError) return Text('${s.error}');
            if (!s.hasData) return const SizedBox(height: 80, child: Center(child: CircularProgressIndicator()));
            final accounts = [for (final a in (s.data!['accounts'] as List? ?? const [])) Map<String, dynamic>.from(a as Map)]
              ..sort((a, b) {
                // Administrateurs et propriétaires en premier.
                int rank(Map<String, dynamic> x) => switch (x['role']) { 'company_admin' => 0, 'owner' => 1, 'manager' => 2, _ => 3 };
                return rank(a).compareTo(rank(b));
              });
            if (accounts.isEmpty) return Text(tr('Aucun compte.'));
            return ListView(shrinkWrap: true, children: [
              for (final a in accounts)
                ListTile(
                  leading: const Icon(Icons.person),
                  title: Text('${a['name']}'.isEmpty ? '—' : '${a['name']}'),
                  subtitle: Text('${a['username'] ?? a['email'] ?? ''} · ${roleLabels[a['role']] ?? a['role'] ?? ''}'),
                  trailing: TextButton.icon(
                    icon: const Icon(Icons.key),
                    label: Text(tr('Modifier')),
                    onPressed: () async {
                      await showSetCredentialsDialog(context,
                          uid: '${a['uid']}', name: '${a['name']}',
                          email: a['email'] as String?, username: a['username'] as String?);
                      setState(() => _accounts = Api.instance.companyAccounts(widget.companyId));
                    },
                  ),
                ),
            ]);
          },
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(tr('Fermer')))],
    );
  }
}
