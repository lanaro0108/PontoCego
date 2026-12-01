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
  final _codeController = TextEditingController();
  final _offerTitle = TextEditingController();
  final _offerDesc = TextEditingController();
  final _offerCost = TextEditingController(text: '40');
  final _offerStock = TextEditingController(text: '5');
  final _offerTerms = TextEditingController(
    text: 'Uso presencial único mediante validação de código.',
  );
  final _offerA11y = TextEditingController(
    text: 'Entrada em nível e atendimento prioritário.',
  );
  bool _busy = false;
  String? _validationMessage;

  @override
  void dispose() {
    _codeController.dispose();
    _offerTitle.dispose();
    _offerDesc.dispose();
    _offerCost.dispose();
    _offerStock.dispose();
    _offerTerms.dispose();
    _offerA11y.dispose();
    super.dispose();
  }

  Future<void> _validateCode() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _validationMessage = null;
    });
    try {
      final redeemed = await ref
          .read(appControllerProvider)
          .validateCode(_codeController.text);
      if (!mounted) return;
      _codeController.clear();
      setState(
        () => _validationMessage =
            'Código ${redeemed.code} validado com sucesso (${redeemed.offerTitle}).',
      );
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _createOffer() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ref.read(appControllerProvider).saveOffer(
        title: _offerTitle.text,
        description: _offerDesc.text,
        pointsCost: int.tryParse(_offerCost.text.trim()) ?? 0,
        stockTotal: int.tryParse(_offerStock.text.trim()) ?? 0,
        validUntil: DateTime.now().toUtc().add(const Duration(days: 45)),
        usageTerms: _offerTerms.text,
        accessibilityInfo: _offerA11y.text,
      );
      if (!mounted) return;
      _offerTitle.clear();
      _offerDesc.clear();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Oferta publicada!')));
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appControllerProvider);
    final partner = app.myPartner;
    final muted = mutedTextColor(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Empresa parceira')),
      body: PageBody(
        children: [
          const DemoNotice(compact: true),
          const SizedBox(height: 16),
          if (partner == null)
            const EmptyMessage(
              title: 'Nenhuma empresa vinculada.',
              message:
                  'O cadastro inicial de empresa parceira é feito pelo portal Web. Depois de aprovado, você também gerencia ofertas e valida códigos por aqui.',
              icon: Icons.storefront_outlined,
            )
          else ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      partner.companyName,
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${partner.publicRegionLabel} · Status: ${partner.approvalStatus.label}',
                      style: TextStyle(color: muted),
                    ),
                    if (partner.reviewNote != null &&
                        partner.reviewNote!.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Retorno da análise: ${partner.reviewNote!}',
                        style: TextStyle(color: muted, fontSize: 12),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (partner.approvalStatus == PartnerApprovalStatus.approved) ...[
              const SectionTitle('Validar código de resgate'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: _codeController,
                        textCapitalization: TextCapitalization.characters,
                        decoration: const InputDecoration(
                          labelText: 'Código do comprovante',
                          hintText: 'Ex.: PC-AB12CD',
                        ),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: _busy ? null : _validateCode,
                        icon: const Icon(Icons.qr_code_scanner),
                        label: const Text('Validar código uma única vez'),
                      ),
                      if (_validationMessage != null) ...[
                        const SizedBox(height: 12),
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            _validationMessage!,
                            style: const TextStyle(
                              color: Color(0xFF1C5239),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SectionTitle('Nova oferta resgatável'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: _offerTitle,
                        decoration: const InputDecoration(
                          labelText: 'Título do serviço *',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _offerDesc,
                        decoration: const InputDecoration(
                          labelText: 'Descrição *',
                        ),
                        maxLines: 2,
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          SizedBox(
                            width: 140,
                            child: TextField(
                              controller: _offerCost,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Custo (pts)',
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 140,
                            child: TextField(
                              controller: _offerStock,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Disponibilidade',
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _offerTerms,
                        decoration: const InputDecoration(
                          labelText: 'Condições de uso *',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _offerA11y,
                        decoration: const InputDecoration(
                          labelText: 'Acessibilidade do atendimento *',
                        ),
                      ),
                      const SizedBox(height: 14),
                      FilledButton(
                        onPressed: _busy ? null : _createOffer,
                        child: const Text('Publicar oferta'),
                      ),
                    ],
                  ),
                ),
              ),
              const SectionTitle('Minhas ofertas'),
              for (final o in app.myPartnerOffers)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Card(
                    child: ListTile(
                      title: Text(
                        o.title,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        '${o.pointsCost} pts · Estoque: ${o.stockRemaining}/${o.stockTotal}',
                        style: TextStyle(color: muted),
                      ),
                    ),
                  ),
                ),
            ],
          ],
        ],
      ),
    );
  }
}
