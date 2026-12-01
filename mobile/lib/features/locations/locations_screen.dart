import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../app/app_controller.dart';
import '../../app/theme/app_theme.dart';
import '../../core/data/models.dart';
import '../../core/widgets/shared.dart';

class LocationsScreen extends ConsumerStatefulWidget {
  const LocationsScreen({super.key, this.selected});
  final String? selected;
  @override
  ConsumerState<LocationsScreen> createState() => _LocationsScreenState();
}

class _LocationsScreenState extends ConsumerState<LocationsScreen> {
  final _controller = TextEditingController();
  Timer? _debounce;
  List<Location>? _osmResults;
  bool _searching = false;
  String? _statusMessage;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _osmResults = null;
        _searching = false;
        _statusMessage = null;
      });
      return;
    }
    if (trimmed.length < 3) {
      setState(() {
        _osmResults = null;
        _searching = false;
        _statusMessage = 'Digite ao menos 3 caracteres para buscar no OpenStreetMap.';
      });
      return;
    }
    setState(() {
      _searching = true;
      _statusMessage = 'Buscando endereços no OpenStreetMap…';
    });
    _debounce = Timer(const Duration(milliseconds: 450), () async {
      final fallback = ref.read(appControllerProvider).locations;
      final res = await ref
          .read(osmServiceProvider)
          .search(trimmed, fallbackLocations: fallback);
      if (!mounted) return;
      setState(() {
        _searching = false;
        _osmResults = res.locations;
        _statusMessage = res.fallbackReason ??
            (res.fromLiveApi
                ? '${res.locations.length} local(is) encontrados via OpenStreetMap.'
                : '${res.locations.length} referência(s) locais encontradas.');
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appControllerProvider);
    final baseLocations = app.locations.isEmpty ? demoLocations : app.locations;
    final needle = normalize(_controller.text.trim());
    final locations = _osmResults ??
        baseLocations
            .where(
              (l) =>
                  needle.isEmpty ||
                  normalize(
                    '${l.label} ${l.city ?? ''} ${l.neighborhood ?? ''}',
                  ).contains(needle),
            )
            .toList();
    final muted = mutedTextColor(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Selecionar local')),
      body: PageBody(
        children: [
          Semantics(
            header: true,
            child: Text(
              app.user?.organizationName ?? demoOrganizationName,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Busque uma praça, avenida, estação ou ponto público pela API do OpenStreetMap. A localização exata detalhada fica restrita à moderação.',
            style: TextStyle(color: muted, height: 1.7),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _controller,
            onChanged: _onQueryChanged,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              labelText: 'Buscar endereço ou ponto no OpenStreetMap',
              hintText: 'Ex.: Praça da Sé, Paulista, Biblioteca…',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _controller.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Limpar busca de local',
                      onPressed: () {
                        _controller.clear();
                        _onQueryChanged('');
                      },
                      icon: const Icon(Icons.close),
                    ),
            ),
          ),
          const SizedBox(height: 12),
          if (_searching)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: LinearProgressIndicator(),
            ),
          if (_statusMessage != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  _statusMessage!,
                  style: TextStyle(color: muted, fontSize: 12),
                ),
              ),
            ),
          const SizedBox(height: 8),
          if (locations.isEmpty && !_searching)
            const EmptyMessage(
              title: 'Local não encontrado.',
              message:
                  'Tente buscar o nome da rua, praça, estação ou cidade no OpenStreetMap.',
              icon: Icons.location_off_outlined,
            ),
          for (final block in locations.map((l) => l.block).toSet()) ...[
            Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 10),
              child: Semantics(
                header: true,
                child: Text(
                  block.toUpperCase(),
                  style: TextStyle(
                    color: muted,
                    fontWeight: FontWeight.w700,
                    fontSize: 11,
                    letterSpacing: 1,
                  ),
                ),
              ),
            ),
            for (final location in locations.where((l) => l.block == block))
              Padding(
                padding: const EdgeInsets.only(bottom: 9),
                child: Semantics(
                  button: true,
                  selected: widget.selected == location.id,
                  label: '${location.room}, ${location.block}',
                  child: Card(
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 9,
                      ),
                      leading: const ExcludeSemantics(
                        child: Icon(Icons.place_outlined, color: Brand.purple),
                      ),
                      title: Text(
                        location.room,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        location.osmDisplayName ?? location.block,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: muted, fontSize: 12),
                      ),
                      trailing: ExcludeSemantics(
                        child: Icon(
                          widget.selected == location.id
                              ? Icons.check_circle
                              : Icons.chevron_right,
                          color: Brand.purple,
                        ),
                      ),
                      onTap: () => context.pop(location),
                    ),
                  ),
                ),
              ),
          ],
          const SizedBox(height: 16),
          Text(
            'Dados geográficos: © OpenStreetMap contributors (Nominatim).',
            textAlign: TextAlign.center,
            style: TextStyle(color: muted, fontSize: 11, height: 1.6),
          ),
          const SizedBox(height: 14),
          const DemoNotice(compact: true),
        ],
      ),
    );
  }
}
