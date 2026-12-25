import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

import '../services/api.dart';
import '../services/firebase_config.dart';
import '../services/session.dart';
import '../widgets/form_dialog.dart';
import 'cashier_page.dart';
import 'dashboard_page.dart';
import 'floor_page.dart';
import 'kitchen_page.dart';
import 'menu_page.dart';
import 'waiter_page.dart';

/// Espace de l'administrateur client et du propriétaire :
/// établissements (F2) et employés (F3).
class CompanyHomePage extends StatelessWidget {
  const CompanyHomePage({super.key, required this.session});
  final Session session;

  DocumentReference<Map<String, dynamic>> get _company =>
      FirebaseFirestore.instance.collection('companies').doc(session.companyId);

  @override
  Widget build(BuildContext context) {
    // Onglets selon le rôle : le gérant ne voit que le menu de ses établissements.
    final tabs = <(Tab, Widget)>[
      if (session.canManageCompany) ...[
        (
          const Tab(icon: Icon(Icons.storefront), text: 'Établissements'),
          _RestaurantsTab(session: session, company: _company),
        ),
        (
          const Tab(icon: Icon(Icons.groups), text: 'Employés'),
          _EmployeesTab(session: session, company: _company),
        ),
      ],
      (
        const Tab(icon: Icon(Icons.restaurant_menu), text: 'Menu'),
        MenuTab(session: session, company: _company),
      ),
      (
        const Tab(icon: Icon(Icons.room_service), text: 'Prise de commande'),
        WaiterTab(session: session, company: _company),
      ),
      (
        const Tab(icon: Icon(Icons.table_restaurant), text: 'Salle'),
        FloorTab(session: session, company: _company),
      ),
      (
        const Tab(icon: Icon(Icons.soup_kitchen), text: 'Cuisine'),
        KitchenTab(session: session, company: _company),
      ),
      if (session.canCash)
        (
          const Tab(icon: Icon(Icons.point_of_sale), text: 'Caisse'),
          CashierTab(session: session, company: _company),
        ),
      if (session.canEditCatalog)
        (
          const Tab(icon: Icon(Icons.insights), text: 'Tableau de bord'),
          DashboardTab(session: session, company: _company),
        ),
    ];

    return DefaultTabController(
      length: tabs.length,
      child: Scaffold(
        appBar: AppBar(
          title: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            stream: _company.snapshots(),
            builder: (context, s) =>
                Text('${s.data?.data()?['commercialName'] ?? 'Mon entreprise'}'),
          ),
          actions: [
            Center(
                child: Text(
                    '${session.user.email} · ${roleLabels[session.role] ?? ''}')),
            IconButton(
              tooltip: 'Se déconnecter',
              icon: const Icon(Icons.logout),
              onPressed: () => FirebaseAuth.instance.signOut(),
            ),
          ],
          bottom: TabBar(isScrollable: tabs.length > 5, tabs: [for (final t in tabs) t.$1]),
        ),
        body: TabBarView(children: [for (final t in tabs) t.$2]),
      ),
    );
  }
}

class _RestaurantsTab extends StatelessWidget {
  const _RestaurantsTab({required this.session, required this.company});
  final Session session;
  final DocumentReference<Map<String, dynamic>> company;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _create(context),
        icon: const Icon(Icons.add),
        label: const Text('Nouvel établissement'),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: company.collection('restaurants').orderBy('name').snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Erreur : ${snapshot.error}'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final docs = snapshot.data!.docs;
          if (docs.isEmpty) {
            return const Center(child: Text('Aucun établissement.'));
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              for (final d in docs)
                ListTile(
                  leading: const Icon(Icons.restaurant),
                  title: Text('${d.data()['name']}'),
                  subtitle: Text(
                      '${d.data()['code']} · ${d.data()['address']} · ${d.data()['timezone']} · ${d.data()['currency']}'),
                  trailing: IconButton(
                    tooltip: 'Liens du menu client (QR code)',
                    icon: const Icon(Icons.qr_code_2),
                    onPressed: () => _showClientLinks(context, d.id),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  /// Liens de l'application client pour cet établissement, avec des
  /// boutons pour les copier ou les ouvrir sans risque de les tronquer.
  Future<void> _showClientLinks(BuildContext context, String restaurantId) {
    String link(Map<String, String> extra) => Uri.parse(FirebaseConfig.clientAppUrl)
        .replace(queryParameters: {'c': session.companyId!, 'r': restaurantId, ...extra})
        .toString();
    final links = <(String, String)>[
      ('À emporter (menu client)', link({})),
      ('Borne de commande', link({'mode': 'kiosk'})),
      ('Écran public (télévision de la salle)', link({'mode': 'display'})),
    ];
    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Liens de l\'établissement'),
        content: SizedBox(
          width: 560,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Les QR codes de chaque table sont dans l\'onglet Salle.'),
              const SizedBox(height: 8),
              for (final (label, url) in links)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(label),
                  subtitle: SelectableText(url),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Copier le lien',
                        icon: const Icon(Icons.copy),
                        onPressed: () async {
                          await Clipboard.setData(ClipboardData(text: url));
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Lien copié.')));
                          }
                        },
                      ),
                      IconButton(
                        tooltip: 'Ouvrir dans un nouvel onglet',
                        icon: const Icon(Icons.open_in_new),
                        onPressed: () => web.window.open(url, '_blank'),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        actions: [
          FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Fermer')),
        ],
      ),
    );
  }

  Future<void> _create(BuildContext context) async {
    final name = TextEditingController();
    final code = TextEditingController();
    final address = TextEditingController();
    final phone = TextEditingController();
    final email = TextEditingController();
    final cuisine = TextEditingController();
    final capacity = TextEditingController();

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => FormDialog(
        title: 'Nouvel établissement',
        submitLabel: 'Créer',
        fieldsBuilder: (_) => [
          requiredField(name, 'Nom du restaurant'),
          requiredField(code, 'Code établissement', hint: 'ex. DKR-01'),
          requiredField(address, 'Adresse', minLength: 5),
          requiredField(phone, 'Téléphone', minLength: 6,
              keyboardType: TextInputType.phone),
          requiredField(email, 'E-mail (facultatif)',
              optional: true, keyboardType: TextInputType.emailAddress),
          requiredField(cuisine, 'Type de restauration (facultatif)',
              optional: true),
          TextFormField(
            controller: capacity,
            decoration:
                const InputDecoration(labelText: 'Capacité (places, facultatif)'),
            keyboardType: TextInputType.number,
            validator: (v) => (v == null || v.isEmpty || int.tryParse(v) != null)
                ? null
                : 'Nombre entier attendu',
          ),
        ],
        onSubmit: () => Api.instance.createRestaurant({
          'companyId': session.companyId,
          'name': name.text,
          'code': code.text,
          'address': address.text,
          'phone': phone.text,
          if (email.text.trim().isNotEmpty) 'email': email.text,
          if (cuisine.text.trim().isNotEmpty) 'cuisineType': cuisine.text,
          if (capacity.text.trim().isNotEmpty)
            'capacity': int.parse(capacity.text.trim()),
        }),
      ),
    );

    if (result != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Établissement créé.')));
    }
  }
}

