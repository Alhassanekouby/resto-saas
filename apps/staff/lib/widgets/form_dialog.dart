import 'package:material_ui/material_ui.dart';
import 'package:resto_core/resto_core.dart';

import '../services/api.dart';

/// Boîte de dialogue de formulaire commune : validation, envoi,
/// affichage des erreurs renvoyées par le serveur.
class FormDialog extends StatefulWidget {
  const FormDialog({
    super.key,
    required this.title,
    required this.submitLabel,
    required this.fieldsBuilder,
    required this.onSubmit,
  });

  final String title;
  final String submitLabel;
  final List<Widget> Function(BuildContext context) fieldsBuilder;

  /// Renvoie le résultat de la Cloud Function, qui est retourné à l'appelant.
  final Future<Map<String, dynamic>> Function() onSubmit;

  @override
  State<FormDialog> createState() => _FormDialogState();
}

class _FormDialogState extends State<FormDialog> {
  final _formKey = GlobalKey<FormState>();
  bool _busy = false;
  String? _error;

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.onSubmit();
      if (mounted) Navigator.of(context).pop(result);
    } on ApiException catch (e) {
      setState(() => _error = e.toString());
    } catch (e) {
      setState(() => _error = tr('Erreur inattendue : {0}', [e]));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 480,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final field in widget.fieldsBuilder(context)) ...[
                  field,
                  const SizedBox(height: 12),
                ],
                if (_error != null)
                  Text(_error!,
                      style:
                          TextStyle(color: Theme.of(context).colorScheme.error)),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: Text(tr('Annuler')),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: Text(widget.submitLabel),
        ),
      ],
    );
  }
}

/// Champ texte obligatoire (ou facultatif) avec une longueur minimale.
Widget requiredField(
  TextEditingController controller,
  String label, {
  int minLength = 2,
  bool optional = false,
  TextInputType? keyboardType,
  String? hint,
}) {
  return TextFormField(
    controller: controller,
    keyboardType: keyboardType,
    decoration: InputDecoration(labelText: label, hintText: hint),
    validator: (v) {
      final value = v?.trim() ?? '';
      if (optional && value.isEmpty) return null;
      if (value.length < minLength) return tr('Champ obligatoire');
      if (keyboardType == TextInputType.emailAddress && !value.contains('@')) {
        return tr('E-mail invalide');
      }
      return null;
    },
  );
}

/// Affiche le lien de première connexion (émulateur uniquement).
Future<void> showInvitationLink(
    BuildContext context, String title, Object? link) {
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr('En développement, voici le lien qui permet à la personne de choisir son mot de passe. En production, il sera envoyé par e-mail.'),
            ),
            const SizedBox(height: 12),
            SelectableText(link?.toString() ?? tr('Aucun lien (hors émulateur).')),
          ],
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}
