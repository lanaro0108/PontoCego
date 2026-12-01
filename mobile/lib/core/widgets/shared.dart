import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../app/theme/app_theme.dart';
import '../network/supabase_config.dart';
import '../data/models.dart';

String displayDate(DateTime at) =>
    DateFormat('dd/MM/yyyy · HH:mm').format(at.toLocal());

String displayShortDate(DateTime at) =>
    DateFormat('dd/MM/yyyy').format(at.toLocal());

class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.width = 170});
  final double width;
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Ponto Cego',
    image: true,
    child: Image.asset(
      'assets/branding/logo.png',
      width: width,
      excludeFromSemantics: true,
    ),
  );
}

class DemoNotice extends StatelessWidget {
  const DemoNotice({super.key, this.compact = false});
  final bool compact;
  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    child: Container(
      padding: EdgeInsets.all(compact ? 12 : 16),
      decoration: BoxDecoration(
        color: const Color(0xFFEEE9FC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.45),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ExcludeSemantics(
            child: Icon(Icons.science_outlined, size: 20, color: Brand.purple),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              supabaseConfigured
                  ? compact
                        ? 'Modo online · dados e resgates via Supabase'
                        : 'Modo online ativo. Pontos, moderação, catálogo e resgates são validados no servidor Supabase.'
                  : compact
                  ? 'Modo demonstrativo · resgates simulados neste dispositivo'
                  : 'Demonstração local sem credenciais externas. Localidades usam OpenStreetMap com fallback local e todos os resgates são simulados neste dispositivo.',
              style: const TextStyle(
                color: Color(0xFF3E2472),
                fontSize: 12,
                height: 1.6,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => FocusTraversalGroup(
    policy: OrderedTraversalPolicy(),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: children,
        ),
      ),
    ),
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.action, this.onAction});
  final String title;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 26, bottom: 14),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 6,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w700,
              letterSpacing: -.5,
            ),
          ),
        ),
        if (action != null)
          TextButton(onPressed: onAction, child: Text(action!)),
      ],
    ),
  );
}

class EmptyMessage extends StatelessWidget {
  const EmptyMessage({
    super.key,
    required this.title,
    required this.message,
    this.action,
    this.onAction,
    this.icon = Icons.inbox_outlined,
  });
  final String title, message;
  final String? action;
  final VoidCallback? onAction;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 12),
    child: Column(
      children: [
        ExcludeSemantics(
          child: Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xFFEEE8FE),
              borderRadius: BorderRadius.circular(22),
            ),
            child: Icon(icon, size: 32, color: Brand.purple),
          ),
        ),
        const SizedBox(height: 18),
        Semantics(
          header: true,
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          message,
          textAlign: TextAlign.center,
          style: TextStyle(color: mutedTextColor(context), height: 1.7),
        ),
        if (action != null)
          Padding(
            padding: const EdgeInsets.only(top: 20),
            child: OutlinedButton(onPressed: onAction, child: Text(action!)),
          ),
      ],
    ),
  );
}

