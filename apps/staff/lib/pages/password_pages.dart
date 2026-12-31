import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resto_core/resto_core.dart';

import '../services/api.dart';

/// Identifiants et mots de passe : connexion par identifiant (employés sans
/// e-mail), mot de passe provisoire à changer, changement de son propre mot
/// de passe, et modification par un responsable.

/// Domaine technique des identifiants (doit correspondre au serveur).
const usernameDomain = 'identifiant.restosaas.invalid';

/// « awa.cuisine » → adresse technique ; un e-mail reste un e-mail.
String loginToEmail(String login) {
  final l = login.trim().toLowerCase();
  return l.contains('@') ? l : '$l@$usernameDomain';
}

/// Ce qu'on affiche pour un compte : l'identifiant ou l'e-mail.
String loginLabel(String? email) {
  if (email == null) return '';
  return email.endsWith('@$usernameDomain') ? email.split('@').first : email;
}

/// Mêmes règles que le serveur.
String? passwordValidator(String? v) {
  final p = v ?? '';
  if (p.length < 8) return tr('Au moins 8 caractères.');
  if (!RegExp(r'[A-Za-zÀ-ÿ]').hasMatch(p) || !RegExp(r'\d').hasMatch(p)) {
    return tr('Au moins une lettre et un chiffre.');
  }
  return null;
}

final _usernamePattern = RegExp(r'^[a-z0-9][a-z0-9._-]{2,29}$');

String? usernameValidator(String? v) => _usernamePattern.hasMatch((v ?? '').trim().toLowerCase())
    ? null
    : tr('3 à 30 caractères : lettres minuscules, chiffres, . _ -');

/// Mot de passe provisoire lisible (sans caractères ambigus).
String generatePassword() {
  const letters = 'abcdefghjkmnpqrstuvwxyzABCDEFGHJKMNPQRSTUVWXYZ';
  const digits = '23456789';
  final r = Random.secure();
  final chars = [
    for (var i = 0; i < 7; i++) letters[r.nextInt(letters.length)],
    for (var i = 0; i < 3; i++) digits[r.nextInt(digits.length)],
  ]..shuffle(r);
  return chars.join();
}

/// Bloque l'application tant que la personne n'a pas remplacé son mot de
/// passe provisoire (défini par un responsable).
class PasswordGuard extends StatelessWidget {
  const PasswordGuard({super.key, required this.user, required this.child});
  final User user;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('users').doc(user.uid).snapshots(),
      builder: (context, s) {
        if (s.data?.data()?['mustChangePassword'] == true) return ForcedPasswordChangePage(user: user);
        return child;
      },
    );
  }
}

class ForcedPasswordChangePage extends StatefulWidget {
  const ForcedPasswordChangePage({super.key, required this.user});
  final User user;

  @override
  State<ForcedPasswordChangePage> createState() => _ForcedPasswordChangePageState();
}

