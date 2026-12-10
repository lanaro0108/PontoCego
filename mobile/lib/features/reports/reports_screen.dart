import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../app/app_controller.dart';
import '../../app/theme/app_theme.dart';
import '../../core/data/models.dart';
import '../../core/widgets/shared.dart';

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key, this.mine = false});
  final bool mine;
  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  final _search = TextEditingController();
  ReportStatus? _status;
  ModerationStatus? _moderationStatus;
  Category? _category;
  String? _location;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _clear() {
    setState(() {
      _search.clear();
      _status = null;
      _moderationStatus = null;
      _category = null;
      _location = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appControllerProvider);
    if (app.user == null) return const SizedBox.shrink();
    final canCreate =
        app.user!.role == UserRole.user && !app.isPartnerApplicationPending;
    final showMine = widget.mine && canCreate;
    final results = ReportFilter(
      query: _search.text,
      status: _status,
      moderationStatus: _moderationStatus,
      category: _category,
      locationId: _location,
      authorId: showMine ? app.user!.id : null,
    ).apply(app.reports, viewer: app.user);
    final filtered =
        _search.text.isNotEmpty ||
        _status != null ||
        _moderationStatus != null ||
        _category != null ||
        _location != null;
    final muted = mutedTextColor(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(showMine ? 'Meus relatos' : 'Ocorrências'),
        actions: [
          if (canCreate)
            IconButton(
              tooltip: 'Registrar barreira',
              onPressed: () => context.push('/new'),
              icon: const Icon(Icons.add),
            ),
        ],
      ),
      body: PageBody(
        children: [
          Text(
            showMine
                ? 'Acompanhe a validação e os pontos de cada contribuição.'
                : 'Ocorrências comunitárias com privacidade preservada.',
            style: TextStyle(color: muted, height: 1.7),
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Buscar por título ou região',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Limpar busca',
                      onPressed: () {
                        _search.clear();
                        setState(() {});
                      },
                      icon: const Icon(Icons.close),
                    ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Andamento da barreira',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: muted,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final status in ReportStatus.values)
                FilterChip(
                  label: Text(status.label),
                  selected: _status == status,
                  onSelected: (selected) =>
                      setState(() => _status = selected ? status : null),
                ),
            ],
          ),
          if (showMine || app.user!.role == UserRole.admin) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<ModerationStatus>(
              initialValue: _moderationStatus,
              key: ValueKey(_moderationStatus),
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Validação (moderação)',
              ),
              items: [
                const DropdownMenuItem<ModerationStatus>(
                  value: null,
                  child: Text('Todas as validações'),
                ),
                for (final mod in ModerationStatus.values)
                  DropdownMenuItem(value: mod, child: Text(mod.label)),
              ],
              onChanged: (v) => setState(() => _moderationStatus = v),
            ),
          ],
          const SizedBox(height: 14),
          DropdownButtonFormField<Category>(
            initialValue: _category,
            key: ValueKey(_category),
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Categoria'),
            items: [
              const DropdownMenuItem<Category>(
                value: null,
                child: Text('Todas as categorias'),
              ),
              for (final category in Category.values)
                DropdownMenuItem(value: category, child: Text(category.label)),
            ],
            onChanged: (v) => setState(() => _category = v),
          ),
          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
            initialValue: _location,
            key: ValueKey(_location),
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Localidade'),
            items: [
              const DropdownMenuItem<String>(
                value: null,
                child: Text('Todas as localidades'),
              ),
              for (final location in app.locations)
                DropdownMenuItem(
                  value: location.id,
                  child: Text(
                    location.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (v) => setState(() => _location = v),
          ),
          const SizedBox(height: 18),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            children: [
              Semantics(
                liveRegion: true,
                child: Text(
                  '${results.length} ${results.length == 1 ? 'relato encontrado' : 'relatos encontrados'}',
                  style: TextStyle(color: muted, fontSize: 12),
                ),
              ),
              if (filtered)
                TextButton(
                  onPressed: _clear,
                  child: const Text('Limpar filtros'),
                ),
            ],
          ),
          const SizedBox(height: 14),
          if (results.isEmpty)
            EmptyMessage(
              title: filtered
                  ? 'Nenhum relato com esses filtros.'
                  : showMine
                  ? 'Seu primeiro olhar pode mudar algo.'
                  : 'Ainda não há relatos.',
              message: filtered
                  ? 'Tente buscar outro termo ou remova os filtros.'
                  : canCreate
                  ? 'Registre uma barreira para iniciar seu acompanhamento.'
                  : 'As ocorrências aprovadas aparecerão aqui.',
              action: filtered
                  ? 'Limpar filtros'
                  : canCreate
                  ? 'Registrar barreira'
                  : null,
              onAction: filtered
                  ? _clear
                  : canCreate
                  ? () => context.push('/new')
                  : null,
            )
          else
            ...results.map((r) => ReportCard(r, viewer: app.user)),
          const SizedBox(height: 14),
          const DemoNotice(compact: true),
        ],
      ),
    );
  }
}
