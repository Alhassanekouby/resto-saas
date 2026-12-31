import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resto_core/resto_core.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api.dart';
import '../services/firebase_config.dart';
import '../services/session.dart';
import '../widgets/form_dialog.dart';
import '../widgets/restaurant_info_dialog.dart';
import 'cashier_page.dart';
import 'dashboard_page.dart';
import 'floor_page.dart';
import 'kitchen_page.dart';
import 'commission_pages.dart';
import 'loyalty_pages.dart';
import 'menu_page.dart';
import 'messages_page.dart';
import 'merchant_accounts_page.dart';
import 'waiter_page.dart';
import 'password_pages.dart';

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
    // Onglet (3e valeur) : true = regroupé dans l'encadré jaune et bleu.
    final tabs = <(Widget, Widget, bool)>[
      if (session.canManageCompany) ...[
        (
          Tab(icon: Icon(Icons.storefront, color: RestoColors.green), text: tr('Établissements')),
          _section(tr('Établissements'), Icons.storefront, RestoColors.green, _RestaurantsTab(session: session, company: _company)),
          false,
        ),
        (
          Tab(icon: Icon(Icons.groups, color: RestoColors.indigo), text: tr('Employés')),
          _section(tr('Employés'), Icons.groups, RestoColors.indigo, _EmployeesTab(session: session, company: _company)),
          false,
        ),
      ],
      (
        Tab(icon: Icon(Icons.restaurant_menu, color: RestoColors.orange), text: tr('Menu')),
        _section(tr('Menu'), Icons.restaurant_menu, RestoColors.orange, MenuTab(session: session, company: _company)),
        false,
      ),
      (
        Tab(icon: Icon(Icons.room_service, color: RestoColors.teal), text: tr('Prise de commande')),
        _section(tr('Prise de commande'), Icons.room_service, RestoColors.teal, WaiterTab(session: session, company: _company)),
        false,
      ),
      // Messages des clients (tchat des commandes), avec le nombre de non-lus.
      (
        Tab(
          icon: ValueListenableBuilder<int>(
            valueListenable: unreadCustomerMessages,
            builder: (context, n, _) => Badge(
              isLabelVisible: n > 0,
              label: Text('$n'),
              child: const Icon(Icons.forum, color: RestoColors.purple),
            ),
          ),
          text: tr('Messages'),
        ),
        _section(tr('Messages'), Icons.forum, RestoColors.purple, MessagesTab(session: session, company: _company)),
        false,
      ),
      (
        Tab(icon: Icon(Icons.table_restaurant, color: RestoColors.brown), text: tr('Salle')),
        _section(tr('Salle'), Icons.table_restaurant, RestoColors.brown, FloorTab(session: session, company: _company)),
        false,
      ),
      (
        Tab(icon: Icon(Icons.soup_kitchen, color: RestoColors.red), text: tr('Cuisine')),
        _section(tr('Cuisine'), Icons.soup_kitchen, RestoColors.red, KitchenTab(session: session, company: _company)),
        false,
      ),
      if (session.canCash)
        (
          Tab(icon: Icon(Icons.point_of_sale, color: RestoColors.blue), text: tr('Caisse')),
          _section(tr('Caisse'), Icons.point_of_sale, RestoColors.blue, CashierTab(session: session, company: _company)),
          false,
        ),
      if (session.canEditCatalog)
        (
          Tab(icon: Icon(Icons.insights, color: RestoColors.green), text: tr('Tableau de bord')),
          _section(tr('Tableau de bord'), Icons.insights, RestoColors.green, DashboardTab(session: session, company: _company)),
          false,
        ),
      // Comptes Orange Money, Wave, MTN MoMo de chaque établissement.
      if (session.canEditCatalog)
        (
          Tab(icon: Icon(Icons.account_balance, color: RestoColors.teal), text: tr('Encaissement en ligne')),
          _section(tr('Encaissement en ligne'), Icons.account_balance, RestoColors.teal, MerchantAccountsTab(session: session, company: _company)),
          false,
        ),
      // Commission de la plateforme : demandes de reversement à payer.
      if (session.canManageCompany)
        (
          Tab(icon: Icon(Icons.account_balance_wallet, color: RestoColors.blue), text: tr('Plateforme'), height: 54, iconMargin: const EdgeInsets.only(bottom: 2)),
          _section(tr('Plateforme'), Icons.account_balance_wallet, RestoColors.blue, CompanyCommissionTab(companyId: session.companyId!)),
          true,
        ),
      // Fidélité : clients du menu QR code, coupons, parrainage.
      if (session.canEditCatalog) ...[
        (
          Tab(icon: Icon(Icons.people_alt, color: RestoColors.blue), text: tr('Clients'), height: 54, iconMargin: const EdgeInsets.only(bottom: 2)),
          _section(tr('Clients'), Icons.people_alt, RestoColors.blue, CustomersTab(session: session, company: _company)),
          true,
        ),
        (
          Tab(icon: Icon(Icons.local_offer, color: RestoColors.blue), text: tr('Coupons'), height: 54, iconMargin: const EdgeInsets.only(bottom: 2)),
          _section(tr('Coupons'), Icons.local_offer, RestoColors.blue, CouponsTab(session: session, company: _company)),
          true,
        ),
      ],
    ];

    return CustomerMessageWatcher(
      session: session,
      company: _company,
      child: DefaultTabController(
      length: tabs.length,
      child: Scaffold(
        appBar: AppBar(
          title: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            stream: _company.snapshots(),
            builder: (context, s) =>
                Text('${s.data?.data()?['commercialName'] ?? tr('Mon entreprise')}'),
          ),
          actions: [
            const LanguageButton(),
            ProfileButton(login: session.user.email, role: roleLabels[session.role]),
          ],
          bottom: TabBar(
            isScrollable: tabs.length > 5,
            tabAlignment: tabs.length > 5 ? TabAlignment.start : null,
            labelPadding: EdgeInsets.zero,
            tabs: [
              for (var i = 0; i < tabs.length; i++)
                _framedTab(
                  tabs[i].$1,
                  grouped: tabs[i].$3,
                  first: tabs[i].$3 && (i == 0 || !tabs[i - 1].$3),
                  last: tabs[i].$3 && (i == tabs.length - 1 || !tabs[i + 1].$3),
                ),
            ],
          ),
        ),
        body: TabBarView(children: [for (final t in tabs) t.$2]),
      ),
      ),
    );
  }
}