class ErrorNotice extends StatelessWidget {
  const ErrorNotice(this.message, {super.key});
  final String message;
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFEDEF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFAD2034)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ExcludeSemantics(
            child: Icon(
              Icons.error_outline,
              size: 18,
              color: Color(0xFF971D30),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: Color(0xFF8C1829),
                fontWeight: FontWeight.w600,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class StatusBadge extends StatelessWidget {
  const StatusBadge(this.status, {super.key});
  final ReportStatus status;
  @override
  Widget build(BuildContext context) {
    final (color, bg, icon) = switch (status) {
      ReportStatus.open => (
        const Color(0xFF70450B),
        const Color(0xFFFFF3D9),
        Icons.radio_button_unchecked,
      ),
      ReportStatus.review => (
        const Color(0xFF53288C),
        const Color(0xFFF0E7FF),
        Icons.search,
      ),
      ReportStatus.progress => (
        const Color(0xFF134B7A),
        const Color(0xFFE8F2FF),
        Icons.build_outlined,
      ),
      ReportStatus.resolved => (
        const Color(0xFF1C5239),
        const Color(0xFFE7F5EC),
        Icons.check_circle_outline,
      ),
    };
    return Semantics(
      label: 'Andamento da barreira: ${status.label}',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: color.withValues(alpha: 0.28)),
        ),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 5,
          children: [
            ExcludeSemantics(child: Icon(icon, size: 14, color: color)),
            Text(
              status.label,
              style: TextStyle(
                color: color,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ModerationBadge extends StatelessWidget {
  const ModerationBadge(this.status, {super.key});
  final ModerationStatus status;
  @override
  Widget build(BuildContext context) {
    final (color, bg, icon) = switch (status) {
      ModerationStatus.pending => (
        const Color(0xFF6E470A),
        const Color(0xFFFFF4DC),
        Icons.hourglass_bottom,
      ),
      ModerationStatus.approved => (
        const Color(0xFF1B5339),
        const Color(0xFFE6F6EC),
        Icons.verified_outlined,
      ),
      ModerationStatus.rejected => (
        const Color(0xFF8C1829),
        const Color(0xFFFFECEF),
        Icons.cancel_outlined,
      ),
      ModerationStatus.duplicate => (
        const Color(0xFF42485E),
        const Color(0xFFECEEF6),
        Icons.content_copy_outlined,
      ),
    };
    return Semantics(
      label: 'Status da moderação: ${status.label}',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: color.withValues(alpha: 0.32)),
        ),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 5,
          children: [
            ExcludeSemantics(child: Icon(icon, size: 14, color: color)),
            Text(
              status.label,
              style: TextStyle(
                color: color,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ReportCard extends StatelessWidget {
  const ReportCard(this.report, {super.key, this.viewer});
  final BarrierReport report;
  final CommunityUser? viewer;
  @override
  Widget build(BuildContext context) {
    final locationLabel = report.displayLocation(viewer);
    final muted = mutedTextColor(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Semantics(
        button: true,
        label:
            '${report.title}. Moderação: ${report.moderationStatus.label}. Andamento: ${report.status.label}. Categoria: ${report.category.label}. Região: $locationLabel.',
        child: Card(
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => context.push('/reports/${report.id}'),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      ModerationBadge(report.moderationStatus),
                      StatusBadge(report.status),
                      Text(
                        report.category.label,
                        style: TextStyle(
                          color: muted,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    report.title,
                    style: const TextStyle(
                      fontSize: 16,
                      height: 1.45,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ExcludeSemantics(
                        child: Icon(
                          Icons.place_outlined,
                          size: 17,
                          color: muted,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          locationLabel,
                          style: TextStyle(
                            fontSize: 12,
                            color: muted,
                            height: 1.5,
                          ),
                        ),
                      ),
                      const ExcludeSemantics(
                        child: Icon(
                          Icons.arrow_forward,
                          size: 17,
                          color: Brand.purple,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 12,
                    runSpacing: 6,
                    alignment: WrapAlignment.spaceBetween,
                    children: [
                      Text(
                        displayDate(report.createdAt),
                        style: TextStyle(fontSize: 11, color: muted),
                      ),
                      if (report.canViewPrivateDetails(viewer))
                        Text(
                          report.moderationStatus == ModerationStatus.approved
                              ? '+${report.expectedPoints} pts creditados'
                              : report.moderationStatus ==
                                    ModerationStatus.pending
                              ? '+${report.expectedPoints} pts previstos'
                              : 'Sem crédito de pontos',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color:
                                report.moderationStatus ==
                                    ModerationStatus.approved
                                ? const Color(0xFF1B5339)
                                : Brand.purple,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class EvidencePhoto extends StatelessWidget {
  const EvidencePhoto(this.data, {super.key, this.onRemove});

  final String data;
  final VoidCallback? onRemove;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Image.memory(
          base64Decode(data),
          height: 200,
          fit: BoxFit.cover,
          semanticLabel: 'Foto anexada ao relato',
          errorBuilder: (_, error, stack) => const Padding(
            padding: EdgeInsets.all(20),
            child: Text('Não foi possível exibir a imagem.'),
          ),
        ),
      ),
      if (onRemove != null)
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: onRemove,
            icon: const Icon(Icons.close, size: 16),
            label: const Text('Remover foto'),
          ),
        ),
    ],
  );
}

class RemoteEvidencePhoto extends StatefulWidget {
  const RemoteEvidencePhoto(this.path, {super.key});
  final String path;

  @override
  State<RemoteEvidencePhoto> createState() => _RemoteEvidencePhotoState();
}

class _RemoteEvidencePhotoState extends State<RemoteEvidencePhoto> {
  late Future<String> _signedUrl;

  @override
  void initState() {
    super.initState();
    _signedUrl = _createSignedUrl();
  }

  @override
  void didUpdateWidget(covariant RemoteEvidencePhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) _signedUrl = _createSignedUrl();
  }

  Future<String> _createSignedUrl() => Supabase.instance.client.storage
      .from('ponto-cego-report-photos')
      .createSignedUrl(widget.path, 60);

  @override
  Widget build(BuildContext context) => FutureBuilder<String>(
    future: _signedUrl,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return const Padding(
          padding: EdgeInsets.all(20),
          child: Text('Não foi possível carregar a foto.'),
        );
      }
      if (!snapshot.hasData) {
        return const SizedBox(
          height: 200,
          child: Center(child: CircularProgressIndicator()),
        );
      }
      return ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Image.network(
          snapshot.data!,
          height: 200,
          fit: BoxFit.cover,
          semanticLabel: 'Foto anexada ao relato',
          errorBuilder: (_, error, stack) => const Padding(
            padding: EdgeInsets.all(20),
            child: Text('Não foi possível carregar a foto.'),
          ),
        ),
      );
    },
  );
}

void showError(BuildContext context, Object error) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        error is AppFailure
            ? error.message
            : 'Não foi possível concluir. Tente novamente.',
      ),
    ),
  );
}

Widget brandSymbol({double size = 72}) => Image.asset(
  'assets/branding/symbol.png',
  width: size,
  height: size,
  excludeFromSemantics: true,
);
