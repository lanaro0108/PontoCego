import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../app/app_controller.dart';
import '../../app/theme/app_theme.dart';
import '../../core/data/models.dart';
import '../../core/widgets/shared.dart';

class ReportDetailScreen extends ConsumerStatefulWidget {
  const ReportDetailScreen({super.key, required this.id});
  final String id;

  @override
  ConsumerState<ReportDetailScreen> createState() => _ReportDetailScreenState();
}

class _ReportDetailScreenState extends ConsumerState<ReportDetailScreen> {
  final _noteController = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _editPending(BarrierReport report) async {
    await context.push<void>('/reports/${report.id}/edit');
  }

  Future<void> _deletePending(BarrierReport report) async {
    final delete = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Excluir relato?'),
        content: const Text('Esta ação remove o relato pendente e sua foto.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (delete == true && mounted) {
      try {
        await ref.read(appControllerProvider).deleteOwnPendingReport(report.id);
        if (mounted) context.go('/mine');
      } catch (e) {
        if (mounted) showError(context, e);
      }
    }
  }

  Future<void> _moderate(
    BarrierReport report,
    ModerationStatus modStatus, {
    String? duplicateOfId,
    ReportStatus? resolutionStatus,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(appControllerProvider)
          .moderate(
            reportId: report.id,
            moderationStatus: modStatus,
            note: _noteController.text,
            duplicateOfReportId: duplicateOfId,
            resolutionStatus: resolutionStatus,
          );
      if (!mounted) return;
      _noteController.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Relato atualizado: ${modStatus.label}.')),
      );
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setPriority(
    BarrierReport report,
    ReportPriority priority,
  ) async {
    try {
      await ref
          .read(appControllerProvider)
          .setReportPriority(report.id, priority);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appControllerProvider);
    final report = app.report(widget.id);
    final viewer = app.user;
    final muted = mutedTextColor(context);
    final isPrivateVisible = report?.canViewPrivateDetails(viewer) == true;
    final isAdmin = viewer?.role == UserRole.admin;

    return Scaffold(
      appBar: AppBar(title: const Text('Detalhes do relato')),
      body: report == null
          ? PageBody(
              children: [
                EmptyMessage(
                  title: 'Relato não encontrado.',
                  message: 'Ele não está disponível nesta sessão.',
                  action: 'Ver ocorrências',
                  onAction: () => context.go('/reports'),
                  icon: Icons.search_off,
                ),
              ],
            )
          : PageBody(
              children: [
                const DemoNotice(compact: true),
                const SizedBox(height: 22),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ModerationBadge(report.moderationStatus),
                    StatusBadge(report.status),
                  ],
                ),
                const SizedBox(height: 18),
                Semantics(
                  header: true,
                  child: Text(
                    report.title,
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -.8,
                      height: 1.25,
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _Info(
                          Icons.place_outlined,
                          isPrivateVisible
                              ? 'Localização (OpenStreetMap)'
                              : 'Região pública (privacidade preservada)',
                          report.displayLocation(viewer),
                        ),
                        if (isPrivateVisible &&
                            (report.exactLocationDetail?.trim().isNotEmpty ??
                                false)) ...[
                          const Divider(height: 24),
                          _Info(
                            Icons.lock_outline,
                            'Referência privada',
                            report.exactLocationDetail!,
                          ),
                        ],
                        const Divider(height: 24),
                        _Info(
                          Icons.category_outlined,
                          'Categoria',
                          report.category.label,
                        ),
                        const Divider(height: 24),
                        _Info(
                          Icons.stars_outlined,
                          'Pontuação do relato',
                          report.moderationStatus == ModerationStatus.approved
                              ? '+${report.expectedPoints} pts creditados'
                              : report.moderationStatus ==
                                    ModerationStatus.pending
                              ? '+${report.expectedPoints} pts previstos após validação'
                              : 'Sem crédito de pontos (${report.moderationStatus.label})',
                        ),
                        const Divider(height: 24),
                        _Info(
                          Icons.schedule,
                          'Registro',
                          displayDate(report.createdAt),
                        ),
                      ],
                    ),
                  ),
                ),
                const SectionTitle('O que foi percebido'),
                Text(
                  report.description,
                  style: TextStyle(fontSize: 14, color: muted, height: 1.85),
                ),
                if (report.moderationNote != null &&
                    report.moderationNote!.isNotEmpty) ...[
                  const SectionTitle('Parecer da moderação'),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        report.moderationNote!,
                        style: TextStyle(color: muted, height: 1.7),
                      ),
                    ),
                  ),
                ],
                if (isPrivateVisible &&
                    (report.photoBase64 != null ||
                        report.photoPath != null)) ...[
                  const SectionTitle('Foto privada do relato'),
                  if (report.photoBase64 != null)
                    EvidencePhoto(report.photoBase64!),
                  if (report.photoPath != null)
                    RemoteEvidencePhoto(report.photoPath!),
                ] else if (!isPrivateVisible) ...[
                  const SizedBox(height: 16),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Text(
                        'Por privacidade, fotos anexadas e localização exata ficam restritas ao autor e à moderação.',
                        style: TextStyle(
                          fontSize: 12,
                          color: muted,
                          height: 1.6,
                        ),
                      ),
                    ),
                  ),
                ],
                if (viewer?.role == UserRole.user &&
                    viewer?.id == report.authorId &&
                    report.moderationStatus == ModerationStatus.pending &&
                    report.status == ReportStatus.open &&
                    report.assignedPartnerId == null &&
                    !report.resolutionValidated) ...[
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Wrap(
                        spacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed: _busy
                                ? null
                                : () => _editPending(report),
                            icon: const Icon(Icons.edit_outlined),
                            label: const Text('Editar enquanto pendente'),
                          ),
                          TextButton.icon(
                            onPressed: _busy
                                ? null
                                : () => _deletePending(report),
                            icon: const Icon(Icons.delete_outline),
                            label: const Text('Excluir relato'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                if (isAdmin) ...[
                  const SectionTitle('Moderação e andamento (Admin)'),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          DropdownButtonFormField<ReportPriority>(
                            initialValue: report.priority,
                            decoration: const InputDecoration(
                              labelText: 'Prioridade',
                            ),
                            items: [
                              for (final p in ReportPriority.values)
                                DropdownMenuItem(
                                  value: p,
                                  child: Text(p.label),
                                ),
                            ],
                            onChanged: _busy
                                ? null
                                : (p) {
                                    if (p != null) _setPriority(report, p);
                                  },
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _noteController,
                            enabled: !_busy,
                            decoration: const InputDecoration(
                              labelText: 'Observação da moderação (opcional)',
                            ),
                            maxLines: 2,
                          ),
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              FilledButton.icon(
                                onPressed: _busy
                                    ? null
                                    : () => _moderate(
                                        report,
                                        ModerationStatus.approved,
                                      ),
                                icon: const Icon(Icons.verified_outlined),
                                label: const Text('Aprovar e creditar'),
                              ),
                              OutlinedButton.icon(
                                onPressed: _busy
                                    ? null
                                    : () => _moderate(
                                        report,
                                        ModerationStatus.rejected,
                                      ),
                                icon: const Icon(Icons.cancel_outlined),
                                label: const Text('Rejeitar'),
                              ),
                              OutlinedButton.icon(
                                onPressed: _busy
                                    ? null
                                    : () => _moderate(
                                        report,
                                        ModerationStatus.duplicate,
                                        duplicateOfId: app.reports
                                            .where((r) => r.id != report.id)
                                            .firstOrNull
                                            ?.id,
                                      ),
                                icon: const Icon(Icons.content_copy_outlined),
                                label: const Text('Marcar duplicado'),
                              ),
                            ],
                          ),
                          const Divider(height: 24),
                          const Text(
                            'Atualizar andamento da resolução',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final res in ReportStatus.values)
                                ChoiceChip(
                                  label: Text(res.label),
                                  selected: report.status == res,
                                  onSelected: _busy
                                      ? null
                                      : (_) => _moderate(
                                          report,
                                          report.moderationStatus,
                                          resolutionStatus: res,
                                        ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SectionTitle('Histórico de atualizações'),
                ...report.updates.indexed.map((entry) {
                  final (index, update) = entry;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ExcludeSemantics(
                              child: Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEEE8FF),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Icon(
                                  index == report.updates.length - 1
                                      ? Icons.check
                                      : Icons.circle_outlined,
                                  size: 15,
                                  color: Brand.purple,
                                ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    update.status.label,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 7),
                                  Text(
                                    update.note,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: muted,
                                      height: 1.7,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    displayDate(update.at),
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ],
            ),
    );
  }
}

class _Info extends StatelessWidget {
  const _Info(this.icon, this.label, this.value);
  final IconData icon;
  final String label, value;
  @override
  Widget build(BuildContext context) {
    final muted = mutedTextColor(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(child: Icon(icon, size: 20, color: Brand.purple)),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: TextStyle(fontSize: 10, color: muted)),
              const SizedBox(height: 5),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  height: 1.6,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class ReportSuccessScreen extends ConsumerWidget {
  const ReportSuccessScreen({super.key, required this.id});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appControllerProvider);
    final report = app.report(id);
    final muted = mutedTextColor(context);
    return Scaffold(
      appBar: AppBar(title: const BrandLogo(width: 150)),
      body: PageBody(
        children: [
          const SizedBox(height: 32),
          Align(
            child: ExcludeSemantics(
              child: Container(
                padding: const EdgeInsets.all(25),
                decoration: const BoxDecoration(
                  color: Color(0xFFE6F5EB),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check,
                  size: 47,
                  color: Color(0xFF1C5239),
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),
          Semantics(
            header: true,
            child: Text(
              report == null
                  ? 'Relato não encontrado.'
                  : 'Seu relato\nestá salvo.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 33,
                fontWeight: FontWeight.w700,
                letterSpacing: -1,
                height: 1.2,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            report == null
                ? 'Volte ao início para continuar.'
                : 'Ele aguarda validação da moderação. Assim que aprovado, você receberá +${report.expectedPoints} pts no seu saldo e no ranking.',
            textAlign: TextAlign.center,
            style: TextStyle(color: muted, height: 1.8),
          ),
          const SizedBox(height: 24),
          if (report != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ModerationBadge(report.moderationStatus),
                        StatusBadge(report.status),
                      ],
                    ),
                    const SizedBox(height: 13),
                    Text(
                      report.title,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      report.displayLocation(app.user),
                      style: TextStyle(fontSize: 12, color: muted),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Pontos previstos após validação: +${report.expectedPoints} pts',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Brand.purple,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () => context.go('/reports/$id'),
            child: const Text('Ver meu relato'),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () => context.go('/home'),
            child: const Text('Voltar ao início'),
          ),
          const SizedBox(height: 24),
          const DemoNotice(),
        ],
      ),
    );
  }
}