/// Contenu d'une rubrique : encadré jaune + couleur propre à la rubrique.
Widget _section(String title, IconData icon, Color color, Widget body) =>
    SectionFrame(title: title, icon: icon, color: color, child: body);

/// Onglet de la barre ; les onglets regroupés (Plateforme, Clients, Coupons)
/// forment un seul encadré épais jaune (extérieur) et bleu (intérieur).
PreferredSizeWidget _framedTab(Widget tab, {required bool grouped, required bool first, required bool last}) {
  const height = 72.0;
  const padding = EdgeInsets.symmetric(horizontal: 16);
  if (!grouped) {
    return PreferredSize(
      preferredSize: const Size.fromHeight(height),
      child: Padding(padding: padding, child: tab),
    );
  }
  const yellow = BorderSide(color: RestoColors.yellow, width: 4);
  const blue = BorderSide(color: RestoColors.blue, width: 3);
  return PreferredSize(
    preferredSize: const Size.fromHeight(height),
    child: Container(
      margin: EdgeInsets.only(top: 2, bottom: 2, left: first ? 8 : 0, right: last ? 8 : 0),
      decoration: BoxDecoration(
        color: RestoColors.yellow.withValues(alpha: 0.08),
        border: Border(top: yellow, bottom: yellow, left: first ? yellow : BorderSide.none, right: last ? yellow : BorderSide.none),
      ),
      child: Container(
        decoration: BoxDecoration(
          border: Border(top: blue, bottom: blue, left: first ? blue : BorderSide.none, right: last ? blue : BorderSide.none),
        ),
        padding: padding,
        child: tab,
      ),
    ),
  );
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
        label: Text(tr('Nouvel établissement')),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: company.collection('restaurants').orderBy('name').snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text(tr('Erreur : {0}', [snapshot.error])));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final docs = snapshot.data!.docs;
          if (docs.isEmpty) {
            return Center(child: Text(tr('Aucun établissement.')));
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              for (final d in docs)
                ListTile(
                  leading: const Icon(Icons.restaurant),
                  title: Text('${d.data()['name']}'),
                  subtitle: Text(
                      '${d.data()['code']} · ${d.data()['address']}${d.data()['city'] != null ? ', ${d.data()['city']}' : ''} · ${d.data()['timezone']} · ${d.data()['currency']}'),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(
                      tooltip: tr('Fiche de l\'établissement'),
                      icon: const Icon(Icons.edit_location_alt),
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (_) => RestaurantInfoDialog(restaurant: d),
                      ),
                    ),
                    IconButton(
                      tooltip: tr('Liens du menu client (QR code)'),
                      icon: const Icon(Icons.qr_code_2),
                      onPressed: () => _showClientLinks(context, d.id),
                    ),
                  ]),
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
      (tr('À emporter (menu client)'), link({})),
      (tr('Borne de commande'), link({'mode': 'kiosk'})),
      (tr('Écran public (télévision de la salle)'), link({'mode': 'display'})),
      (tr('Tableau du menu (diaporama des produits)'), link({'mode': 'menu'})),
    ];
    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('Liens de l\'établissement')),
        content: SizedBox(
          width: 560,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr('Les QR codes de chaque table sont dans l\'onglet Salle.')),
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
                        tooltip: tr('Copier le lien'),
                        icon: const Icon(Icons.copy),
                        onPressed: () async {
                          await Clipboard.setData(ClipboardData(text: url));
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(tr('Lien copié.'))));
                          }
                        },
                      ),
                      IconButton(
                        tooltip: tr('Ouvrir dans un nouvel onglet'),
                        icon: const Icon(Icons.open_in_new),
                        onPressed: () => launchUrl(Uri.parse(url), webOnlyWindowName: '_blank'),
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
              child: Text(tr('Fermer'))),
        ],
      ),
    );
  }

  Future<void> _create(BuildContext context) async {
    final name = TextEditingController();
    final code = TextEditingController();
    final address = TextEditingController();
    final city = TextEditingController();
    final phone = TextEditingController();
    final email = TextEditingController();
    final cuisine = TextEditingController();
    final capacity = TextEditingController();

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => FormDialog(
        title: tr('Nouvel établissement'),
        submitLabel: tr('Créer'),
        fieldsBuilder: (_) => [
          requiredField(name, tr('Nom du restaurant')),
          requiredField(code, tr('Code établissement'), hint: tr('ex. DKR-01')),
          requiredField(address, tr('Adresse'), minLength: 5),
          requiredField(city, tr('Ville'), minLength: 2),
          requiredField(phone, tr('Téléphone'), minLength: 6,
              keyboardType: TextInputType.phone),
          requiredField(email, tr('E-mail (facultatif)'),
              optional: true, keyboardType: TextInputType.emailAddress),
          requiredField(cuisine, tr('Type de restauration (facultatif)'),
              optional: true),
          TextFormField(
            controller: capacity,
            decoration:
                InputDecoration(labelText: tr('Capacité (places, facultatif)')),
            keyboardType: TextInputType.number,
            validator: (v) => (v == null || v.isEmpty || int.tryParse(v) != null)
                ? null
                : tr('Nombre entier attendu'),
          ),
        ],
        onSubmit: () => Api.instance.createRestaurant({
          'companyId': session.companyId,
          'name': name.text,
          'code': code.text,
          'address': address.text,
          'city': city.text.trim(),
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
          SnackBar(content: Text(tr('Établissement créé.'))));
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
        label: Text(tr('Inviter un employé')),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: company.collection('employees').orderBy('lastName').snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text(tr('Erreur : {0}', [snapshot.error])));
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
                      '${d.data()['username'] != null ? tr('Identifiant : {0}', [d.data()['username']]) : d.data()['email']} · ${roleLabels[d.data()['role']] ?? d.data()['role']}'),
                  trailing: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    Chip(label: Text('${d.data()['status']}')),
                    // Identifiant et mot de passe (contrôle des droits côté serveur).
                    if (d.id != session.user.uid)
                      IconButton(
                        tooltip: tr('Identifiants et mot de passe'),
                        icon: const Icon(Icons.manage_accounts),
                        onPressed: () => showSetCredentialsDialog(
                          context,
                          uid: d.id,
                          name: '${d.data()['firstName']} ${d.data()['lastName']}',
                          email: d.data()['email'] as String?,
                          username: d.data()['username'] as String?,
                        ),
                      ),
                  ]),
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

    if (result == null || !context.mounted) return;
    if (result['username'] != null) {
      // Employé sans e-mail : identifiants à lui remettre.
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(tr('Employé créé')),
          content: SelectableText([
            tr('Identifiant de connexion : {0}', [result['username']]),
            tr('Mot de passe provisoire : celui que vous avez saisi.'),
            tr('Il devra le changer à sa première connexion.'),
          ].join('\n')),
          actions: [FilledButton(onPressed: () => Navigator.of(dialogContext).pop(), child: Text(tr('Fermer')))],
        ),
      );
      return;
    }
    await showInvitationLink(context, tr('Employé invité'), result['invitationLink']);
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
  final _username = TextEditingController();
  final _password = TextEditingController();
  /// Employé sans e-mail : identifiant + mot de passe provisoire.
  bool _noEmail = false;

  /// Rôles que l'appelant a le droit d'attribuer (vérifié aussi côté serveur).
  List<String> get _roles => widget.callerRole == 'company_admin'
      ? const ['company_admin', 'owner', 'manager', 'server', 'cook', 'cashier']
      : const ['owner', 'manager', 'server', 'cook', 'cashier'];

  bool get _needsRestaurants =>
      _role != 'company_admin' && _role != 'owner';

  @override
  Widget build(BuildContext context) {
    return FormDialog(
      title: tr('Inviter un employé'),
      submitLabel: tr('Inviter'),
      fieldsBuilder: (_) => [
        requiredField(_first, tr('Prénom'), minLength: 1),
        requiredField(_last, tr('Nom'), minLength: 1),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _noEmail,
          onChanged: (v) => setState(() => _noEmail = v),
          title: Text(tr('Sans e-mail : identifiant et mot de passe')),
        ),
        if (!_noEmail)
          requiredField(_email, 'E-mail', keyboardType: TextInputType.emailAddress)
        else ...[
          TextFormField(
            controller: _username,
            decoration: InputDecoration(labelText: tr('Identifiant de connexion'), helperText: tr('ex. awa.cuisine')),
            validator: usernameValidator,
          ),
          Row(children: [
            Expanded(
              child: TextFormField(
                controller: _password,
                decoration: InputDecoration(labelText: tr('Mot de passe provisoire')),
                validator: passwordValidator,
              ),
            ),
            IconButton(
              tooltip: tr('Générer un mot de passe'),
              icon: const Icon(Icons.auto_awesome),
              onPressed: () => setState(() => _password.text = generatePassword()),
            ),
          ]),
        ],
        requiredField(_phone, tr('Téléphone (facultatif)'),
            optional: true, minLength: 6, keyboardType: TextInputType.phone),
        DropdownButtonFormField<String>(
          initialValue: _role,
          decoration: InputDecoration(labelText: tr('Rôle')),
          items: [
            for (final r in _roles)
              DropdownMenuItem(value: r, child: Text(roleLabels[r] ?? r)),
          ],
          onChanged: (r) => setState(() => _role = r ?? _role),
        ),
        if (_needsRestaurants) ...[
          Text(tr('Établissements autorisés')),
          if (widget.restaurants.isEmpty)
            Text(tr('Créez d\'abord un établissement.')),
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
          throw ApiException(tr('Choisissez au moins un établissement.'));
        }
        return Api.instance.inviteEmployee({
          'companyId': widget.companyId,
          'firstName': _first.text,
          'lastName': _last.text,
          if (!_noEmail) 'email': _email.text,
          if (_noEmail) 'username': _username.text.trim().toLowerCase(),
          if (_noEmail) 'password': _password.text,
          if (_phone.text.trim().isNotEmpty) 'phone': _phone.text,
          'role': _role,
          'restaurantIds': _needsRestaurants ? _selected.toList() : <String>[],
        });
      },
    );
  }
}
