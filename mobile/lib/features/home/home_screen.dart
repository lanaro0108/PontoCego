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
    final pendingPartner = app.isPartnerApplicationPending;
    final firstName = user.name.split(' ').first;
    final mine = app.reports.where((r) => r.authorId == user.id).length;
    final muted = mutedTextColor(context);
    final heroTitle = pendingPartner
        ? 'Sua solicitação\nestá em análise.'
        : user.role == UserRole.admin
        ? 'Uma gestão que\ntransforma espaços.'
        : user.role == UserRole.partner
        ? 'Sua equipe pode\nremover barreiras.'
        : 'Seu olhar faz\na diferença.';
    final heroDescription = pendingPartner
        ? 'A equipe administrativa está analisando o cadastro da empresa. As funções empresariais serão liberadas após a aprovação.'
        : user.role == UserRole.admin
        ? 'Acompanhe ocorrências, parceiros e melhorias da organização.'
        : user.role == UserRole.partner
        ? 'Resolva as barreiras encaminhadas à sua empresa e acompanhe seus pontos.'
        : 'Relatos aprovados somam +${app.wallet.pointsPerApprovedReport} pts no ranking e viram benefícios em parceiros.';

    return Scaffold(
      appBar: AppBar(
        title: const BrandLogo(width: 152),
        actions: [
          if (user.role == UserRole.user && !pendingPartner)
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
                      Text(
                        heroTitle,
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
                        heroDescription,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          height: 1.7,
                        ),
                      ),
                      const SizedBox(height: 20),
                      if (user.role == UserRole.user && !pendingPartner)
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
          if (user.role != UserRole.admin && !pendingPartner)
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
                          if (user.role == UserRole.user)
                            OutlinedButton.icon(
                              onPressed: () => context.push('/ranking'),
                              icon: const Icon(Icons.leaderboard_outlined),
                              label: const Text('Ver ranking e extrato'),
                            ),
                          if (user.role != UserRole.admin)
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
          if (pendingPartner) ...[
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 10,
                ),
                leading: const Icon(
                  Icons.hourglass_top_outlined,
                  color: Brand.purple,
                ),
                title: const Text(
                  'Solicitação de empresa em análise',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  app.myPartner!.companyName,
                  style: TextStyle(fontSize: 12, color: muted),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/partner'),
              ),
            ),
          ] else if (user.role != UserRole.partner &&
              app.myPartner != null) ...[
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
          if (user.role == UserRole.user && !pendingPartner) ...[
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
          ],
          SectionTitle(
            'Ocorrências recentes',
            action: 'Ver todas',
            onAction: () => context.go('/reports'),
          ),
          if (app.reports.isEmpty)
            EmptyMessage(
              title: user.role == UserRole.user && !pendingPartner
                  ? 'Todo olhar conta.'
                  : 'Ainda não há ocorrências.',
              message: user.role == UserRole.user && !pendingPartner
                  ? 'Registre uma barreira para iniciar o acompanhamento.'
                  : 'As ocorrências da organização aparecerão aqui.',
              action: user.role == UserRole.user && !pendingPartner
                  ? 'Registrar uma barreira'
                  : null,
              onAction: user.role == UserRole.user && !pendingPartner
                  ? () => context.push('/new')
                  : null,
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
      Text(
        label,
        style: TextStyle(fontSize: 11, color: mutedTextColor(context)),
      ),
      const SizedBox(height: 4),
      Text(
        value,
        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
      ),
    ],
  );
}
