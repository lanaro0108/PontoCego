import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/app_controller.dart';
import '../../app/theme/app_theme.dart';
import '../../core/data/models.dart';
import '../../core/widgets/shared.dart';

class RankingScreen extends ConsumerWidget {
  const RankingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appControllerProvider);
    final user = app.user;
    if (user == null) return const SizedBox.shrink();
    final muted = mutedTextColor(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          user.role == UserRole.admin
              ? 'Ranking da organização'
              : 'Ranking e extrato',
        ),
      ),
      body: PageBody(
        children: [
          const DemoNotice(compact: true),
          const SizedBox(height: 16),
          if (user.role != UserRole.admin)
            Semantics(
              container: true,
              label:
                  'Sua posição privada: ${app.wallet.rankPosition == null ? 'sem pontuação ainda' : '${app.wallet.rankPosition}º lugar'}. Pontos ganhos no ranking: ${app.wallet.earnedPoints}. Saldo disponível para resgate: ${app.wallet.availableBalance}.',
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: const Text(
                          'Sua posição privada',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 20,
                        runSpacing: 12,
                        children: [
                          _Metric(
                            'Posição atual',
                            app.wallet.rankPosition == null
                                ? '—'
                                : '#${app.wallet.rankPosition}',
                          ),
                          _Metric(
                            'Pontos no ranking',
                            '${app.wallet.earnedPoints} pts',
                          ),
                          _Metric(
                            'Saldo disponível',
                            '${app.wallet.availableBalance} pts',
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'Apelido público autorizado: ${user.displayAlias} (${user.rankingVisible ? 'visível no ranking' : 'anonimizado como participante'}).',
                        style: TextStyle(
                          fontSize: 12,
                          color: muted,
                          height: 1.6,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Resgates reduzem apenas o saldo disponível; o ranking soma somente os pontos ganhos com relatos aprovados.',
                        style: TextStyle(
                          fontSize: 12,
                          color: muted,
                          height: 1.6,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          const SectionTitle('Ranking de participação'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Desempate: maior pontuação válida → mais relatos aprovados → quem atingiu a pontuação primeiro. Nenhuma foto, relato ou endereço exato é exibido.',
                    style: TextStyle(fontSize: 12, color: muted, height: 1.6),
                  ),
                  const SizedBox(height: 12),
                  if (app.leaderboard.isEmpty)
                    const Text('Ainda não há participações pontuadas.')
                  else
                    for (final entry in app.leaderboard)
                      Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: entry.isCurrentUser
                              ? const Color(0xFFEEE8FF)
                              : Brand.background,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: entry.isCurrentUser
                                ? Brand.purple
                                : Theme.of(context).colorScheme.outline,
                          ),
                        ),
                        child: Semantics(
                          label:
                              '${entry.rankPosition}º lugar: ${entry.publicAlias}, ${entry.earnedPoints} pontos, ${entry.approvedReportsCount} relatos aprovados${entry.isCurrentUser ? ', sua conta' : ''}.',
                          child: Wrap(
                            spacing: 12,
                            runSpacing: 6,
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Wrap(
                                spacing: 10,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  CircleAvatar(
                                    radius: 16,
                                    backgroundColor: entry.isCurrentUser
                                        ? Brand.purple
                                        : Colors.white,
                                    foregroundColor: entry.isCurrentUser
                                        ? Colors.white
                                        : Brand.navy,
                                    child: Text(
                                      '${entry.rankPosition}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        entry.isCurrentUser
                                            ? '${entry.publicAlias} (você)'
                                            : entry.publicAlias,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      Text(
                                        '${entry.approvedReportsCount} relato(s) aprovado(s)',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: muted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                              Text(
                                '${entry.earnedPoints} pts',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: Brand.purple,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                ],
              ),
            ),
          ),
          if (user.role != UserRole.admin) ...[
            const SectionTitle('Histórico de pontos'),
            if (app.transactions.isEmpty)
              const EmptyMessage(
                title: 'Nenhuma movimentação ainda.',
                message:
                    'Seus créditos por relatos aprovados, resgates e estornos aparecerão aqui.',
                icon: Icons.receipt_long_outlined,
              )
            else
              for (final tx in app.transactions)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Card(
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      leading: ExcludeSemantics(
                        child: Icon(
                          tx.type == PointTransactionType.creditReport
                              ? Icons.add_circle_outline
                              : tx.type == PointTransactionType.refundRedemption
                              ? Icons.replay_outlined
                              : Icons.remove_circle_outline,
                          color: tx.amount > 0
                              ? const Color(0xFF1C5239)
                              : const Color(0xFF8C1829),
                        ),
                      ),
                      title: Text(
                        tx.note,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                      subtitle: Text(
                        '${tx.type.label} · ${displayDate(tx.createdAt)}',
                        style: TextStyle(fontSize: 11, color: muted),
                      ),
                      trailing: Text(
                        tx.amount > 0
                            ? '+${tx.amount} pts'
                            : '${tx.amount} pts',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: tx.amount > 0
                              ? const Color(0xFF1C5239)
                              : const Color(0xFF8C1829),
                        ),
                      ),
                    ),
                  ),
                ),
          ],
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric(this.label, this.value);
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
        style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700),
      ),
    ],
  );
}
