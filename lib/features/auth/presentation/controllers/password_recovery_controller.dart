import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/providers/supabase_provider.dart';

/// Tiene traccia di un recupero password in corso. Quando l'utente apre il link
/// dell'email, Supabase crea una sessione ed emette
/// [AuthChangeEvent.passwordRecovery]: da lì [pending] resta true finché la
/// nuova password non è stata salvata ([complete]) o l'utente esce. Il router lo
/// usa come `refreshListenable` per portare l'utente su `/reset-password`.
class PasswordRecoveryController extends ChangeNotifier {
  PasswordRecoveryController(Stream<AuthState> authStateChanges) {
    _subscription = authStateChanges.listen((state) {
      if (state.event == AuthChangeEvent.passwordRecovery) {
        _setPending(true);
      } else if (state.event == AuthChangeEvent.signedOut) {
        _setPending(false);
      }
    });
  }

  late final StreamSubscription<AuthState> _subscription;
  bool _pending = false;

  bool get pending => _pending;

  /// Chiamato dopo aver salvato la nuova password.
  void complete() => _setPending(false);

  void _setPending(bool value) {
    if (_pending == value) return;
    _pending = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}

final passwordRecoveryControllerProvider = Provider<PasswordRecoveryController>((ref) {
  final controller = PasswordRecoveryController(
    ref.watch(supabaseClientProvider).auth.onAuthStateChange,
  );
  ref.onDispose(controller.dispose);
  return controller;
});
