import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../../app/app_controller.dart';
import '../../app/theme/app_theme.dart';
import '../../core/data/models.dart';
import '../../core/network/supabase_config.dart';
import '../../core/widgets/shared.dart';

class NewReportScreen extends ConsumerStatefulWidget {
  const NewReportScreen({super.key, this.editingReport});
  final BarrierReport? editingReport;

  @override
  ConsumerState<NewReportScreen> createState() => _NewReportScreenState();
}

class _NewReportScreenState extends ConsumerState<NewReportScreen> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController(),
      _description = TextEditingController(),
      _exactDetail = TextEditingController();
  Category? _category;
  Location? _location;
  String? _photo, _error;
  bool _busy = false, _photoBusy = false, _removePhoto = false;

  @override
  void initState() {
    super.initState();
    final report = widget.editingReport;
    if (report != null) {
      _title.text = report.title;
      _description.text = report.description;
      _exactDetail.text = report.exactLocationDetail ?? '';
      _category = report.category;
      _location = report.location;
      _photo = report.photoBase64;
    }
    _recoverPhoto();
  }

  Future<void> _recoverPhoto() async {
    final photo = await ref.read(photoServiceProvider).recover();
    if (mounted && photo != null && _photo == null) {
      setState(() => _photo = photo);
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _exactDetail.dispose();
    super.dispose();
  }

  Future<void> _choosePhoto(ImageSource source) async {
    setState(() => _photoBusy = true);
    try {
      final image = await ref.read(photoServiceProvider).choose(source);
      if (mounted && image != null) {
        setState(() {
          _photo = image;
          _removePhoto = false;
        });
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _photoBusy = false);
    }
  }

  Future<void> _submit() async {
    if (_busy || _photoBusy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final expectedPoints = ref
        .read(appControllerProvider)
        .wallet
        .pointsPerApprovedReport;
    final editing = widget.editingReport != null;
    final muted = mutedTextColor(context);
    final confirm = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 6, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: const Text(
                  'Confira seu relato',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -.6,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                _title.text.trim(),
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                '${_category!.label} · ${_location!.label}',
                style: TextStyle(color: muted, height: 1.6),
              ),
              if (_exactDetail.text.trim().isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  'Referência privada: ${_exactDetail.text.trim()}',
                  style: TextStyle(color: muted, fontSize: 12),
                ),
              ],
              const SizedBox(height: 14),
              Text(
                _description.text.trim(),
                style: const TextStyle(height: 1.7),
              ),
              if (_photo != null) ...[
                const SizedBox(height: 18),
                EvidencePhoto(_photo!),
              ],
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFEEE8FF),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  editing
                      ? 'O relato continua aguardando a verificação da moderação.'
                      : 'Aguarda validação: após aprovado pela moderação, este relato soma +$expectedPoints pts no seu saldo e no ranking.',
                  style: const TextStyle(
                    color: Color(0xFF3E2472),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    height: 1.5,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'Proteja a privacidade: evite fotografar pessoas, documentos ou dados pessoais. A foto e a localização exata ficam restritas a você e à moderação.',
                    style: TextStyle(color: muted, height: 1.7, fontSize: 13),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const DemoNotice(compact: true),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: () => context.pop(true),
                child: Text(
                  editing
                      ? 'Salvar alterações'
                      : supabaseConfigured
                      ? 'Enviar relato'
                      : 'Confirmar registro local',
                ),
              ),
              TextButton(
                onPressed: () => context.pop(false),
                child: const Text('Voltar para editar'),
              ),
            ],
          ),
        ),
      ),
    );
    if (confirm != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final input = NewReport(
        title: _title.text,
        description: _description.text,
        category: _category!,
        locationId: _location!.id,
        location: _location,
        exactLocationDetail: _exactDetail.text,
        photoBase64: _photo,
      );
      if (editing) {
        await ref
            .read(appControllerProvider)
            .updateOwnPendingReport(
              widget.editingReport!.id,
              input,
              removePhoto: _removePhoto,
            );
        if (mounted) context.pop();
      } else {
        final report = await ref.read(appControllerProvider).create(input);
        if (mounted) context.go('/reports/${report.id}/success');
      }
    } catch (e) {
      if (mounted) setState(() => _error = errorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final expectedPoints = ref
        .watch(appControllerProvider)
        .wallet
        .pointsPerApprovedReport;
    final editing = widget.editingReport != null;
    final muted = mutedTextColor(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(editing ? 'Editar relato' : 'Registrar barreira'),
      ),
      body: PageBody(
        children: [
          Semantics(
            header: true,
            child: const Text(
              'O primeiro passo é tornar visível.',
              style: TextStyle(
                fontSize: 25,
                fontWeight: FontWeight.w700,
                letterSpacing: -.8,
                height: 1.3,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            editing
                ? 'Você pode alterar todas as informações enquanto a moderação ainda não verificou o relato.'
                : 'Conte o que você percebeu. Ao enviar, seu relato aguarda validação e pode render +$expectedPoints pts após aprovação.',
            style: TextStyle(color: muted, height: 1.7),
          ),
          if (!editing) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFEEE8FF),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  const ExcludeSemantics(
                    child: Icon(Icons.stars_outlined, color: Brand.purple),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Pontuação prevista por relato aprovado: +$expectedPoints pontos.',
                      style: const TextStyle(
                        color: Color(0xFF3E2472),
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 22),
          if (_error != null) ErrorNotice(_error!),
          Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _title,
                  enabled: !_busy,
                  decoration: const InputDecoration(
                    labelText: 'Título da ocorrência *',
                    hintText: 'Ex.: desnível na calçada da praça',
                  ),
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.next,
                  maxLength: 100,
                  validator: (v) => requiredText(v, min: 5, max: 100),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<Category>(
                  initialValue: _category,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Categoria *'),
                  items: [
                    for (final category in Category.values)
                      DropdownMenuItem(
                        value: category,
                        child: Text(category.label),
                      ),
                  ],
                  onChanged: _busy
                      ? null
                      : (v) => setState(() => _category = v),
                  validator: (v) =>
                      v == null ? 'Selecione uma categoria.' : null,
                ),
                const SizedBox(height: 20),
                FormField<Location>(
                  initialValue: _location,
                  validator: (_) =>
                      _location == null ? 'Selecione um local no mapa.' : null,
                  builder: (field) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: Brand.navy,
                          alignment: Alignment.centerLeft,
                          side: BorderSide(
                            color: field.hasError
                                ? Theme.of(context).colorScheme.error
                                : Theme.of(context).colorScheme.outline,
                          ),
                        ),
                        onPressed: _busy
                            ? null
                            : () async {
                                final selected = await context.push<Location>(
                                  '/locations${_location == null ? '' : '?selected=${_location!.id}'}',
                                );
                                if (selected != null && mounted) {
                                  setState(() => _location = selected);
                                  field.didChange(selected);
                                }
                              },
                        icon: const Icon(
                          Icons.place_outlined,
                          color: Brand.purple,
                        ),
                        label: Text(
                          _location?.label ?? 'Selecionar localização *',
                          style: const TextStyle(fontSize: 14),
                        ),
                      ),
                      if (field.hasError)
                        Padding(
                          padding: const EdgeInsets.only(top: 8, left: 16),
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              field.errorText!,
                              style: TextStyle(
                                fontSize: 12,
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _exactDetail,
                  enabled: !_busy,
                  decoration: const InputDecoration(
                    labelText: 'Ponto de referência privado (opcional)',
                    hintText:
                        'Ex.: em frente ao número 120. Visível só à moderação.',
                  ),
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.next,
                  maxLength: 140,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _description,
                  enabled: !_busy,
                  decoration: const InputDecoration(
                    labelText: 'Descrição *',
                    hintText:
                        'Onde está a barreira? Como ela dificulta o uso do espaço?',
                    alignLabelWithHint: true,
                  ),
                  minLines: 4,
                  maxLines: 8,
                  maxLength: 2000,
                  textCapitalization: TextCapitalization.sentences,
                  keyboardType: TextInputType.multiline,
                  validator: (v) => requiredText(v, min: 15, max: 2000),
                ),
                const SizedBox(height: 18),
                Semantics(
                  header: true,
                  child: const Text(
                    'Uma foto ajuda a contextualizar',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Opcional · até 1 MB. A foto é privada para você e a moderação. Evite incluir pessoas ou dados pessoais.',
                  style: TextStyle(fontSize: 12, color: muted, height: 1.7),
                ),
                const SizedBox(height: 14),
                if (_photo != null)
                  EvidencePhoto(
                    _photo!,
                    onRemove: _busy || _photoBusy
                        ? null
                        : () => setState(() {
                            _photo = null;
                            _removePhoto =
                                widget.editingReport?.photoBase64 != null ||
                                widget.editingReport?.photoPath != null;
                          }),
                  ),
                if (_photo == null &&
                    !_removePhoto &&
                    widget.editingReport?.photoPath != null)
                  RemoteEvidencePhoto(widget.editingReport!.photoPath!),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _busy || _photoBusy
                          ? null
                          : () => _choosePhoto(ImageSource.camera),
                      icon: const Icon(Icons.photo_camera_outlined, size: 19),
                      label: const Text('Câmera'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _busy || _photoBusy
                          ? null
                          : () => _choosePhoto(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library_outlined, size: 19),
                      label: const Text('Galeria'),
                    ),
                  ],
                ),
                if (_photoBusy)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Semantics(
                      liveRegion: true,
                      child: const Text('Preparando imagem…'),
                    ),
                  ),
                const SizedBox(height: 28),
                FilledButton.icon(
                  onPressed: _busy || _photoBusy ? null : _submit,
                  icon: Icon(
                    _busy ? Icons.hourglass_top : Icons.arrow_forward,
                    size: 19,
                  ),
                  label: Text(
                    _busy
                        ? supabaseConfigured
                              ? 'Enviando relato…'
                              : 'Salvando no dispositivo…'
                        : editing
                        ? 'Revisar alterações'
                        : 'Revisar relato',
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  supabaseConfigured
                      ? 'Localidades usam OpenStreetMap. O relato aguarda validação para pontuar.'
                      : 'O registro será salvo localmente como demonstração. Nenhum envio ao servidor foi realizado.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11, color: muted, height: 1.8),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
