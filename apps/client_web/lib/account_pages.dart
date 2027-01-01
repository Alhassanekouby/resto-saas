import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resto_core/resto_core.dart';

/// Comptes clients : connexion par e-mail, téléphone (code SMS) ou Google,
/// ou commande sans compte (session anonyme). Un compte client vaut pour
/// l'entreprise : tous ses établissements, ses coupons et son historique.

bool get hasCustomerAccount {
  final user = FirebaseAuth.instance.currentUser;
  return user != null && !user.isAnonymous;
}

Future<Map<String, dynamic>> _call(String name, Map<String, dynamic> data) async {
  try {
    final r = await FirebaseFunctions.instanceFor(region: functionsRegion)
        .httpsCallable(name)
        .call(<String, dynamic>{...data, 'lang': appLanguage.value});
    return Map<String, dynamic>.from(r.data as Map);
  } on FirebaseFunctionsException catch (e) {
    final details = e.details;
    final extra = details is Map && details['details'] is List
        ? '\n${(details['details'] as List).join('\n')}'
        : '';
    throw Exception('${e.message ?? e.code}$extra');
  }
}

String _authError(FirebaseAuthException e) {
  switch (e.code) {
    case 'invalid-email':
      return tr('E-mail invalide');
    case 'weak-password':
      return tr('Mot de passe trop faible (8 caractères minimum).');
    case 'email-already-in-use':
    case 'credential-already-in-use':
      return tr('Un compte existe déjà avec cet e-mail : connectez-vous.');
    case 'wrong-password':
    case 'invalid-credential':
    case 'user-not-found':
    case 'invalid-login-credentials':
      return tr('E-mail ou mot de passe incorrect.');
    case 'invalid-phone-number':
      return tr('Numéro de téléphone invalide : indiquez l\'indicatif (ex. +224 …).');
    case 'invalid-verification-code':
      return tr('Code incorrect.');
    case 'too-many-requests':
      return tr('Trop de tentatives. Réessayez dans quelques minutes.');
    case 'popup-closed-by-user':
    case 'cancelled-popup-request':
      return tr('Connexion annulée.');
    case 'user-disabled':
      return tr('Ce compte est désactivé.');
    default:
      return tr('Connexion impossible ({0}).', [e.code]);
  }
}

/// Ouvre la connexion ; au retour, le profil client est complété si besoin.
/// Renvoie vrai si le client est connecté avec un compte.
Future<bool> openCustomerSignIn(BuildContext context, String companyId) async {
  final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(
    builder: (_) => CustomerSignInPage(companyId: companyId),
  ));
  return ok == true && hasCustomerAccount;
}

/// Après connexion : crée le profil client de l'entreprise s'il n'existe pas.
Future<void> ensureCustomerProfile(BuildContext context, String companyId,
    {String? displayName, String? referralCode}) async {
  final account = await _call('customerAccount', {'companyId': companyId});
  if (account['profile'] != null) return;
  if (!context.mounted) return;
  final user = FirebaseAuth.instance.currentUser;
  final referral = account['referral'] as Map?;
  final result = displayName != null && displayName.isNotEmpty
      ? await _call('saveCustomerProfile', {
          'companyId': companyId,
          'displayName': displayName,
          if (referralCode != null && referralCode.isNotEmpty) 'referralCode': referralCode,
        })
      : await showDialog<Map<String, dynamic>>(
          context: context,
          barrierDismissible: false,
          builder: (_) => _ProfileDialog(
            companyId: companyId,
            initialName: user?.displayName ?? '',
            askReferral: referral?['enabled'] == true,
          ),
        );
  final welcome = result?['welcomeCoupon'];
  if (welcome is Map && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(tr('Bienvenue ! Votre code de bienvenue {0} vous attend dans « Mon compte ».', [welcome['code']])),
    ));
  }
}

