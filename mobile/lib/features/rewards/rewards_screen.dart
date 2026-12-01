import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/app_controller.dart';
import '../../app/theme/app_theme.dart';
import '../../core/data/models.dart';
import '../../core/network/supabase_config.dart';
import '../../core/widgets/shared.dart';

class RewardsScreen extends ConsumerStatefulWidget {
  const RewardsScreen({super.key});

  @override
  ConsumerState<RewardsScreen> createState() => _RewardsScreenState();
}

class _RewardsScreenState extends ConsumerState<RewardsScreen> {
  bool _showMyRedemptions = false;
  bool _busy = false;

  String _newIdempotencyKey() {
    final rng = Random.secure();
    return List.generate(
      12,
      (_) => rng.nextInt(36).toRadixString(36),
    ).join();
  }

  Future<void> _confirmAndRedeem(PartnerOffer offer, int currentBalance) async {
    if (_busy) return;
    final idempotencyKey = _newIdempotencyKey();
    final remainingBalance = currentBalance - offer.pointsCost;
    final muted = mutedTextColor(context);

    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: const Text(
                  'Confirmar troca de pontos',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                offer.title,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                '${offer.companyName} · ${offer.publicRegionLabel}',
                style: TextStyle(color: muted, fontSize: 13),
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _Row('Saldo atual', '$currentBalance pts'),
                      const SizedBox(height: 8),
                      _Row('Custo do serviço', '-${offer.pointsCost} pts'),
                      const Divider(height: 20),
                      _Row(
                        'Saldo que restará',
                        '$remainingBalance pts',
                        highlight: remainingBalance >= 0,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Condições de uso',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
              const SizedBox(height: 4),
              Text(offer.usageTerms, style: TextStyle(color: muted, height: 1.6)),
              const SizedBox(height: 10),
              const Text(
                'Acessibilidade do atendimento',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
              const SizedBox(height: 4),
              Text(
                offer.accessibilityInfo,
                style: TextStyle(color: muted, height: 1.6),
              ),
              const SizedBox(height: 10),
              Text(
                'Cancelamento e expiração: códigos ativos podem ser cancelados antes do uso ou ao expirar com devolução integral dos pontos ao saldo disponível.',
                style: TextStyle(color: muted, fontSize: 12, height: 1.6),
              ),
              if (!supabaseConfigured) ...[
                const SizedBox(height: 12),
                const DemoNotice(compact: true),
              ],
              const SizedBox(height: 18),
              if (remainingBalance < 0)
                const ErrorNotice(
                  'Saldo insuficiente para concluir este resgate.',
                ),
              FilledButton(
                onPressed: remainingBalance < 0
                    ? null
                    : () => Navigator.pop(context, true),
                child: Text(
                  supabaseConfigured
                      ? 'Confirmar resgate'
                      : 'Confirmar resgate simulado',
                ),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Voltar'),
              ),
            ],
          ),
        ),
      ),
    );

    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final redemption = await ref
          .read(appControllerProvider)
          .redeem(offer.id, idempotencyKey);
      if (!mounted) return;
      setState(() => _showMyRedemptions = true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Resgate confirmado! Código: ${redemption.code}',
          ),
        ),
      );
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancelRedemption(ServiceRedemption redemption) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref.read(appControllerProvider).cancelRedemption(redemption.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Resgate cancelado e +${redemption.pointsSpent} pts devolvidos ao saldo.',
          ),
        ),
      );
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appControllerProvider);
    if (app.user == null) return const SizedBox.shrink();
    final muted = mutedTextColor(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Catálogo e resgates')),
      body: PageBody(
        children: [
          const DemoNotice(compact: true),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Wrap(
                spacing: 16,
                runSpacing: 12,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Saldo disponível',
                        style: TextStyle(fontSize: 12, color: muted),
                      ),
                      const SizedBox(height: 4),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          '${app.wallet.availableBalance} pts',
                          style: const TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w700,
                            color: Brand.purple,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('Catálogo'),
                        selected: !_showMyRedemptions,
                        onSelected: (_) =>
                            setState(() => _showMyRedemptions = false),
                      ),
                      ChoiceChip(
                        label: Text('Comprovantes (${app.redemptions.length})'),
                        selected: _showMyRedemptions,
                        onSelected: (_) =>
                            setState(() => _showMyRedemptions = true),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (!_showMyRedemptions) ...[
            if (app.catalog.isEmpty)
              const EmptyMessage(
                title: 'Nenhuma oferta ativa no momento.',
                message:
                    'Somente empresas aprovadas com estoque e vigência válidos aparecem aqui.',
                icon: Icons.storefront_outlined,
              )
            else
              for (final offer in app.catalog)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            alignment: WrapAlignment.spaceBetween,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEEE8FF),
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: Text(
                                  '${offer.pointsCost} pts',
                                  style: const TextStyle(
                                    color: Brand.purple,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                              Text(
                                '${offer.stockRemaining} disponível(is) · até ${displayShortDate(offer.validUntil)}',
                                style: TextStyle(fontSize: 11, color: muted),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            offer.title,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${offer.companyName} · ${offer.publicRegionLabel}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: muted,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            offer.description,
                            style: TextStyle(color: muted, height: 1.6),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Acessibilidade: ${offer.accessibilityInfo}',
                            style: TextStyle(fontSize: 12, color: muted),
                          ),
                          const SizedBox(height: 14),
                          FilledButton(
                            onPressed: _busy
                                ? null
                                : () => _confirmAndRedeem(
                                    offer,
                                    app.wallet.availableBalance,
                                  ),
                            child: Text(
                              app.wallet.availableBalance >= offer.pointsCost
                                  ? 'Resgatar por ${offer.pointsCost} pts'
                                  : 'Saldo insuficiente (${offer.pointsCost} pts)',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
          ] else ...[
            if (app.redemptions.isEmpty)
              const EmptyMessage(
                title: 'Você ainda não resgatou serviços.',
                message:
                    'Escolha um benefício no catálogo para gerar seu comprovante com código único.',
                icon: Icons.confirmation_number_outlined,
              )
            else
              for (final r in app.redemptions)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              _RedemptionBadge(r.status),
                              Text(
                                '${r.pointsSpent} pts',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: muted,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            r.offerTitle,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            r.companyName,
                            style: TextStyle(fontSize: 12, color: muted),
                          ),
                          const SizedBox(height: 12),
                          Semantics(
                            label: 'Código do comprovante: ${r.code}',
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: Brand.background,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: Theme.of(context).colorScheme.outline,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    supabaseConfigured
                                        ? 'COMPROVANTE DE RESGATE'
                                        : 'COMPROVANTE SIMULADO (DEMO)',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 1,
                                      color: muted,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  SelectableText(
                                    r.code,
                                    style: const TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 1.5,
                                      color: Brand.purple,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Válido até ${displayShortDate(r.expiresAt)}',
                                    style: TextStyle(fontSize: 11, color: muted),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (r.status == RedemptionStatus.active) ...[
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              onPressed: _busy ? null : () => _cancelRedemption(r),
                              icon: const Icon(Icons.undo),
                              label: const Text(
                                'Cancelar resgate e devolver pontos',
                              ),
                            ),
                          ],
                        ],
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

class _Row extends StatelessWidget {
  const _Row(this.label, this.value, {this.highlight = false});
  final String label, value;
  final bool highlight;
  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    spacing: 12,
    children: [
      Text(label, style: TextStyle(color: mutedTextColor(context))),
      Text(
        value,
        style: TextStyle(
          fontWeight: FontWeight.w700,
          color: highlight ? Brand.purple : Brand.navy,
        ),
      ),
    ],
  );
}

class _RedemptionBadge extends StatelessWidget {
  const _RedemptionBadge(this.status);
  final RedemptionStatus status;
  @override
  Widget build(BuildContext context) {
    final (color, bg) = switch (status) {
      RedemptionStatus.active => (
        const Color(0xFF1C5239),
        const Color(0xFFE7F5EC),
      ),
      RedemptionStatus.used => (
        const Color(0xFF134B7A),
        const Color(0xFFE8F2FF),
      ),
      RedemptionStatus.cancelled => (
        const Color(0xFF8C1829),
        const Color(0xFFFFECEF),
      ),
      RedemptionStatus.expired => (
        const Color(0xFF42485E),
        const Color(0xFFECEEF6),
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        status.label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
