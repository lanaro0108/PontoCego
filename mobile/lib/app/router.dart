import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/widgets/shared.dart';
import '../core/data/models.dart';
import '../features/admin/admin_screen.dart';
import '../features/auth/auth_screen.dart';
import '../features/home/home_screen.dart';
import '../features/locations/locations_screen.dart';
import '../features/partner/partner_workspace_screen.dart';
import '../features/profile/profile_screen.dart';
import '../features/ranking/ranking_screen.dart';
import '../features/reports/new_report_screen.dart';
import '../features/reports/report_detail_screen.dart';
import '../features/reports/reports_screen.dart';
import '../features/rewards/rewards_screen.dart';
import 'app_controller.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final controller = ref.read(appControllerProvider);
  final root = GlobalKey<NavigatorState>();
  final router = GoRouter(
    navigatorKey: root,
    initialLocation: '/home',
    refreshListenable: controller,
    redirect: (context, state) {
      if (!controller.ready) return state.uri.path == '/boot' ? null : '/boot';
      final auth =
          state.uri.path == '/login' ||
          state.uri.path == '/register' ||
          state.uri.path == '/register/partner';
      if (controller.user == null) return auth ? null : '/login';
      if (auth || state.uri.path == '/boot') return '/home';
      if (controller.user!.role != UserRole.user && state.uri.path == '/new')
        return '/home';
      if (controller.user!.role != UserRole.user &&
          state.uri.path.endsWith('/edit')) {
        return '/reports';
      }
      if (controller.user!.role != UserRole.user && state.uri.path == '/mine') {
        return '/reports';
      }
      if (controller.user!.role == UserRole.admin &&
          state.uri.path == '/rewards')
        return '/home';
      return null;
    },
    errorBuilder: (context, state) => Scaffold(
      body: SafeArea(
        child: EmptyMessage(
          title: 'Essa tela não foi encontrada.',
          message: 'Volte ao início para continuar.',
          action: 'Voltar ao início',
          onAction: () => context.go('/home'),
        ),
      ),
    ),
    routes: [
      GoRoute(path: '/boot', builder: (context, state) => const BootScreen()),
      GoRoute(path: '/login', builder: (context, state) => const AuthScreen()),
      GoRoute(
        path: '/register',
        builder: (context, state) => const AuthScreen(register: true),
      ),
      GoRoute(
        path: '/register/partner',
        builder: (context, state) =>
            const AuthScreen(register: true, partnerRegister: true),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/home',
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/reports',
                builder: (context, state) => const ReportsScreen(),
                routes: [
                  GoRoute(
                    path: ':id',
                    parentNavigatorKey: root,
                    pageBuilder: (context, state) => _page(
                      context,
                      state,
                      ReportDetailScreen(id: state.pathParameters['id']!),
                    ),
                    routes: [
                      GoRoute(
                        path: 'edit',
                        parentNavigatorKey: root,
                        pageBuilder: (context, state) {
                          final report = controller.report(
                            state.pathParameters['id']!,
                          );
                          if (report == null) {
                            return _page(
                              context,
                              state,
                              Scaffold(
                                body: SafeArea(
                                  child: EmptyMessage(
                                    title: 'Relato não encontrado.',
                                    message:
                                        'Ele não está disponível para edição.',
                                    action: 'Voltar aos relatos',
                                    onAction: () => context.go('/reports'),
                                  ),
                                ),
                              ),
                            );
                          }
                          return _page(
                            context,
                            state,
                            NewReportScreen(editingReport: report),
                          );
                        },
                      ),
                      GoRoute(
                        path: 'success',
                        parentNavigatorKey: root,
                        pageBuilder: (context, state) => _page(
                          context,
                          state,
                          ReportSuccessScreen(id: state.pathParameters['id']!),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/rewards',
                builder: (context, state) => const RewardsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/mine',
                builder: (context, state) => const ReportsScreen(mine: true),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/profile',
                builder: (context, state) => const ProfileScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/ranking',
                builder: (context, state) => const RankingScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/partner',
                builder: (context, state) => const PartnerWorkspaceScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/admin',
                builder: (context, state) => const AdminScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/new',
        pageBuilder: (context, state) =>
            _page(context, state, const NewReportScreen()),
      ),
      GoRoute(
        path: '/locations',
        pageBuilder: (context, state) => _page(
          context,
          state,
          LocationsScreen(selected: state.uri.queryParameters['selected']),
        ),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

Page<dynamic> _page(BuildContext context, GoRouterState state, Widget child) =>
    CustomTransitionPage<dynamic>(
      key: state.pageKey,
      child: child,
      transitionDuration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 180),
      reverseTransitionDuration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 140),
      transitionsBuilder: (context, animation, secondary, child) =>
          FadeTransition(opacity: animation, child: child),
    );

class AppShell extends ConsumerWidget {
  const AppShell(this.shell, {super.key});
  final StatefulNavigationShell shell;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appControllerProvider);
    final role = app.user?.role ?? UserRole.user;
    final pendingPartner = app.isPartnerApplicationPending;
    final branches = pendingPartner
        ? const [0, 1, 4]
        : role == UserRole.admin
        ? const [0, 1, 5, 7, 4]
        : role == UserRole.partner
        ? const [0, 1, 5, 6, 4]
        : const [0, 1, 2, 3, 4];
    final selected = branches.indexOf(shell.currentIndex);
    return Scaffold(
      body: shell,
      bottomNavigationBar: NavigationBar(
        animationDuration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 200),
        selectedIndex: selected < 0 ? 0 : selected,
        onDestinationSelected: (index) {
          final branch = branches[index];
          shell.goBranch(branch, initialLocation: branch == shell.currentIndex);
        },
        destinations: [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Início',
          ),
          NavigationDestination(
            icon: Icon(Icons.place_outlined),
            selectedIcon: Icon(Icons.place),
            label: 'Ocorrências',
          ),
          if (role == UserRole.admin || role == UserRole.partner)
            NavigationDestination(
              icon: Icon(Icons.emoji_events_outlined),
              selectedIcon: Icon(Icons.emoji_events),
              label: 'Ranking',
            ),
          if (role == UserRole.partner)
            NavigationDestination(
              icon: Icon(Icons.storefront_outlined),
              selectedIcon: Icon(Icons.storefront),
              label: 'Parceria',
            ),
          if (role == UserRole.admin)
            NavigationDestination(
              icon: Icon(Icons.admin_panel_settings_outlined),
              selectedIcon: Icon(Icons.admin_panel_settings),
              label: 'Moderação',
            ),
          if (role == UserRole.user && !pendingPartner)
            NavigationDestination(
              icon: Icon(Icons.card_giftcard_outlined),
              selectedIcon: Icon(Icons.card_giftcard),
              label: 'Benefícios',
            ),
          if (role == UserRole.user && !pendingPartner)
            NavigationDestination(
              icon: Icon(Icons.description_outlined),
              selectedIcon: Icon(Icons.description),
              label: 'Meus relatos',
            ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Perfil',
          ),
        ],
      ),
    );
  }
}

class BootScreen extends ConsumerWidget {
  const BootScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appControllerProvider);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: app.startupError == null
                ? const Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      BrandLogo(),
                      SizedBox(height: 30),
                      CircularProgressIndicator(),
                      SizedBox(height: 20),
                      Text('Preparando seu espaço…'),
                    ],
                  )
                : EmptyMessage(
                    title: 'Vamos tentar novamente?',
                    message: app.startupError!,
                    action: 'Tentar novamente',
                    onAction: app.initialize,
                    icon: Icons.error_outline,
                  ),
          ),
        ),
      ),
    );
  }
}