class _ForcedPasswordChangePageState extends State<ForcedPasswordChangePage> {
  final _form = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.user.updatePassword(_password.text);
      await Api.instance.passwordChanged();
    } on FirebaseAuthException catch (e) {
      if (e.code == 'requires-recent-login') {
        await FirebaseAuth.instance.signOut();
        return;
      }
      setState(() => _error = e.message ?? e.code);
    } on ApiException catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: FramedCard(
            child: Form(
              key: _form,
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Icon(Icons.lock_reset, size: 48, color: RestoColors.green),
                const SizedBox(height: 8),
                Text(tr('Choisissez votre mot de passe'),
                    textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                Text(tr('Votre responsable vous a donné un mot de passe provisoire. Remplacez-le par un mot de passe que vous seul connaissez.'),
                    textAlign: TextAlign.center),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _password,
                  obscureText: true,
                  decoration: InputDecoration(labelText: tr('Nouveau mot de passe')),
                  validator: passwordValidator,
                ),
                TextFormField(
                  controller: _confirm,
                  obscureText: true,
                  decoration: InputDecoration(labelText: tr('Confirmer le mot de passe')),
                  validator: (v) => v == _password.text ? null : tr('Les deux mots de passe sont différents.'),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                  ),
                const SizedBox(height: 16),
                FilledButton(onPressed: _busy ? null : _save, child: Text(tr('Enregistrer'))),
                TextButton(onPressed: () => FirebaseAuth.instance.signOut(), child: Text(tr('Se déconnecter'))),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Bouton « Profil » de chaque espace : identité de la personne connectée,
/// « Modifier mon mot de passe » et « Se déconnecter » regroupés.
class ProfileButton extends StatelessWidget {
  const ProfileButton({super.key, required this.login, this.role});
  final String? login;
  final String? role;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: PopupMenuButton<String>(
        tooltip: tr('Profil'),
        position: PopupMenuPosition.under,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: RestoColors.yellow, width: 3),
        ),
        color: Colors.white,
        onSelected: (v) {
          if (v == 'password') {
            showDialog<void>(context: context, builder: (_) => const _OwnPasswordDialog());
          } else if (v == 'logout') {
            FirebaseAuth.instance.signOut();
          }
        },
        itemBuilder: (_) => [
          PopupMenuItem<String>(
            enabled: false,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const CircleAvatar(
                backgroundColor: RestoColors.backgroundBlue,
                child: Icon(Icons.person, color: RestoColors.blue),
              ),
              title: Text(loginLabel(login),
                  style: const TextStyle(color: RestoColors.ink, fontWeight: FontWeight.bold)),
              subtitle: role == null ? null : Text(role!),
            ),
          ),
          const PopupMenuDivider(),
          PopupMenuItem<String>(
            value: 'password',
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.key, color: RestoColors.blue),
              title: Text(tr('Modifier mon mot de passe')),
            ),
          ),
          PopupMenuItem<String>(
            value: 'logout',
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.logout, color: RestoColors.red),
              title: Text(tr('Se déconnecter')),
            ),
          ),
        ],
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: RestoColors.yellow, width: 3),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.account_circle, color: RestoColors.blue),
            const SizedBox(width: 6),
            Text(tr('Profil'),
                style: const TextStyle(color: RestoColors.ink, fontWeight: FontWeight.w600)),
            const Icon(Icons.arrow_drop_down, color: RestoColors.ink),
          ]),
        ),
      ),
    );
  }
}

/// Bouton de la barre : « Changer mon mot de passe ».
class ChangePasswordButton extends StatelessWidget {
  const ChangePasswordButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: tr('Changer mon mot de passe'),
        icon: const Icon(Icons.key),
        onPressed: () => showDialog<void>(context: context, builder: (_) => const _OwnPasswordDialog()),
      );
}

class _OwnPasswordDialog extends StatefulWidget {
  const _OwnPasswordDialog();

  @override
  State<_OwnPasswordDialog> createState() => _OwnPasswordDialogState();
}

class _OwnPasswordDialogState extends State<_OwnPasswordDialog> {
  final _form = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.email == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // Vérifie l'ancien mot de passe avant de le remplacer.
      await user.reauthenticateWithCredential(
          EmailAuthProvider.credential(email: user.email!, password: _current.text));
      await user.updatePassword(_password.text);
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Mot de passe modifié.'))));
    } on FirebaseAuthException catch (e) {
      setState(() => _error = e.code == 'wrong-password' || e.code == 'invalid-credential'
          ? tr('Mot de passe actuel incorrect.')
          : (e.message ?? e.code));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(tr('Changer mon mot de passe')),
      content: Form(
        key: _form,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextFormField(
            controller: _current,
            obscureText: true,
            decoration: InputDecoration(labelText: tr('Mot de passe actuel')),
            validator: (v) => (v ?? '').isEmpty ? tr('Obligatoire') : null,
          ),
          TextFormField(
            controller: _password,
            obscureText: true,
            decoration: InputDecoration(labelText: tr('Nouveau mot de passe')),
            validator: passwordValidator,
          ),
          TextFormField(
            controller: _confirm,
            obscureText: true,
            decoration: InputDecoration(labelText: tr('Confirmer le mot de passe')),
            validator: (v) => v == _password.text ? null : tr('Les deux mots de passe sont différents.'),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(tr('Annuler'))),
        FilledButton(onPressed: _busy ? null : _save, child: Text(tr('Enregistrer'))),
      ],
    );
  }
}

