import 'dart:async';

import 'package:cobudget/features/auth/presentation/controllers/password_recovery_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  late StreamController<AuthState> auth;
  late PasswordRecoveryController controller;
  late int notifications;

  setUp(() {
    auth = StreamController<AuthState>();
    controller = PasswordRecoveryController(auth.stream);
    notifications = 0;
    controller.addListener(() => notifications++);
  });

  tearDown(() async {
    controller.dispose();
    await auth.close();
  });

  Future<void> emit(AuthChangeEvent event) async {
    auth.add(AuthState(event, null));
    await pumpEventQueue();
  }

  test('passwordRecovery attiva il recupero, complete lo chiude', () async {
    expect(controller.pending, isFalse);
    await emit(AuthChangeEvent.passwordRecovery);
    expect(controller.pending, isTrue);
    controller.complete();
    expect(controller.pending, isFalse);
    expect(notifications, 2);
  });

  test('un normale login non attiva il recupero', () async {
    await emit(AuthChangeEvent.signedIn);
    expect(controller.pending, isFalse);
    expect(notifications, 0);
  });

  test('il logout annulla un recupero in corso', () async {
    await emit(AuthChangeEvent.passwordRecovery);
    await emit(AuthChangeEvent.signedOut);
    expect(controller.pending, isFalse);
  });

  test('il recupero resta attivo agli altri eventi (es. tokenRefreshed)', () async {
    await emit(AuthChangeEvent.passwordRecovery);
    await emit(AuthChangeEvent.tokenRefreshed);
    expect(controller.pending, isTrue);
  });
}
