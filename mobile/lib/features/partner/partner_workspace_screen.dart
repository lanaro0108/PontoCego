import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app/app_controller.dart';
import '../../app/theme/app_theme.dart';
import '../../core/data/models.dart';
import '../../core/widgets/shared.dart';

class PartnerWorkspaceScreen extends ConsumerStatefulWidget {
  const PartnerWorkspaceScreen({super.key});

  @override
  ConsumerState<PartnerWorkspaceScreen> createState() =>
      _PartnerWorkspaceScreenState();
}

class _PartnerWorkspaceScreenState
    extends ConsumerState<PartnerWorkspaceScreen> {
  bool _busy = false;
  Future<void> _updateReport(BarrierReport report, ReportStatus status) async {
    var note = '';
    final submit = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          status == ReportStatus.progress
              ? 'Iniciar atendimento'
              : 'Marcar como concluído',
        ),
        content: TextField(
          maxLines: 3,
          onChanged: (value) => note = value,
          decoration: const InputDecoration(
            labelText: 'Registro da atualização',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
    if (submit == true && mounted) {
      try {
        await ref
            .read(appControllerProvider)
            .updateAssignedReport(report.id, status, note);
      } catch (e) {
        if (mounted) showError(context, e);
      }
    }
  }

  Widget _resolutionWorkspace(AppController app) {
    final partner = app.myPartner;
    if (app.isPartnerApplicationPending && partner != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Solicitação da empresa')),
        body: PageBody(
          children: [
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.hourglass_top_outlined,
                      color: Brand.purple,
                      size: 32,
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Cadastro em análise',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${partner.companyName} · ${partner.publicRegionLabel}',
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Enquanto a equipe analisa a solicitação, as funções da empresa ficam indisponíveis. Você receberá acesso a elas após a aprovação.',
                      style: TextStyle(height: 1.6),
                    ),
                    if (partner.reviewNote?.isNotEmpty == true) ...[
                      const SizedBox(height: 12),
                      Text('Observação: ${partner.reviewNote}'),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }
    if (app.user?.role != UserRole.partner ||
        partner == null ||
        partner.approvalStatus != PartnerApprovalStatus.approved) {
      return Scaffold(
        appBar: AppBar(title: const Text('Empresa')),
        body: const PageBody(
          children: [
            EmptyMessage(
              title: 'Acesso indisponível',
              message:
                  'A área de empresa fica disponível após a aprovação do cadastro.',
              icon: Icons.lock_outline,
            ),
          ],
        ),
      );
    }
    final reports = app.reports
        .where((r) => r.assignedPartnerId == partner.id)
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Barreiras atribuídas')),
      body: PageBody(
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.storefront_outlined),
              title: Text(partner.companyName),
              subtitle: Text(
                'Saldo: ${app.wallet.availableBalance} pts · ${app.transactions.length} lançamentos',
              ),
            ),
          ),
          const SectionTitle('Ocorrências da empresa'),
          if (reports.isEmpty)
            const EmptyMessage(
              title: 'Nenhuma barreira atribuída',
              message:
                  'Quando a administração encaminhar uma ocorrência, ela aparecerá aqui.',
              icon: Icons.task_alt_outlined,
            ),
          for (final report in reports)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      report.title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 17,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${report.displayLocation(app.user)} · ${report.status.label}',
                    ),
                    const SizedBox(height: 8),
                    Text(report.description),
                    if (report.exactLocationDetail?.isNotEmpty == true)
                      Text('Detalhe: ${report.exactLocationDetail}'),
                    if (report.photoPath != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: RemoteEvidencePhoto(report.photoPath!),
                      ),
                    const SizedBox(height: 12),
                    for (final update in report.updates)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(update.note),
                        subtitle: Text(
                          '${update.status.label} · ${update.at.toLocal()}',
                        ),
                      ),
                    if (report.status != ReportStatus.resolved)
                      Wrap(
                        spacing: 8,
                        children: [
                          OutlinedButton(
                            onPressed: _busy
                                ? null
                                : () => _updateReport(
                                    report,
                                    ReportStatus.progress,
                                  ),
                            child: const Text('Em andamento'),
                          ),
                          FilledButton(
                            onPressed: _busy
                                ? null
                                : () => _updateReport(
                                    report,
                                    ReportStatus.resolved,
                                  ),
                            child: const Text('Concluído'),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          const SectionTitle('Extrato de pontos da empresa'),
          for (final tx in app.transactions)
            ListTile(
              title: Text(tx.note),
              trailing: Text('${tx.amount > 0 ? '+' : ''}${tx.amount} pts'),
            ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appControllerProvider);
    return _resolutionWorkspace(app);
  }
}