/// Responsable : modifier l'identifiant (e-mail ou identifiant) et/ou le mot
/// de passe d'un compte. Le mot de passe saisi est affiché une seule fois
/// pour être transmis à la personne.
Future<void> showSetCredentialsDialog(
  BuildContext context, {
  required String uid,
  required String name,
  String? email,
  String? username,
}) async {
  final result = await showDialog<Map<String, String>>(
    context: context,
    builder: (_) => _CredentialsDialog(uid: uid, name: name, email: email, username: username),
  );
  if (result == null || !context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (dialogContext) {
      final text = [
        tr('Identifiant de connexion : {0}', [result['login'] ?? '']),
        if ((result['password'] ?? '').isNotEmpty) tr('Mot de passe provisoire : {0}', [result['password']]),
      ].join('\n');
      return AlertDialog(
        title: Text(tr('Identifiants enregistrés')),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          SelectableText(text, style: Theme.of(dialogContext).textTheme.titleMedium),
          const SizedBox(height: 12),
          Text(tr('Transmettez-les à {0} en main propre. Ce mot de passe ne sera plus affiché.', [name])),
        ]),
        actions: [
          TextButton.icon(
            onPressed: () => Clipboard.setData(ClipboardData(text: text)),
            icon: const Icon(Icons.copy),
            label: Text(tr('Copier')),
          ),
          FilledButton(onPressed: () => Navigator.of(dialogContext).pop(), child: Text(tr('Fermer'))),
        ],
      );
    },
  );
}

class _CredentialsDialog extends StatefulWidget {
  const _CredentialsDialog({required this.uid, required this.name, this.email, this.username});
  final String uid;
  final String name;
  final String? email;
  final String? username;

  @override
  State<_CredentialsDialog> createState() => _CredentialsDialogState();
}

class _CredentialsDialogState extends State<_CredentialsDialog> {
  final _form = GlobalKey<FormState>();
  late bool _byUsername = widget.username != null && widget.email == null;
  late final _login = TextEditingController(text: widget.username ?? widget.email ?? '');
  final _password = TextEditingController();
  bool _mustChange = true;
  bool _busy = false;
  String? _error;

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final login = _login.text.trim().toLowerCase();
    final current = (widget.username ?? widget.email ?? '').toLowerCase();
    final loginChanged = login != current;
    if (!loginChanged && _password.text.isEmpty) {
      setState(() => _error = tr('Rien à modifier.'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await Api.instance.setUserCredentials({
        'targetUid': widget.uid,
        if (loginChanged && _byUsername) 'username': login,
        if (loginChanged && !_byUsername) 'email': login,
        if (_password.text.isNotEmpty) 'password': _password.text,
        'mustChangePassword': _mustChange,
      });
      if (!mounted) return;
      Navigator.of(context).pop({'login': '${r['loginId'] ?? login}', 'password': _password.text});
    } on ApiException catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(tr('Identifiants de {0}', [widget.name])),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _form,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            SegmentedButton<bool>(
              segments: [
                ButtonSegment(value: false, label: Text(tr('E-mail')), icon: const Icon(Icons.email_outlined)),
                ButtonSegment(value: true, label: Text(tr('Identifiant')), icon: const Icon(Icons.badge_outlined)),
              ],
              selected: {_byUsername},
              onSelectionChanged: (s) => setState(() => _byUsername = s.first),
            ),
            TextFormField(
              controller: _login,
              decoration: InputDecoration(
                labelText: _byUsername ? tr('Identifiant de connexion') : tr('E-mail de connexion'),
                helperText: _byUsername ? tr('Pour un employé sans e-mail, ex. awa.cuisine') : null,
              ),
              validator: (v) => _byUsername
                  ? usernameValidator(v)
                  : (RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch((v ?? '').trim()) ? null : tr('E-mail invalide')),
            ),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: TextFormField(
                  controller: _password,
                  decoration: InputDecoration(
                    labelText: tr('Nouveau mot de passe'),
                    helperText: tr('Laisser vide pour ne pas le changer'),
                  ),
                  validator: (v) => (v ?? '').isEmpty ? null : passwordValidator(v),
                ),
              ),
              IconButton(
                tooltip: tr('Générer un mot de passe'),
                icon: const Icon(Icons.auto_awesome),
                onPressed: () => setState(() => _password.text = generatePassword()),
              ),
            ]),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _mustChange,
              onChanged: (v) => setState(() => _mustChange = v ?? true),
              title: Text(tr('Obliger à choisir un nouveau mot de passe à la prochaine connexion')),
            ),
            Text(tr('Les sessions ouvertes sur ce compte seront fermées.'), style: Theme.of(context).textTheme.bodySmall),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(tr('Annuler'))),
        FilledButton(onPressed: _busy ? null : _save, child: Text(tr('Enregistrer'))),
      ],
    );
  }
}
