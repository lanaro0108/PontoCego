import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../app/app_controller.dart';
import '../../app/theme/app_theme.dart';
import '../../core/data/models.dart';
import '../../core/network/supabase_config.dart';
import '../../core/widgets/shared.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appControllerProvider);
    final user = app.user;
    if (user == null) return const SizedBox.shrink();
    final firstName = user.name.split(' ').first;
    final mine = app.reports.where((r) => r.authorId == user.id).length;
    final muted = mutedTextColor(context);

    return Scaffold(
      appBar: AppBar(
        title: const BrandLogo(width: 152),
        actions: [
          IconButton(
            tooltip: 'Ranking e pontos',
            onPressed: () => context.push('/ranking'),
            icon: const Icon(Icons.emoji_events_outlined),
          ),
          IconButton(
            tooltip: 'Meu perfil',
            onPressed: () => context.go('/profile'),
            icon: const Icon(Icons.person_outline),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: PageBody(
        children: [
          const SizedBox(height: 12),
          Text(
            'UM NOVO OLHAR SOBRE O SEU ESPAÇO',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.5,
              color: muted,
            ),
          ),
          const SizedBox(height: 10),
          Semantics(
            header: true,
            child: Text(
              'Olá, $firstName.',
              style: const TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.w700,
                letterSpacing: -1,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ExcludeSemantics(
                child: Icon(Icons.public, size: 19, color: Brand.purple),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  user.organizationName,
                  style: TextStyle(color: muted, fontSize: 13, height: 1.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Container(
            decoration: BoxDecoration(
              color: Brand.purple,
              borderRadius: BorderRadius.circular(23),
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              children: [
                Positioned(
                  right: -20,
                  top: 20,
                  child: Opacity(opacity: .14, child: brandSymbol(size: 180)),
                ),
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Seu olhar faz\na diferença.',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 27,
                          height: 1.2,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -.8,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Relatos aprovados somam +${app.wallet.pointsPerApprovedReport} pts no ranking e viram benefícios em parceiros.',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          height: 1.7,
                        ),
                      ),
                      const SizedBox(height: 20),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: Brand.purple,
                        ),
                        onPressed: () => context.push('/new'),
                        icon: const Icon(Icons.add, size: 20),
                        label: const Text('Registrar barreira'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Semantics(
            container: true,
            label:
                'Resumo de pontos. Saldo disponível: ${app.wallet.availableBalance} pontos. Pontuação do ranking: ${app.wallet.earnedPoints} pontos. Posição: ${app.wallet.rankPosition ?? 'sem classificação'}.',
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 16,
                      runSpacing: 12,
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        _Stat(
                          'Saldo disponível',
                          '${app.wallet.availableBalance} pts',
                        ),
                        _Stat(
                          'Pontos no ranking',
                          '${app.wallet.earnedPoints} pts',
                        ),
                        _Stat(
                          'Minha posição',
                          app.wallet.rankPosition == null
                              ? '—'
                              : '#${app.wallet.rankPosition}',
                        ),
                      ],
                    ),
                    const Divider(height: 24),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () => context.push('/ranking'),
                          icon: const Icon(Icons.leaderboard_outlined),
                          label: const Text('Ver ranking e extrato'),
                        ),
                        FilledButton.tonalIcon(
                          onPressed: () => context.go('/rewards'),
                          icon: const Icon(Icons.card_giftcard_outlined),
                          label: const Text('Trocar pontos'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          const DemoNotice(compact: true),
          if (user.role == UserRole.partner || app.myPartner != null) ...[
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 10,
                ),
                leading: const Icon(
                  Icons.storefront_outlined,
                  color: Brand.purple,
                ),
                title: const Text(
                  'Área da empresa parceira',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  app.myPartner == null
                      ? 'Solicite o cadastro da sua empresa'
                      : 'Status: ${app.myPartner!.approvalStatus.label} · Validar códigos e ofertas',
                  style: TextStyle(fontSize: 12, color: muted),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/partner'),
              ),
            ),
          ],
          if (user.role == UserRole.admin) ...[
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 10,
                ),
                leading: const Icon(
                  Icons.admin_panel_settings_outlined,
                  color: Brand.purple,
                ),
                title: const Text(
                  'Moderação e administração',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  'Aprovar relatos, parceiros e configurar pontos',
                  style: TextStyle(fontSize: 12, color: muted),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/admin'),
              ),
            ),
          ],
          const SectionTitle('Um espaço, muitas perspectivas'),
          Card(
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 18,
                vertical: 8,
              ),
              leading: const Icon(
                Icons.description_outlined,
                color: Brand.purple,
              ),
              title: const Text(
                'Meus relatos',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                '$mine ${mine == 1 ? 'contribuição' : 'contribuições'} ${supabaseConfigured ? 'na comunidade' : 'salva${mine == 1 ? '' : 's'} neste dispositivo'}',
                style: TextStyle(fontSize: 12, color: muted),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.go('/mine'),
            ),
          ),
          SectionTitle(
            'Ocorrências recentes',
            action: 'Ver todas',
            onAction: () => context.go('/reports'),
          ),
          if (app.reports.isEmpty)
            EmptyMessage(
              title: 'Todo olhar conta.',
              message: 'Ainda não há ocorrências registradas.',
              action: 'Registrar uma barreira',
              onAction: () => context.push('/new'),
            )
          else
            ...app.reports.take(3).map((r) => ReportCard(r, viewer: user)),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);
  final String label, value;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: TextStyle(fontSize: 11, color: mutedTextColor(context))),
      const SizedBox(height: 4),
      Text(
        value,
        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
      ),
    ],
  );
}