class _EmployeesTab extends StatelessWidget {
  const _EmployeesTab({required this.session, required this.company});
  final Session session;
  final DocumentReference<Map<String, dynamic>> company;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _invite(context),
        icon: const Icon(Icons.person_add),
        label: const Text('Inviter un employé'),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: company.collection('employees').orderBy('lastName').snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Erreur : ${snapshot.error}'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final docs = snapshot.data!.docs;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              for (final d in docs)
                ListTile(
                  leading: const Icon(Icons.person),
                  title: Text('${d.data()['firstName']} ${d.data()['lastName']}'),
                  subtitle: Text(
                      '${d.data()['email']} · ${roleLabels[d.data()['role']] ?? d.data()['role']}'),
                  trailing: Chip(label: Text('${d.data()['status']}')),
                ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _invite(BuildContext context) async {
    final restaurants = await company.collection('restaurants').orderBy('name').get();
    if (!context.mounted) return;

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _InviteDialog(
        companyId: session.companyId!,
        callerRole: session.role ?? '',
        restaurants: restaurants.docs,
      ),
    );

    if (result != null && context.mounted) {
      await showInvitationLink(
          context, 'Employé invité', result['invitationLink']);
    }
  }
}

class _InviteDialog extends StatefulWidget {
  const _InviteDialog({
    required this.companyId,
    required this.callerRole,
    required this.restaurants,
  });

  final String companyId;
  final String callerRole;
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> restaurants;

  @override
  State<_InviteDialog> createState() => _InviteDialogState();
}

class _InviteDialogState extends State<_InviteDialog> {
  final _first = TextEditingController();
  final _last = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final Set<String> _selected = {};
  late String _role = _roles.last;

  /// Rôles que l'appelant a le droit d'attribuer (vérifié aussi côté serveur).
  List<String> get _roles => widget.callerRole == 'company_admin'
      ? const ['company_admin', 'owner', 'manager', 'server', 'cook', 'cashier']
      : const ['owner', 'manager', 'server', 'cook', 'cashier'];

  bool get _needsRestaurants =>
      _role != 'company_admin' && _role != 'owner';

  @override
  Widget build(BuildContext context) {
    return FormDialog(
      title: 'Inviter un employé',
      submitLabel: 'Inviter',
      fieldsBuilder: (_) => [
        requiredField(_first, 'Prénom', minLength: 1),
        requiredField(_last, 'Nom', minLength: 1),
        requiredField(_email, 'E-mail', keyboardType: TextInputType.emailAddress),
        requiredField(_phone, 'Téléphone (facultatif)',
            optional: true, minLength: 6, keyboardType: TextInputType.phone),
        DropdownButtonFormField<String>(
          initialValue: _role,
          decoration: const InputDecoration(labelText: 'Rôle'),
          items: [
            for (final r in _roles)
              DropdownMenuItem(value: r, child: Text(roleLabels[r] ?? r)),
          ],
          onChanged: (r) => setState(() => _role = r ?? _role),
        ),
        if (_needsRestaurants) ...[
          const Text('Établissements autorisés'),
          if (widget.restaurants.isEmpty)
            const Text('Créez d\'abord un établissement.'),
          for (final r in widget.restaurants)
            CheckboxListTile(
              dense: true,
              value: _selected.contains(r.id),
              title: Text('${r.data()['name']} (${r.data()['code']})'),
              onChanged: (v) => setState(() {
                if (v == true) {
                  _selected.add(r.id);
                } else {
                  _selected.remove(r.id);
                }
              }),
            ),
        ],
      ],
      onSubmit: () {
        if (_needsRestaurants && _selected.isEmpty) {
          throw ApiException('Choisissez au moins un établissement.');
        }
        return Api.instance.inviteEmployee({
          'companyId': widget.companyId,
          'firstName': _first.text,
          'lastName': _last.text,
          'email': _email.text,
          if (_phone.text.trim().isNotEmpty) 'phone': _phone.text,
          'role': _role,
          'restaurantIds': _needsRestaurants ? _selected.toList() : <String>[],
        });
      },
    );
  }
}
