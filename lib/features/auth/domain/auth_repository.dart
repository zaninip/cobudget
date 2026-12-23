import 'package:supabase_flutter/supabase_flutter.dart';

/// Astrazione sull'autenticazione, basata su Supabase Auth (email/password).
abstract class AuthRepository {
  User? get currentUser;

  Stream<AuthState> get authStateChanges;

  Future<AuthResponse> signInWithPassword({
    required String email,
    required String password,
  });

  Future<AuthResponse> signUpWithPassword({
    required String email,
    required String password,
  });

  Future<void> signOut();

  /// Invia l'email con il link per reimpostare la password. Il link riapre
  /// l'app (deep link) con una sessione di recupero: Supabase emette allora
  /// l'evento `AuthChangeEvent.passwordRecovery`.
  Future<void> sendPasswordResetEmail(String email);

  /// Imposta una nuova password per l'utente della sessione corrente (usato
  /// dopo il link di recupero).
  Future<void> updatePassword(String password);
}
