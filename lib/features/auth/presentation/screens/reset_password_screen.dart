import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/utils/error_message.dart';
import '../../../../core/widgets/error_dialog.dart';
import '../../../../core/widgets/loading_button.dart';
import '../../data/supabase_auth_repository.dart';
import '../controllers/auth_controller.dart';
import '../controllers/password_recovery_controller.dart';

/// Schermata "Imposta una nuova password", mostrata dal router quando l'utente
/// apre il link dell'email di recupero (vedi [PasswordRecoveryController]).
class ResetPasswordScreen extends ConsumerStatefulWidget {
  const ResetPasswordScreen({super.key});

  @override
  ConsumerState<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends ConsumerState<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _isSaving = false;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSaving = true);
    // Catturato prima: a recupero completato il router lascia questa schermata.
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(authRepositoryProvider).updatePassword(_passwordController.text);
      ref.read(passwordRecoveryControllerProvider).complete();
      messenger.showSnackBar(const SnackBar(content: Text('Password aggiornata')));
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      await showErrorDialog(context, errorMessage(error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Form(
                key: _formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.lock_reset, size: 56, color: scheme.primary),
                    const SizedBox(height: 16),
                    Text('Nuova password', style: theme.textTheme.headlineSmall),
                    const SizedBox(height: 4),
                    Text(
                      'Scegli la nuova password per il tuo account.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 28),
                    TextFormField(
                      controller: _passwordController,
                      obscureText: true,
                      autofillHints: const [AutofillHints.newPassword],
                      decoration: const InputDecoration(labelText: 'Nuova password'),
                      validator: (value) {
                        if (value == null || value.length < 6) {
                          return 'Minimo 6 caratteri';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _confirmController,
                      obscureText: true,
                      autofillHints: const [AutofillHints.newPassword],
                      decoration: const InputDecoration(labelText: 'Conferma password'),
                      validator: (value) => value != _passwordController.text
                          ? 'Le password non coincidono'
                          : null,
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      child: LoadingButton(
                        loading: _isSaving,
                        onPressed: _save,
                        child: const Text('Salva nuova password'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: _isSaving
                          ? null
                          : () => ref.read(authControllerProvider.notifier).signOut(),
                      child: const Text('Annulla ed esci'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
