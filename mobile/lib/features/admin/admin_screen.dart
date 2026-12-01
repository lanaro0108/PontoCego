import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../app/app_controller.dart';
import '../../app/theme/app_theme.dart';
import '../../core/data/models.dart';
import '../../core/widgets/shared.dart';

class AdminScreen extends ConsumerStatefulWidget {
  const AdminScreen({super.key});

  @override
  ConsumerState<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends ConsumerState<AdminScreen> {
  final _pointsController = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _pointsController.dispose();
    super.dispose();
  }

  Future<void> _savePoints() async {
    final pts = int.tryParse(_pointsController.text.trim());
    if (pts == null || pts <= 0) {
      showError(context, const AppFailure('Informe uma quantidade válida.'));
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(appControllerProvider).setPointsPerReport(pts);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Pontuação por relato atualizada para $pts pts.')),
      );
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reviewPartner(
    PartnerCompany partner,
    PartnerApprovalStatus decision,
  ) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(appControllerProvider)
          .reviewPartner(partnerId: partner.id, decision: decision);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${partner.companyName}: ${decision.label}.',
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
    final user = app.user;
    if (user == null || user.role != UserRole.admin) {
      return Scaffold(
        appBar: AppBar(title: const Text('Moderação')),
        body: const PageBody(
          children: [
            EmptyMessage(
              title: 'Acesso restrito.',
              message: 'Somente moderadores e administradores acessam esta tela.',
              icon: Icons.lock_outline,
            ),
          ],
        ),
      );
    }
    final muted = mutedTextColor(context);
    final pendingReports = app.reports
        .where((r) => r.moderationStatus == ModerationStatus.pending)
        .toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Moderação e gestão')),
      body: PageBody(
        children: [
          const DemoNotice(compact: true),
          const SectionTitle('Pontos por relato aprovado'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Valor atual: ${app.wallet.pointsPerApprovedReport} pts por relato aprovado.',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _pointsController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Nova pontuação fixa',
                      hintText: 'Ex.: 50',
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: _busy ? null : _savePoints,
                    child: const Text('Salvar pontuação'),
                  ),
                ],
              ),
            ),
          ),
          SectionTitle('Relatos aguardando validação (${pendingReports.length})'),
          if (pendingReports.isEmpty)
            const Text('Nenhum relato pendente no momento.')
          else
            for (final r in pendingReports)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  child: ListTile(
                    title: Text(
                      r.title,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      '${r.displayLocation(user)} · +${r.expectedPoints} pts previstos',
                      style: TextStyle(color: muted, fontSize: 12),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/reports/${r.id}'),
                  ),
                ),
              ),
          SectionTitle('Solicitações de empresas (${app.adminPartners.length})'),
          for (final p in app.adminPartners)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.companyName,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${p.city} · Responsável: ${p.responsibleName} · Status: ${p.approvalStatus.label}',
                        style: TextStyle(color: muted, fontSize: 12),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.tonal(
                            onPressed: _busy
                                ? null
                                : () => _reviewPartner(
                                    p,
                                    PartnerApprovalStatus.approved,
                                  ),
                            child: const Text('Aprovar'),
                          ),
                          OutlinedButton(
                            onPressed: _busy
                                ? null
                                : () => _reviewPartner(
                                    p,
                                    PartnerApprovalStatus.rejected,
                                  ),
                            child: const Text('Rejeitar'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