// ---------------------------------------------------------------------------
// Connexion / création de compte
// ---------------------------------------------------------------------------
class CustomerSignInPage extends StatelessWidget {
  const CustomerSignInPage({super.key, required this.companyId});
  final String companyId;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(tr('Mon compte client')),
          actions: const [LanguageButton()],
          bottom: TabBar(tabs: [
            Tab(icon: const Icon(Icons.email_outlined), text: tr('E-mail')),
            Tab(icon: const Icon(Icons.phone_iphone), text: tr('Téléphone')),
            Tab(icon: const Icon(Icons.account_circle_outlined), text: tr('Google')),
          ]),
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(children: [
              Expanded(
                child: TabBarView(children: [
                  _EmailTab(companyId: companyId),
                  _PhoneTab(companyId: companyId),
                  _GoogleTab(companyId: companyId),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: TextButton.icon(
                  onPressed: () => Navigator.of(context).pop(false),
                  icon: const Icon(Icons.shopping_bag_outlined),
                  label: Text(tr('Continuer sans compte')),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Cadre commun des onglets de connexion.
class _AuthFrame extends StatelessWidget {
  const _AuthFrame({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: FramedCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      ),
    );
  }
}

Widget _errorText(BuildContext context, String? error) => error == null
    ? const SizedBox.shrink()
    : Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Text(error, style: TextStyle(color: Theme.of(context).colorScheme.error)),
      );

class _EmailTab extends StatefulWidget {
  const _EmailTab({required this.companyId});
  final String companyId;

  @override
  State<_EmailTab> createState() => _EmailTabState();
}

class _EmailTabState extends State<_EmailTab> {
  bool _create = false;
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _referral = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _referral.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = _email.text.trim();
    final password = _password.text;
    if (!email.contains('@')) { setState(() => _error = tr('E-mail invalide')); return; }
    if (_create && password.length < 8) {
      { setState(() => _error = tr('Mot de passe trop faible (8 caractères minimum).')); return; }
    }
    if (_create && _name.text.trim().length < 2) {
      { setState(() => _error = tr('Indiquez votre nom.')); return; }
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final auth = FirebaseAuth.instance;
      final current = auth.currentUser;
      if (_create) {
        final credential = EmailAuthProvider.credential(email: email, password: password);
        // Le compte anonyme devient un vrai compte : les commandes déjà
        // passées sur cet appareil restent dans l'historique.
        if (current != null && current.isAnonymous) {
          await current.linkWithCredential(credential);
          await auth.currentUser!.getIdToken(true);
        } else {
          await auth.createUserWithEmailAndPassword(email: email, password: password);
        }
      } else {
        await auth.signInWithEmailAndPassword(email: email, password: password);
      }
      if (!mounted) return;
      await ensureCustomerProfile(context, widget.companyId,
          displayName: _create ? _name.text.trim() : null,
          referralCode: _create ? _referral.text.trim() : null);
      if (mounted) Navigator.of(context).pop(true);
    } on FirebaseAuthException catch (e) {
      setState(() => _error = _authError(e));
    } catch (e) {
      setState(() => _error = '$e'.replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resetPassword() async {
    final email = _email.text.trim();
    if (!email.contains('@')) { setState(() => _error = tr('Indiquez d\'abord votre e-mail.')); return; }
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
    } on FirebaseAuthException catch (_) {
      // Même message dans tous les cas : on ne révèle pas si le compte existe.
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(tr('Si un compte existe pour cet e-mail, un lien pour choisir un nouveau mot de passe vient d\'être envoyé.')),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return _AuthFrame(children: [
      SegmentedButton<bool>(
        segments: [
          ButtonSegment(value: false, label: Text(tr('Se connecter'))),
          ButtonSegment(value: true, label: Text(tr('Créer un compte'))),
        ],
        selected: {_create},
        onSelectionChanged: (s) => setState(() {
          _create = s.first;
          _error = null;
        }),
      ),
      const SizedBox(height: 16),
      if (_create) ...[
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(labelText: tr('Votre nom')),
        ),
        const SizedBox(height: 12),
      ],
      TextField(
        controller: _email,
        keyboardType: TextInputType.emailAddress,
        autofillHints: const [AutofillHints.email],
        decoration: InputDecoration(labelText: tr('E-mail')),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _password,
        obscureText: true,
        autofillHints: [_create ? AutofillHints.newPassword : AutofillHints.password],
        decoration: InputDecoration(
          labelText: tr('Mot de passe'),
          helperText: _create ? tr('8 caractères minimum') : null,
        ),
        onSubmitted: (_) => _submit(),
      ),
      if (_create) ...[
        const SizedBox(height: 12),
        TextField(
          controller: _referral,
          textCapitalization: TextCapitalization.characters,
          decoration: InputDecoration(labelText: tr('Code de parrainage (facultatif)')),
        ),
      ],
      _errorText(context, _error),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: _busy ? null : _submit,
        child: _busy
            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
            : Text(_create ? tr('Créer mon compte') : tr('Se connecter')),
      ),
      if (!_create)
        TextButton(onPressed: _busy ? null : _resetPassword, child: Text(tr('Mot de passe oublié ?'))),
    ]);
  }
}

class _PhoneTab extends StatefulWidget {
  const _PhoneTab({required this.companyId});
  final String companyId;

  @override
  State<_PhoneTab> createState() => _PhoneTabState();
}

class _PhoneTabState extends State<_PhoneTab> {
  final _phone = TextEditingController();
  final _code = TextEditingController();
  // Navigateur : confirmation renvoyée par Firebase (reCAPTCHA invisible).
  ConfirmationResult? _confirmation;
  // Téléphone : identifiant de vérification envoyé avec le SMS.
  String? _verificationId;
  bool _busy = false;

  bool get _waitingCode => _confirmation != null || _verificationId != null;
  String? _error;

  @override
  void dispose() {
    _phone.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    final phone = _phone.text.replaceAll(RegExp(r'[\s.-]'), '');
    if (!RegExp(r'^\+\d{8,15}$').hasMatch(phone)) {
      { setState(() => _error = tr('Numéro de téléphone invalide : indiquez l\'indicatif (ex. +224 …).')); return; }
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (kIsWeb) {
        // Une vérification reCAPTCHA invisible protège l'envoi des SMS.
        final confirmation = await FirebaseAuth.instance.signInWithPhoneNumber(phone);
        setState(() => _confirmation = confirmation);
      } else {
        await _sendCodeOnPhone(phone);
      }
    } on FirebaseAuthException catch (e) {
      setState(() => _error = _authError(e));
    } catch (e) {
      setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Android et iPhone : envoi du SMS ; sur Android, le code peut être lu
  /// automatiquement (connexion sans saisie).
  Future<void> _sendCodeOnPhone(String phone) {
    final done = Completer<void>();
    FirebaseAuth.instance.verifyPhoneNumber(
      phoneNumber: phone,
      verificationCompleted: (credential) async {
        try {
          await FirebaseAuth.instance.signInWithCredential(credential);
          await _signedIn();
        } catch (_) {}
      },
      verificationFailed: (e) {
        if (mounted) setState(() => _error = _authError(e));
        if (!done.isCompleted) done.complete();
      },
      codeSent: (verificationId, _) {
        if (mounted) setState(() => _verificationId = verificationId);
        if (!done.isCompleted) done.complete();
      },
      codeAutoRetrievalTimeout: (_) {},
    );
    return done.future;
  }

  Future<void> _signedIn() async {
    if (!mounted) return;
    await ensureCustomerProfile(context, widget.companyId);
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _confirm() async {
    if (!_waitingCode) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final confirmation = _confirmation;
      if (confirmation != null) {
        await confirmation.confirm(_code.text.trim());
      } else {
        await FirebaseAuth.instance.signInWithCredential(PhoneAuthProvider.credential(
          verificationId: _verificationId!,
          smsCode: _code.text.trim(),
        ));
      }
      await _signedIn();
    } on FirebaseAuthException catch (e) {
      setState(() => _error = _authError(e));
    } catch (e) {
      setState(() => _error = '$e'.replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final waitingCode = _waitingCode;
    return _AuthFrame(children: [
      Text(tr('Recevez un code par SMS : pas de mot de passe à retenir.')),
      const SizedBox(height: 16),
      TextField(
        controller: _phone,
        enabled: !waitingCode,
        keyboardType: TextInputType.phone,
        autofillHints: const [AutofillHints.telephoneNumber],
        decoration: InputDecoration(labelText: tr('Numéro de téléphone'), hintText: '+224 6XX XX XX XX'),
      ),
      if (waitingCode) ...[
        const SizedBox(height: 12),
        TextField(
          controller: _code,
          keyboardType: TextInputType.number,
          autofillHints: const [AutofillHints.oneTimeCode],
          decoration: InputDecoration(labelText: tr('Code reçu par SMS')),
          onSubmitted: (_) => _confirm(),
        ),
      ],
      _errorText(context, _error),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: _busy ? null : (waitingCode ? _confirm : _sendCode),
        child: _busy
            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
            : Text(waitingCode ? tr('Valider le code') : tr('Recevoir le code')),
      ),
      if (waitingCode)
        TextButton(
          onPressed: _busy
              ? null
              : () => setState(() {
                    _confirmation = null;
                    _verificationId = null;
                  }),
          child: Text(tr('Changer de numéro')),
        ),
    ]);
  }
}

class _GoogleTab extends StatefulWidget {
  const _GoogleTab({required this.companyId});
  final String companyId;

  @override
  State<_GoogleTab> createState() => _GoogleTabState();
}

class _GoogleTabState extends State<_GoogleTab> {
  bool _busy = false;
  String? _error;

  Future<void> _signIn() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // Navigateur : fenêtre Google ; téléphone : écran Google du système.
      if (kIsWeb) {
        await FirebaseAuth.instance.signInWithPopup(GoogleAuthProvider());
      } else {
        await FirebaseAuth.instance.signInWithProvider(GoogleAuthProvider());
      }
      if (!mounted) return;
      await ensureCustomerProfile(context, widget.companyId);
      if (mounted) Navigator.of(context).pop(true);
    } on FirebaseAuthException catch (e) {
      setState(() => _error = _authError(e));
    } catch (e) {
      setState(() => _error = '$e'.replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _AuthFrame(children: [
      Text(tr('Utilisez votre compte Google (Gmail) : un clic suffit.')),
      _errorText(context, _error),
      const SizedBox(height: 16),
      FilledButton.icon(
        onPressed: _busy ? null : _signIn,
        icon: const Icon(Icons.account_circle),
        label: Text(tr('Continuer avec Google')),
      ),
    ]);
  }
}

/// Première connexion dans cette entreprise : nom, téléphone, parrain.
class _ProfileDialog extends StatefulWidget {
  const _ProfileDialog({
    required this.companyId,
    required this.initialName,
    required this.askReferral,
    this.initialPhone,
    this.editing = false,
  });
  final String companyId;
  final String initialName;
  final String? initialPhone;
  final bool askReferral;
  final bool editing;

  @override
  State<_ProfileDialog> createState() => _ProfileDialogState();
}

class _ProfileDialogState extends State<_ProfileDialog> {
  late final _name = TextEditingController(text: widget.initialName);
  late final _phone = TextEditingController(text: widget.initialPhone ?? '');
  final _referral = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _referral.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().length < 2) { setState(() => _error = tr('Indiquez votre nom.')); return; }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await _call('saveCustomerProfile', {
        'companyId': widget.companyId,
        'displayName': _name.text.trim(),
        if (_phone.text.trim().isNotEmpty) 'phone': _phone.text.trim(),
        if (_referral.text.trim().isNotEmpty) 'referralCode': _referral.text.trim(),
      });
      if (mounted) Navigator.of(context).pop(r);
    } catch (e) {
      setState(() => _error = '$e'.replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.editing ? tr('Modifier mon profil') : tr('Votre profil')),
      content: SizedBox(
        width: 420,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(labelText: tr('Votre nom')),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(labelText: tr('Téléphone (facultatif)')),
          ),
          if (widget.askReferral && !widget.editing) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _referral,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(labelText: tr('Code de parrainage (facultatif)')),
            ),
          ],
          _errorText(context, _error),
        ]),
      ),
      actions: [
        if (widget.editing)
          TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(tr('Annuler'))),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: Text(tr('Enregistrer')),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Mon compte : profil, parrainage, coupons, historique des commandes
// ---------------------------------------------------------------------------
class CustomerAccountPage extends StatefulWidget {
  const CustomerAccountPage({super.key, required this.restaurantRef});
  final DocumentReference<Map<String, dynamic>> restaurantRef;

  @override
  State<CustomerAccountPage> createState() => _CustomerAccountPageState();
}

class _CustomerAccountPageState extends State<CustomerAccountPage> {
  late Future<Map<String, dynamic>> _account = _load();
  String _currency = '';

  String get _companyId => widget.restaurantRef.parent.parent!.id;

  Future<Map<String, dynamic>> _load() async {
    final restaurant = await widget.restaurantRef.get();
    _currency = '${restaurant.data()?['currency'] ?? ''}';
    return _call('customerAccount', {'companyId': _companyId});
  }

  void _reload() => setState(() => _account = _load());

  String _reward(Map r) => r['type'] == 'percent'
      ? '-${r['value']} %'
      : '-${formatMoney((r['value'] as num).toInt(), _currency)}';

  Future<void> _signOut() async {
    await FirebaseAuth.instance.signOut();
    // On reste client anonyme : la commande sans compte reste possible.
    await FirebaseAuth.instance.signInAnonymously();
    _reload();
  }

  Future<void> _delete(String companyName) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(tr('Supprimer mon compte')),
        content: Text(tr(
            'Votre profil, vos coupons et votre code de parrainage chez « {0} » seront supprimés. Les commandes restent enregistrées pour la comptabilité, sans votre nom ni vos coordonnées.',
            [companyName])),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(tr('Annuler'))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(tr('Supprimer')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _call('deleteCustomerAccount', {'companyId': _companyId});
      await _signOut();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Votre compte a été supprimé.'))));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e'.replaceFirst('Exception: ', ''))));
      }
    }
  }

  Future<void> _copy(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('« {0} » copié.', [text]))));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('Mon compte')), actions: const [LanguageButton()]),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _account,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(child: Text('${snap.error}'.replaceFirst('Exception: ', '')));
          }
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final a = snap.data!;
          final profile = a['profile'] as Map?;
          final orders = (a['orders'] as List? ?? const []).cast<Map>();
          final coupons = (a['coupons'] as List? ?? const []).cast<Map>();
          final referral = a['referral'] as Map? ?? const {};
          final hasAccount = a['hasAccount'] == true;

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView(padding: const EdgeInsets.all(16), children: [
                if (!hasAccount) _signInCard(context) else if (profile == null) _completeProfileCard(context)
                else ...[
                  _profileCard(context, profile, '${a['companyName'] ?? ''}'),
                  if (referral['enabled'] == true) _referralCard(context, profile, referral),
                  _section(context, tr('Mes coupons')),
                  if (coupons.isEmpty)
                    Text(tr('Aucun coupon pour le moment.'))
                  else
                    for (final c in coupons) _couponCard(context, c),
                ],
                _section(context, tr('Mes commandes')),
                if (orders.isEmpty)
                  Text(tr('Aucune commande pour le moment.'))
                else
                  for (final o in orders) _orderCard(context, o),
                if (hasAccount) ...[
                  const SizedBox(height: 24),
                  OutlinedButton.icon(
                    onPressed: _signOut,
                    icon: const Icon(Icons.logout),
                    label: Text(tr('Se déconnecter')),
                  ),
                  if (profile != null)
                    TextButton(
                      onPressed: () => _delete('${a['companyName'] ?? ''}'),
                      style: TextButton.styleFrom(foregroundColor: Colors.red.shade800),
                      child: Text(tr('Supprimer mon compte')),
                    ),
                ],
              ]),
            ),
          );
        },
      ),
    );
  }

  Widget _section(BuildContext context, String title) => Padding(
        padding: const EdgeInsets.only(top: 24, bottom: 8),
        child: Text(title, style: Theme.of(context).textTheme.titleLarge),
      );

  Widget _signInCard(BuildContext context) => FramedCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('Créez votre compte pour retrouver vos commandes, recevoir des coupons et parrainer vos proches.'),
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () async {
              await openCustomerSignIn(context, _companyId);
              _reload();
            },
            icon: const Icon(Icons.person_add),
            label: Text(tr('Se connecter ou créer un compte')),
          ),
          const SizedBox(height: 8),
          Text(tr('Vous pouvez aussi continuer à commander sans compte.'),
              style: Theme.of(context).textTheme.bodySmall),
        ]),
      );

  Widget _completeProfileCard(BuildContext context) => FramedCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('Complétez votre profil pour profiter des coupons et du parrainage.')),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () async {
              await ensureCustomerProfile(context, _companyId);
              _reload();
            },
            child: Text(tr('Compléter mon profil')),
          ),
        ]),
      );

  Widget _profileCard(BuildContext context, Map profile, String companyName) => FramedCard(
        child: ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const CircleAvatar(child: Icon(Icons.person)),
          title: Text('${profile['displayName']}', style: Theme.of(context).textTheme.titleLarge),
          subtitle: Text([
            if (profile['email'] != null) '${profile['email']}',
            if (profile['phone'] != null) '${profile['phone']}',
            tr('Client de {0} · {1} commande(s) payée(s)', [companyName, profile['ordersCount'] ?? 0]),
            if (profile['status'] == 'blocked') tr('Avantages suspendus par l\'établissement.'),
          ].join('\n')),
          isThreeLine: true,
          trailing: IconButton(
            tooltip: tr('Modifier mon profil'),
            icon: const Icon(Icons.edit),
            onPressed: () async {
              final r = await showDialog<Map<String, dynamic>>(
                context: context,
                builder: (_) => _ProfileDialog(
                  companyId: _companyId,
                  initialName: '${profile['displayName'] ?? ''}',
                  initialPhone: profile['phone'] as String?,
                  askReferral: false,
                  editing: true,
                ),
              );
              if (r != null) _reload();
            },
          ),
        ),
      );

  Widget _referralCard(BuildContext context, Map profile, Map referral) {
    final code = '${profile['referralCode']}';
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: FramedCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('Parrainez vos proches'), style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(tr('Votre filleul reçoit {0} sur sa première commande ; vous recevez {1} quand elle est payée.',
              [_reward(referral['refereeReward'] as Map), _reward(referral['referrerReward'] as Map)])),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: SelectableText(code,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800, letterSpacing: 4, color: RestoColors.green)),
            ),
            FilledButton.tonalIcon(
              onPressed: () => _copy(code),
              icon: const Icon(Icons.copy),
              label: Text(tr('Copier')),
            ),
          ]),
        ]),
      ),
    );
  }

  Widget _couponCard(BuildContext context, Map c) {
    final value = c['type'] == 'percent'
        ? '-${c['value']} %'
        : '-${formatMoney((c['value'] as num).toInt(), _currency)}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: FramedCard(
        borderWidth: 3,
        child: ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.local_offer, color: RestoColors.promo, size: 32),
          title: Text('$value · ${c['code']}', style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text([
            if (c['label'] != null) couponLabel('${c['label']}'),
            if (c['minOrder'] != null) tr('Dès {0} de commande', [formatMoney((c['minOrder'] as num).toInt(), _currency)]),
            if (c['validUntil'] != null) tr('Valable jusqu\'au {0}', [c['validUntil']]),
          ].join(' · ')),
          trailing: IconButton(
            tooltip: tr('Copier'),
            icon: const Icon(Icons.copy),
            onPressed: () => _copy('${c['code']}'),
          ),
        ),
      ),
    );
  }

  static String _statusLabel(String status) => switch (status) {
        'new' => tr('Reçue'),
        'preparing' => tr('En préparation'),
        'ready' => tr('Prête'),
        'served' => tr('Servie'),
        'cancelled' => tr('Annulée'),
        _ => status,
      };

  Widget _orderCard(BuildContext context, Map o) {
    final date = DateTime.tryParse('${o['createdAt']}')?.toLocal();
    final when = date == null
        ? ''
        : '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year} '
            '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
    final currency = '${o['currency'] ?? _currency}';
    final lines = (o['lines'] as List? ?? const []).cast<Map>();
    final discount = o['discount'] as Map?;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        title: Text(tr('Commande n° {0} · {1}', [o['displayNumber'], formatMoney((o['total'] as num).toInt(), currency)])),
        subtitle: Text([
          '$when · ${o['restaurantName']}',
          lines.map((l) => '${l['quantity']} × ${l['name']}').join(', '),
          if (discount != null)
            tr('Code {0} : -{1}', [discount['code'], formatMoney((discount['amount'] as num).toInt(), currency)]),
        ].join('\n')),
        isThreeLine: true,
        trailing: Chip(
          label: Text(o['paymentStatus'] == 'paid' && o['status'] != 'cancelled'
              ? tr('Payée')
              : _statusLabel('${o['status']}')),
        ),
      ),
    );
  }
}
