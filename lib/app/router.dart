import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/providers/supabase_provider.dart';
import '../core/utils/go_router_refresh_stream.dart';
import '../features/auth/presentation/controllers/password_recovery_controller.dart';
import '../features/auth/presentation/screens/auth_screen.dart';
import '../features/auth/presentation/screens/reset_password_screen.dart';
import '../features/budget/presentation/screens/budgets_dashboard_screen.dart';
import '../features/budget/presentation/screens/settings_screen.dart';
import '../features/expenses/presentation/screens/budget_summary_screen.dart';
import '../features/expenses/presentation/screens/category_management_screen.dart';
import '../features/expenses/presentation/screens/home_screen.dart';
import '../features/expenses/presentation/screens/manual_expense_screen.dart';
import '../features/screenshot/presentation/screens/screenshot_import_screen.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final supabase = ref.watch(supabaseClientProvider);
  // Letto prima di creare il refresh sullo stream auth, così riceve l'evento
  // passwordRecovery prima che il router rivaluti il redirect.
  final recovery = ref.watch(passwordRecoveryControllerProvider);

  final refreshListenable = GoRouterRefreshStream(supabase.auth.onAuthStateChange);
  ref.onDispose(refreshListenable.dispose);

  return GoRouter(
    initialLocation: '/',
    refreshListenable: Listenable.merge([refreshListenable, recovery]),
    redirect: (context, state) {
      final isLoggedIn = supabase.auth.currentSession != null;
      final isLoggingIn = state.matchedLocation == '/login';
      final isResetting = state.matchedLocation == '/reset-password';

      // Recupero password in corso (link dell'email aperto): la sessione esiste
      // già, ma prima di entrare nell'app l'utente deve scegliere la nuova password.
      if (recovery.pending && isLoggedIn) {
        return isResetting ? null : '/reset-password';
      }
      if (isResetting) {
        return isLoggedIn ? '/' : '/login';
      }

      if (!isLoggedIn) {
        return isLoggingIn ? null : '/login';
      }
      if (isLoggingIn) {
        return '/';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/',
        name: 'home',
        builder: (context, state) => const BudgetsDashboardScreen(),
      ),
      GoRoute(
        path: '/login',
        name: 'login',
        builder: (context, state) => const AuthScreen(),
      ),
      GoRoute(
        path: '/reset-password',
        name: 'reset-password',
        builder: (context, state) => const ResetPasswordScreen(),
      ),
      GoRoute(
        path: '/budget/:budgetId',
        name: 'budget-home',
        builder: (context, state) => HomeScreen(budgetId: state.pathParameters['budgetId']!),
      ),
      GoRoute(
        path: '/budget/:budgetId/summary',
        name: 'budget-summary',
        builder: (context, state) =>
            BudgetSummaryScreen(budgetId: state.pathParameters['budgetId']!),
      ),
      GoRoute(
        path: '/budget/:budgetId/expenses/new',
        name: 'expense-new',
        builder: (context, state) =>
            ManualExpenseScreen(budgetId: state.pathParameters['budgetId']!),
      ),
      GoRoute(
        path: '/budget/:budgetId/categories',
        name: 'budget-categories',
        builder: (context, state) =>
            CategoryManagementScreen(budgetId: state.pathParameters['budgetId']!),
      ),
      GoRoute(
        path: '/budget/:budgetId/import',
        name: 'expense-import',
        builder: (context, state) =>
            ScreenshotImportScreen(budgetId: state.pathParameters['budgetId']!),
      ),
      GoRoute(
        path: '/settings',
        name: 'settings',
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: '/budget/:budgetId/settings',
        name: 'budget-settings',
        builder: (context, state) =>
            SettingsScreen(budgetId: state.pathParameters['budgetId']!),
      ),
    ],
  );
});
