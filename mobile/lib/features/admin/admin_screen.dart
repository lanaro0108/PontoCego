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
  final _resolutionPointsController = TextEditingController();
  final Map<String, String> _assignmentSelections = {};
  final Map<String, ReportPriority> _prioritySelections = {};
  final _rewardTitle = TextEditingController();
  final _rewardDescription = TextEditingController();
  final _rewardCost = TextEditingController(text: '50');
  final _rewardStock = TextEditingController(text: '5');
  final _rewardTerms = TextEditingController(
    text: 'Resgate individual, sujeito à validade informada.',
  );
  final _rewardAccessibility = TextEditingController(
    text: 'Informe os recursos de acessibilidade disponíveis.',
  );
  String? _rewardPartnerId, _editingRewardId;
  RewardAudience _rewardAudience = RewardAudience.community;
  bool _rewardActive = true;
  bool _busy = false;

  @override
  void dispose() {
    _pointsController.dispose();
    _resolutionPointsController.dispose();
    _rewardTitle.dispose();
    _rewardDescription.dispose();
    _rewardCost.dispose();
    _rewardStock.dispose();
    _rewardTerms.dispose();
    _rewardAccessibility.dispose();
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
        SnackBar(
          content: Text('Pontuação por relato atualizada para $pts pts.'),
        ),
      );
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveResolutionPoints() async {
    final points = int.tryParse(_resolutionPointsController.text.trim());
    if (points == null || points <= 0) {
      showError(context, const AppFailure('Informe uma pontuação válida.'));
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(appControllerProvider).setPointsPerResolution(points);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Pontuação por conclusão validada atualizada para $points pts.',
          ),
        ),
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
      if (decision != PartnerApprovalStatus.approved) {
        _assignmentSelections.removeWhere((_, id) => id == partner.id);
        if (_rewardPartnerId == partner.id) _rewardPartnerId = null;
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${partner.companyName}: ${decision.label}.')),
      );
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _assign(BarrierReport report, String partnerId) async {
    setState(() => _busy = true);
    try {
      await ref.read(appControllerProvider).assignReport(report.id, partnerId);
      _assignmentSelections.remove(report.id);
      _prioritySelections.remove(report.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Relato encaminhado para a empresa.')),
        );
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _assignmentCard(
    BarrierReport report,
    List<PartnerCompany> approvedPartners,
  ) {
    final approvedPartnerIds = approvedPartners
        .map((partner) => partner.id)
        .toSet();
    final selected = _assignmentSelections[report.id];
    final selectedPartnerId = approvedPartnerIds.contains(selected)
        ? selected
        : approvedPartnerIds.contains(report.assignedPartnerId)
        ? report.assignedPartnerId
        : null;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              report.title,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            if (report.assignedPartnerId != null &&
                !approvedPartnerIds.contains(report.assignedPartnerId)) ...[
              const SizedBox(height: 8),
              const Text(
                'A empresa anteriormente responsável não está mais aprovada. Selecione outra para encaminhar o relato.',
              ),
            ],
            const SizedBox(height: 12),
            DropdownButtonFormField<ReportPriority>(
              initialValue: _prioritySelections[report.id] ?? report.priority,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Prioridade'),
              items: [
                for (final priority in ReportPriority.values)
                  DropdownMenuItem(
                    value: priority,
                    child: Text(priority.label),
                  ),
              ],
              onChanged: _busy
                  ? null
                  : (priority) {
                      if (priority != null) {
                        _setPriority(report, priority);
                      }
                    },
            ),
            const SizedBox(height: 12),
            if (approvedPartners.isEmpty)
              const Text(
                'Não há empresas aprovadas disponíveis para encaminhar relatos.',
              )
            else
              DropdownButtonFormField<String>(
                key: ValueKey<String>(
                  'assignment-${report.id}-${approvedPartnerIds.join(',')}-$selectedPartnerId',
                ),
                initialValue: selectedPartnerId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Empresa responsável',
                ),
                items: [
                  for (final partner in approvedPartners)
                    DropdownMenuItem(
                      value: partner.id,
                      child: Text(
                        partner.companyName,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: _busy
                    ? null
                    : (value) => setState(() {
                        if (value == null) {
                          _assignmentSelections.remove(report.id);
                        } else {
                          _assignmentSelections[report.id] = value;
                        }
                      }),
              ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _busy || selectedPartnerId == null
                  ? null
                  : () => _assign(report, selectedPartnerId),
              child: const Text('Encaminhar'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _setPriority(
    BarrierReport report,
    ReportPriority priority,
  ) async {
    setState(() => _prioritySelections[report.id] = priority);
    try {
      await ref
          .read(appControllerProvider)
          .setReportPriority(report.id, priority);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _validateResolution(BarrierReport report) async {
    setState(() => _busy = true);
    try {
      final credited = await ref
          .read(appControllerProvider)
          .validateResolution(report.id);
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              credited
                  ? 'Conclusão validada e pontos creditados à empresa.'
                  : 'Conclusão validada; o crédito já existia.',
            ),
          ),
        );
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveReward(String partnerId) async {
    setState(() => _busy = true);
    try {
      await ref
          .read(appControllerProvider)
          .saveOrganizationReward(
            offerId: _editingRewardId,
            partnerId: partnerId,
            audience: _rewardAudience,
            title: _rewardTitle.text,
            description: _rewardDescription.text,
            pointsCost: int.tryParse(_rewardCost.text) ?? 0,
            stockTotal: int.tryParse(_rewardStock.text) ?? 0,
            validUntil: DateTime.now().toUtc().add(const Duration(days: 60)),
            usageTerms: _rewardTerms.text,
            accessibilityInfo: _rewardAccessibility.text,
            isActive: _rewardActive,
          );
      _editingRewardId = null;
      _rewardTitle.clear();
      _rewardDescription.clear();
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Recompensa salva.')));
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleReward(PartnerOffer reward) async {
    setState(() => _busy = true);
    try {
      await ref
          .read(appControllerProvider)
          .saveOrganizationReward(
            offerId: reward.id,
            partnerId: reward.partnerId,
            audience: reward.audience,
            title: reward.title,
            description: reward.description,
            pointsCost: reward.pointsCost,
            stockTotal: reward.stockTotal,
            validUntil: reward.validUntil,
            usageTerms: reward.usageTerms,
            accessibilityInfo: reward.accessibilityInfo,
            isActive: !reward.isActive,
          );
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _removeReward(PartnerOffer reward) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Desativar recompensa?'),
        content: const Text('O histórico de resgates será preservado.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Desativar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await ref.read(appControllerProvider).deleteOrganizationReward(reward.id);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Widget _managementPanel({
    required String title,
    required String subtitle,
    required Widget child,
    bool initiallyExpanded = false,
  }) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    clipBehavior: Clip.antiAlias,
    child: ExpansionTile(
      key: ValueKey<String>(title),
      initiallyExpanded: initiallyExpanded,
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(subtitle),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      children: [child],
    ),
  );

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
              message:
                  'Somente moderadores e administradores acessam esta tela.',
              icon: Icons.lock_outline,
            ),
          ],
        ),
      );
    }
    final muted = mutedTextColor(context);
    final approvedPartners = app.adminPartners
        .where(
          (partner) => partner.approvalStatus == PartnerApprovalStatus.approved,
        )
        .toList();
    final approvedPartnerIds = approvedPartners
        .map((partner) => partner.id)
        .toSet();
    final pendingReports = app.reports
        .where((r) => r.moderationStatus == ModerationStatus.pending)
        .toList();
    final assignmentQueue = app.reports
        .where(
          (r) =>
              r.moderationStatus == ModerationStatus.approved &&
              r.status != ReportStatus.resolved &&
              (r.assignedPartnerId == null ||
                  !approvedPartnerIds.contains(r.assignedPartnerId)),
        )
        .toList();
    final validationQueue = app.reports
        .where(
          (r) =>
              r.status == ReportStatus.resolved &&
              r.assignedPartnerId != null &&
              !r.resolutionValidated,
        )
        .toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Moderação e gestão')),
      body: PageBody(
        children: [
          const DemoNotice(compact: true),
          const SectionTitle('Gestão da organização'),
          _managementPanel(
            title: 'Pontuação da comunidade',
            subtitle:
                '${app.wallet.pointsPerApprovedReport} pts por relato aprovado',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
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
          _managementPanel(
            title: 'Relatos aguardando validação',
            subtitle: '${pendingReports.length} pendentes',
            initiallyExpanded: pendingReports.isNotEmpty,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (pendingReports.isEmpty)
                  const Text('Nenhum relato pendente no momento.')
                else
                  for (final r in pendingReports)
                    Card(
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
              ],
            ),
          ),
          _managementPanel(
            title: 'Pontuação das empresas',
            subtitle:
                '${app.wallet.pointsPerResolvedReport} pts por conclusão validada',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _resolutionPointsController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Nova pontuação por resolução',
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _busy ? null : _saveResolutionPoints,
                  child: const Text('Salvar pontuação'),
                ),
              ],
            ),
          ),
          _managementPanel(
            title: 'Encaminhar para empresa',
            subtitle: '${assignmentQueue.length} relatos aguardando destino',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (assignmentQueue.isEmpty)
                  const Text(
                    'Nenhum relato aprovado aguardando encaminhamento.',
                  )
                else
                  for (final report in assignmentQueue)
                    _assignmentCard(report, approvedPartners),
              ],
            ),
          ),
          _managementPanel(
            title: 'Conclusões para validar',
            subtitle: '${validationQueue.length} aguardando conferência',
            initiallyExpanded: validationQueue.isNotEmpty,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (validationQueue.isEmpty)
                  const Text('Nenhuma conclusão pendente para validar.')
                else
                  for (final report in validationQueue)
                    Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              report.title,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'A empresa informou que concluiu a barreira.',
                            ),
                            const SizedBox(height: 12),
                            Align(
                              alignment: Alignment.centerRight,
                              child: FilledButton(
                                onPressed: _busy
                                    ? null
                                    : () => _validateResolution(report),
                                child: const Text('Validar'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
              ],
            ),
          ),
          _managementPanel(
            title: 'Recompensas por categoria',
            subtitle: '${app.adminRewards.length} cadastradas',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (approvedPartners.isEmpty)
                  const Text(
                    'Aprove uma empresa para associar recompensas à organização.',
                  )
                else
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextField(
                            controller: _rewardTitle,
                            decoration: const InputDecoration(
                              labelText: 'Nome da recompensa',
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _rewardDescription,
                            decoration: const InputDecoration(
                              labelText: 'Descrição',
                            ),
                            maxLines: 2,
                          ),
                          const SizedBox(height: 12),
                          DropdownButtonFormField<RewardAudience>(
                            initialValue: _rewardAudience,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Categoria',
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: RewardAudience.community,
                                child: Text('Comunidade'),
                              ),
                              DropdownMenuItem(
                                value: RewardAudience.partner,
                                child: Text('Empresas'),
                              ),
                            ],
                            onChanged: (v) => setState(
                              () => _rewardAudience =
                                  v ?? RewardAudience.community,
                            ),
                          ),
                          const SizedBox(height: 12),
                          DropdownButtonFormField<String>(
                            key: ValueKey<String>(
                              'reward-${approvedPartners.map((partner) => partner.id).join(',')}-${approvedPartners.any((partner) => partner.id == _rewardPartnerId) ? _rewardPartnerId : approvedPartners.first.id}',
                            ),
                            initialValue:
                                approvedPartners.any(
                                  (partner) => partner.id == _rewardPartnerId,
                                )
                                ? _rewardPartnerId
                                : approvedPartners.first.id,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Empresa responsável',
                            ),
                            items: [
                              for (final p in approvedPartners)
                                DropdownMenuItem(
                                  value: p.id,
                                  child: Text(
                                    p.companyName,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: (v) => setState(
                              () => _rewardPartnerId =
                                  v ?? approvedPartners.first.id,
                            ),
                          ),
                          const SizedBox(height: 12),
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final width = constraints.maxWidth >= 380
                                  ? (constraints.maxWidth - 12) / 2
                                  : constraints.maxWidth;
                              return Wrap(
                                spacing: 12,
                                runSpacing: 12,
                                children: [
                                  SizedBox(
                                    width: width,
                                    child: TextField(
                                      controller: _rewardCost,
                                      keyboardType: TextInputType.number,
                                      decoration: const InputDecoration(
                                        labelText: 'Pontos',
                                      ),
                                    ),
                                  ),
                                  SizedBox(
                                    width: width,
                                    child: TextField(
                                      controller: _rewardStock,
                                      keyboardType: TextInputType.number,
                                      decoration: const InputDecoration(
                                        labelText: 'Estoque',
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _rewardTerms,
                            decoration: const InputDecoration(
                              labelText: 'Condições de resgate',
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _rewardAccessibility,
                            decoration: const InputDecoration(
                              labelText: 'Acessibilidade',
                            ),
                          ),
                          const SizedBox(height: 14),
                          FilledButton(
                            onPressed: _busy
                                ? null
                                : () => _saveReward(
                                    approvedPartners.any(
                                          (partner) =>
                                              partner.id == _rewardPartnerId,
                                        )
                                        ? _rewardPartnerId!
                                        : approvedPartners.first.id,
                                  ),
                            child: Text(
                              _editingRewardId == null
                                  ? 'Cadastrar recompensa'
                                  : 'Salvar edição',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                for (final reward in app.adminRewards)
                  Card(
                    child: ListTile(
                      title: Text(reward.title),
                      subtitle: Text(
                        '${reward.audience == RewardAudience.community ? 'Comunidade' : 'Empresas'} · ${reward.pointsCost} pts · ${reward.isActive ? 'Ativa' : 'Inativa'}',
                      ),
                      trailing: PopupMenuButton<String>(
                        onSelected: (action) {
                          if (action == 'toggle') _toggleReward(reward);
                          if (action == 'delete') _removeReward(reward);
                          if (action == 'edit') {
                            setState(() {
                              _editingRewardId = reward.id;
                              _rewardPartnerId = reward.partnerId;
                              _rewardAudience = reward.audience;
                              _rewardTitle.text = reward.title;
                              _rewardDescription.text = reward.description;
                              _rewardCost.text = '${reward.pointsCost}';
                              _rewardStock.text = '${reward.stockTotal}';
                              _rewardTerms.text = reward.usageTerms;
                              _rewardAccessibility.text =
                                  reward.accessibilityInfo;
                              _rewardActive = reward.isActive;
                            });
                          }
                        },
                        itemBuilder: (context) => [
                          const PopupMenuItem(
                            value: 'edit',
                            child: Text('Editar'),
                          ),
                          PopupMenuItem(
                            value: 'toggle',
                            child: Text(
                              reward.isActive ? 'Desativar' : 'Ativar',
                            ),
                          ),
                          const PopupMenuItem(
                            value: 'delete',
                            child: Text('Excluir'),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          _managementPanel(
            title: 'Todos os resgates',
            subtitle: '${app.adminRedemptions.length} registros',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (app.adminRedemptions.isEmpty)
                  const Text('Nenhum resgate registrado.')
                else
                  for (final redemption in app.adminRedemptions)
                    Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              redemption.offerTitle,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${redemption.companyName} · ${redemption.pointsSpent} pts · ${redemption.status.label}',
                            ),
                            const SizedBox(height: 4),
                            Text('Código: ${redemption.code}'),
                          ],
                        ),
                      ),
                    ),
              ],
            ),
          ),
          _managementPanel(
            title: 'Empresas e solicitações',
            subtitle:
                '${app.adminPartners.where((p) => p.approvalStatus == PartnerApprovalStatus.pending).length} pendentes · ${app.adminPartners.length} empresas',
            initiallyExpanded: app.adminPartners.any(
              (p) => p.approvalStatus == PartnerApprovalStatus.pending,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (app.adminPartners.isEmpty)
                  const Text('Nenhuma empresa cadastrada.')
                else
                  for (final p in app.adminPartners)
                    Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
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
                              '${p.city} · Responsável: ${p.responsibleName}',
                              style: TextStyle(color: muted, fontSize: 12),
                            ),
                            const SizedBox(height: 4),
                            Text('Status: ${p.approvalStatus.label}'),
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
              ],
            ),
          ),
        ],
      ),
    );
  }
}
