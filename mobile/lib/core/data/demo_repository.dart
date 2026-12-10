import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:cryptography/cryptography.dart';
import 'local_store.dart';
import 'models.dart';
import 'repositories.dart';

class DemoRepository implements CommunityRepository {
  DemoRepository(this.store);
  final LocalStore store;
  Map<String, dynamic>? _data;
  Future<void> _pending = Future.value();
  final _passwords = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: 100000,
    bits: 256,
  );

  String _id() => List.generate(
    16,
    (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();

  String _code() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final rng = Random.secure();
    final suffix = List.generate(
      6,
      (_) => chars[rng.nextInt(chars.length)],
    ).join();
    return 'PC-$suffix';
  }

  Future<String> _derive(String password, String salt) async => base64Encode(
    await (await _passwords.deriveKey(
      secretKey: SecretKey(utf8.encode(password)),
      nonce: base64Decode(salt),
    )).extractBytes(),
  );

  @override
  Future<void> initialize() async {
    try {
      final raw = await store.read();
      if (raw != null) {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        final schema = decoded['schema'];
        if ((schema != 1 && schema != 2 && schema != 3) ||
            decoded['accounts'] is! List ||
            decoded['reports'] is! List) {
          throw const FormatException();
        }
        for (final report in decoded['reports'] as List) {
          BarrierReport.fromJson(Map<String, dynamic>.from(report as Map));
        }
        var migrated = false;
        if (schema == 1) {
          decoded['schema'] = 2;
          decoded['pointsPerReport'] ??= defaultPointsPerReport;
          decoded['locations'] ??= demoLocations
              .map((l) => l.toJson())
              .toList();
          decoded['transactions'] ??= <Map<String, dynamic>>[];
          decoded['partners'] ??= <Map<String, dynamic>>[];
          decoded['offers'] ??= <Map<String, dynamic>>[];
          decoded['redemptions'] ??= <Map<String, dynamic>>[];
          migrated = true;
        }
        if (schema != 3) {
          final reports = decoded['reports'] as List;
          for (var i = 0; i < reports.length; i++) {
            final report = Map<String, dynamic>.from(reports[i] as Map);
            if (report['id'] == 'example-path' &&
                report['status'] == ReportStatus.resolved.name &&
                report['assignedPartnerId'] == null &&
                report['resolutionValidated'] != true) {
              report['resolutionValidated'] = true;
              reports[i] = report;
            }
          }
          decoded['schema'] = 3;
          migrated = true;
        }
        if (migrated) await store.write(jsonEncode(decoded));
        _data = decoded;
        return;
      }

      final ana = const CommunityUser(
        id: 'demo-community',
        name: 'Ana Mendes',
        publicAlias: 'Ana M.',
        email: demoEmail,
        role: UserRole.user,
        organizationId: demoOrganizationId,
      );
      final partnerUser = const CommunityUser(
        id: 'demo-partner',
        name: 'Carlos Silva',
        publicAlias: 'Carlos S.',
        email: demoPartnerEmail,
        role: UserRole.partner,
        organizationId: demoOrganizationId,
        partnerCompanyId: 'partner-cafe-paulista',
      );
      final adminUser = const CommunityUser(
        id: 'demo-admin',
        name: 'Marina Costa',
        publicAlias: 'Coordenação',
        email: demoAdminEmail,
        role: UserRole.admin,
        organizationId: demoOrganizationId,
      );
      final peerLucas = const CommunityUser(
        id: 'demo-peer-lucas',
        name: 'Lucas Rocha',
        publicAlias: 'Lucas R.',
        email: 'lucas@pontocego.demo',
        role: UserRole.user,
        organizationId: demoOrganizationId,
      );
      final peerBia = const CommunityUser(
        id: 'demo-peer-bia',
        name: 'Beatriz Lima',
        publicAlias: 'Bia L.',
        email: 'bia@pontocego.demo',
        role: UserRole.user,
        organizationId: demoOrganizationId,
      );

      final salt = base64Encode(
        List.generate(16, (_) => Random.secure().nextInt(256)),
      );
      final passwordHash = await _derive(demoPassword, salt);
      final now = DateTime.now().toUtc();

      final reports = [
        BarrierReport(
          id: 'example-entry',
          organizationId: demoOrganizationId,
          authorId: peerLucas.id,
          locationId: 'osm-paulista-masp',
          title: 'Desnível no acesso à Avenida Paulista',
          description:
              'Exemplo demonstrativo: desnível na guia rebaixada dificulta a travessia com cadeira de rodas.',
          category: Category.mobility,
          status: ReportStatus.progress,
          assignedPartnerId: 'partner-cafe-paulista',
          moderationStatus: ModerationStatus.approved,
          expectedPoints: defaultPointsPerReport,
          publicAreaLabel: 'São Paulo · Bela Vista',
          exactLocationDetail: 'Calçada em frente ao vão livre',
          createdAt: now.subtract(const Duration(days: 3)),
          updates: [
            ReportUpdate(
              status: ReportStatus.open,
              note: 'Relato demonstrativo registrado via OpenStreetMap.',
              at: now.subtract(const Duration(days: 3)),
            ),
            ReportUpdate(
              status: ReportStatus.review,
              note: 'Aprovado pela moderação comunitária.',
              at: now.subtract(const Duration(days: 2)),
            ),
            ReportUpdate(
              status: ReportStatus.progress,
              note: 'Encaminhado para avaliação de intervenção urbana.',
              at: now.subtract(const Duration(days: 1)),
            ),
          ],
        ),
        BarrierReport(
          id: 'example-sign',
          organizationId: demoOrganizationId,
          authorId: ana.id,
          locationId: 'osm-estacao-luz',
          title: 'Sinalização de orientação ausente',
          description:
              'Exemplo demonstrativo de placa tátil e visual ausente na aproximação da travessia.',
          category: Category.signage,
          status: ReportStatus.open,
          moderationStatus: ModerationStatus.approved,
          expectedPoints: defaultPointsPerReport,
          publicAreaLabel: 'São Paulo · Luz',
          exactLocationDetail: 'Acesso leste próximo à faixa de pedestres',
          createdAt: now.subtract(const Duration(days: 2)),
          updates: [
            ReportUpdate(
              status: ReportStatus.open,
              note: 'Relato aprovado na demonstração local.',
              at: now.subtract(const Duration(days: 2)),
            ),
          ],
        ),
        BarrierReport(
          id: 'example-path',
          organizationId: demoOrganizationId,
          authorId: peerBia.id,
          locationId: 'osm-praca-se',
          title: 'Passagem obstruída na Praça da Sé',
          description:
              'Exemplo demonstrativo de piso tátil bloqueado por mobiliário temporário já reorganizado.',
          category: Category.access,
          status: ReportStatus.resolved,
          resolutionValidated: true,
          moderationStatus: ModerationStatus.approved,
          expectedPoints: defaultPointsPerReport,
          publicAreaLabel: 'São Paulo · Sé',
          exactLocationDetail: 'Lado sul da praça',
          createdAt: now.subtract(const Duration(days: 1)),
          updates: [
            ReportUpdate(
              status: ReportStatus.open,
              note: 'Relato demonstrativo registrado.',
              at: now.subtract(const Duration(days: 1)),
            ),
            ReportUpdate(
              status: ReportStatus.resolved,
              note: 'Passagem desobstruída após notificação.',
              at: now.subtract(const Duration(hours: 6)),
            ),
          ],
        ),
      ];

      final transactions = [
        PointTransaction(
          id: 'tx-seed-lucas',
          userId: peerLucas.id,
          type: PointTransactionType.creditReport,
          amount: defaultPointsPerReport,
          reportId: 'example-entry',
          note:
              'Crédito por relato aprovado: Desnível no acesso à Avenida Paulista',
          createdAt: now.subtract(const Duration(days: 2)),
        ),
        PointTransaction(
          id: 'tx-seed-ana',
          userId: ana.id,
          type: PointTransactionType.creditReport,
          amount: defaultPointsPerReport,
          reportId: 'example-sign',
          note:
              'Crédito por relato aprovado: Sinalização de orientação ausente',
          createdAt: now.subtract(const Duration(days: 1, hours: 12)),
        ),
        PointTransaction(
          id: 'tx-seed-bia',
          userId: peerBia.id,
          type: PointTransactionType.creditReport,
          amount: defaultPointsPerReport,
          reportId: 'example-path',
          note:
              'Crédito por relato aprovado: Passagem obstruída na Praça da Sé',
          createdAt: now.subtract(const Duration(hours: 12)),
        ),
      ];

      final approvedPartner = PartnerCompany(
        id: 'partner-cafe-paulista',
        organizationId: demoOrganizationId,
        ownerUserId: partnerUser.id,
        companyName: 'Café Inclusivo Paulista (Demo)',
        documentId: '12.345.678/0001-90',
        city: 'São Paulo',
        neighborhood: 'Bela Vista',
        publicRegionLabel: 'São Paulo · Bela Vista',
        osmPlaceId: 'osm-way-paulista-masp',
        commercialContact: 'contato@cafeinclusivo.demo',
        responsibleName: 'Carlos Silva',
        accessibilitySummary:
            'Entrada em nível, cardápio em braile e atendimento básico em Libras.',
        approvalStatus: PartnerApprovalStatus.approved,
        createdAt: now.subtract(const Duration(days: 10)),
      );

      final pendingPartner = PartnerCompany(
        id: 'partner-livraria-luz',
        organizationId: demoOrganizationId,
        ownerUserId: peerLucas.id,
        companyName: 'Livraria Passo Aberto (Demo)',
        documentId: '98.765.432/0001-10',
        city: 'São Paulo',
        neighborhood: 'Luz',
        publicRegionLabel: 'São Paulo · Luz',
        osmPlaceId: 'osm-node-estacao-luz',
        commercialContact: 'parcerias@livraria.demo',
        responsibleName: 'Lucas Rocha',
        accessibilitySummary: 'Corredores largos de 1,20 m e elevador.',
        approvalStatus: PartnerApprovalStatus.pending,
        createdAt: now.subtract(const Duration(days: 1)),
      );

      final offers = [
        PartnerOffer(
          id: 'offer-cafe-filtrado',
          partnerId: approvedPartner.id,
          companyName: approvedPartner.companyName,
          city: approvedPartner.city,
          publicRegionLabel: approvedPartner.publicRegionLabel,
          partnerAccessibilitySummary: approvedPartner.accessibilitySummary,
          title: 'Café filtrado ou chá especial',
          description: 'Voucher simulado de bebida quente no balcão acessível.',
          pointsCost: 30,
          stockTotal: 10,
          stockRemaining: 10,
          validUntil: now.add(const Duration(days: 45)),
          usageTerms:
              'Apresente o código único no atendimento. Válido para uso presencial único.',
          accessibilityInfo:
              'Balcão rebaixado, cardápio ampliado e atendimento em Libras.',
          isActive: true,
        ),
        PartnerOffer(
          id: 'offer-oficina-braile',
          partnerId: approvedPartner.id,
          companyName: approvedPartner.companyName,
          city: approvedPartner.city,
          publicRegionLabel: approvedPartner.publicRegionLabel,
          partnerAccessibilitySummary: approvedPartner.accessibilitySummary,
          title: 'Oficina aberta de acessibilidade urbana',
          description:
              'Vaga simulada em roda de conversa sobre desenho universal.',
          pointsCost: 80,
          stockTotal: 4,
          stockRemaining: 4,
          validUntil: now.add(const Duration(days: 60)),
          usageTerms:
              'Resgate simulado sujeito à disponibilidade de vagas na agenda semanal.',
          accessibilityInfo:
              'Espaço térreo sem degraus, intérprete de Libras e audiodescrição.',
          isActive: true,
        ),
        PartnerOffer(
          id: 'offer-kit-mapa-tatil',
          partnerId: approvedPartner.id,
          companyName: approvedPartner.companyName,
          city: approvedPartner.city,
          publicRegionLabel: approvedPartner.publicRegionLabel,
          partnerAccessibilitySummary: approvedPartner.accessibilitySummary,
          title: 'Guia impresso ampliado do bairro',
          description:
              'Exemplar simulado em fonte ampliada com pontos acessíveis da região.',
          pointsCost: 20,
          stockTotal: 1,
          stockRemaining: 1,
          validUntil: now.add(const Duration(days: 30)),
          usageTerms: 'Retirada única por pessoa participante.',
          accessibilityInfo: 'Impressão em fonte 18 pt e alto contraste.',
          isActive: true,
          audience: RewardAudience.community,
        ),
        PartnerOffer(
          id: 'offer-company-access-review',
          partnerId: approvedPartner.id,
          companyName: approvedPartner.companyName,
          city: approvedPartner.city,
          publicRegionLabel: approvedPartner.publicRegionLabel,
          partnerAccessibilitySummary: approvedPartner.accessibilitySummary,
          title: 'Consultoria de acessibilidade',
          description: 'Sessão de orientação para empresas parceiras.',
          pointsCost: 40,
          stockTotal: 3,
          stockRemaining: 3,
          validUntil: now.add(const Duration(days: 60)),
          usageTerms: 'Agendamento prévio obrigatório.',
          accessibilityInfo: 'Atendimento remoto acessível.',
          isActive: true,
          audience: RewardAudience.partner,
        ),
      ];

      final initial = {
        'schema': 3,
        'pointsPerReport': defaultPointsPerReport,
        'accounts': [
          for (final u in [ana, partnerUser, adminUser, peerLucas, peerBia])
            {...u.toJson(), 'salt': salt, 'passwordHash': passwordHash},
        ],
        'session': null,
        'locations': demoLocations.map((l) => l.toJson()).toList(),
        'reports': reports.map((r) => r.toJson()).toList(),
        'transactions': transactions.map((t) => t.toJson()).toList(),
        'partners': [approvedPartner.toJson(), pendingPartner.toJson()],
        'offers': offers.map((o) => o.toJson()).toList(),
        'redemptions': <Map<String, dynamic>>[],
        'preferences': const AccessibilityPreferences().toJson(),
      };
      await store.write(jsonEncode(initial));
      _data = initial;
    } catch (e) {
      if (e is AppFailure) rethrow;
      throw const AppFailure(
        'Não foi possível abrir os dados locais. Eles foram preservados. Tente reabrir o aplicativo.',
      );
    }
  }

  Future<T> _mutate<T>(T Function(Map<String, dynamic>) change) {
    final result = Completer<T>();
    _pending = _pending.then((_) async {
      try {
        final next = jsonDecode(jsonEncode(_data)) as Map<String, dynamic>;
        final value = change(next);
        await store.write(jsonEncode(next));
        _data = next;
        result.complete(value);
      } catch (e, stack) {
        result.completeError(
          e is AppFailure
              ? e
              : const AppFailure(
                  'Não foi possível salvar os dados. Tente novamente.',
                ),
          stack,
        );
      }
    });
    return result.future;
  }

  List<Map<String, dynamic>> get _accounts => (_data!['accounts'] as List)
      .map((a) => Map<String, dynamic>.from(a as Map))
      .toList();

  int get _pointsPerReport =>
      (_data!['pointsPerReport'] as num?)?.toInt() ?? defaultPointsPerReport;

  @override
  Future<CommunityUser?> currentUser() async {
    final id = _data!['session'];
    for (final account in _accounts) {
      if (account['id'] == id) return CommunityUser.fromJson(account);
    }
    return null;
  }

  Future<CommunityUser> _requireUser() async =>
      (await currentUser()) ??
      (throw const AppFailure('Entre novamente para continuar.'));

  @override
  Future<CommunityUser> signIn(String email, String password) async {
    final normalized = email.trim().toLowerCase();
    final account = _accounts
        .where((a) => a['email'] == normalized)
        .firstOrNull;
    if (account == null) throw const AppFailure('E-mail ou senha incorretos.');
    final actual = base64Decode(
      await _derive(password, account['salt'] as String),
    );
    final expected = base64Decode(account['passwordHash'] as String);
    var difference = actual.length ^ expected.length;
    for (var i = 0; i < min(actual.length, expected.length); i++) {
      difference |= actual[i] ^ expected[i];
    }
    if (difference != 0) throw const AppFailure('E-mail ou senha incorretos.');
    return _mutate((data) {
      data['session'] = account['id'];
      return CommunityUser.fromJson(account);
    });
  }

  @override
  Future<CommunityUser> signUp(
    String name,
    String email,
    String password,
  ) async {
    final error =
        requiredText(name, min: 2, max: 80) ??
        validateEmail(email) ??
        validatePassword(password);
    if (error != null) throw AppFailure(error);
    final normalized = email.trim().toLowerCase();
    final salt = base64Encode(
      List.generate(16, (_) => Random.secure().nextInt(256)),
    );
    final hash = await _derive(password, salt);
    return _mutate((data) {
      final accounts = data['accounts'] as List;
      if (accounts.any((a) => a['email'] == normalized)) {
        throw const AppFailure(
          'Este e-mail já tem um cadastro local. Entre com sua senha.',
        );
      }
      final id = _id();
      final trimmedName = name.trim();
      final first = trimmedName.split(' ').first;
      final user = CommunityUser(
        id: id,
        name: trimmedName,
        publicAlias: '$first #${id.substring(0, 4)}',
        email: normalized,
        role: UserRole.user,
        organizationId: demoOrganizationId,
      );
      accounts.add({...user.toJson(), 'salt': salt, 'passwordHash': hash});
      data['session'] = user.id;
      return user;
    });
  }

  @override
  Future<CommunityUser?> signUpPartner({
    required String name,
    required String email,
    required String password,
    required String companyName,
    required String documentId,
    required String city,
    required String commercialContact,
    required String accessibilitySummary,
  }) async {
    final user = await signUp(name, email, password);
    await submitPartnerApplication(
      companyName: companyName,
      documentId: documentId,
      city: city,
      neighborhood: '',
      commercialContact: commercialContact,
      responsibleName: name,
      accessibilitySummary: accessibilitySummary,
    );
    return user;
  }

  @override
  Future<void> createAdminAccount(
    String name,
    String email,
    String password,
  ) async {
    final caller = await _requireUser();
    if (caller.role != UserRole.admin)
      throw const AppFailure(
        'Somente um administrador conectado pode criar outra conta administrativa.',
      );
    final error =
        requiredText(name, min: 2, max: 80) ??
        validateEmail(email) ??
        validatePassword(password);
    if (error != null) throw AppFailure(error);
    final normalized = email.trim().toLowerCase();
    final salt = base64Encode(
      List.generate(16, (_) => Random.secure().nextInt(256)),
    );
    final hash = await _derive(password, salt);
    await _mutate((data) {
      final accounts = data['accounts'] as List;
      if (accounts.any((a) => (a as Map)['email'] == normalized))
        throw const AppFailure('Este e-mail já possui uma conta.');
      final id = _id();
      final admin = CommunityUser(
        id: id,
        name: name.trim(),
        email: normalized,
        role: UserRole.admin,
        organizationId: caller.organizationId,
      );
      accounts.add({...admin.toJson(), 'salt': salt, 'passwordHash': hash});
    });
  }

  @override
  Future<void> signOut() => _mutate((data) {
    data['session'] = null;
  });

  @override
  Future<CommunityUser> updatePublicAlias({
    required String publicAlias,
    required bool rankingVisible,
  }) async {
    final user = await _requireUser();
    final err = requiredText(publicAlias, min: 2, max: 40);
    if (err != null) throw AppFailure(err);
    return _mutate((data) {
      final accounts = data['accounts'] as List;
      for (final raw in accounts) {
        final account = raw as Map;
        if (account['id'] == user.id) {
          account['publicAlias'] = publicAlias.trim();
          account['rankingVisible'] = rankingVisible;
          return CommunityUser.fromJson(Map<String, dynamic>.from(account));
        }
      }
      throw const AppFailure('Perfil não encontrado.');
    });
  }

  @override
  Future<List<Location>> listLocations() async {
    final user = await _requireUser();
    final raw = (_data!['locations'] as List?) ?? const [];
    final locs = raw
        .map((l) => Location.fromJson(Map<String, dynamic>.from(l as Map)))
        .where((l) => l.organizationId == user.organizationId)
        .toList();
    return locs.isEmpty ? demoLocations : locs;
  }

  @override
  Future<List<BarrierReport>> listReports() async {
    final user = await _requireUser();
    final myPartner = (_data!['partners'] as List)
        .map(
          (p) => PartnerCompany.fromJson(Map<String, dynamic>.from(p as Map)),
        )
        .where((p) => p.ownerUserId == user.id)
        .firstOrNull;
    final all =
        (_data!['reports'] as List)
            .map(
              (r) =>
                  BarrierReport.fromJson(Map<String, dynamic>.from(r as Map)),
            )
            .where((r) => r.organizationId == user.organizationId)
            .where(
              (r) =>
                  r.authorId == user.id ||
                  user.role == UserRole.admin ||
                  (myPartner != null && r.assignedPartnerId == myPartner.id) ||
                  r.moderationStatus == ModerationStatus.approved,
            )
            .map((r) {
              final assigned =
                  myPartner != null && r.assignedPartnerId == myPartner.id;
              final communityStatus =
                  user.role == UserRole.user &&
                      r.status == ReportStatus.resolved &&
                      !r.resolutionValidated
                  ? ReportStatus.progress
                  : r.status;
              final visibleUpdates =
                  !r.resolutionValidated &&
                      user.role != UserRole.admin &&
                      !assigned
                  ? r.updates
                        .map(
                          (update) => update.status == ReportStatus.resolved
                              ? ReportUpdate(
                                  status: ReportStatus.progress,
                                  note: update.note,
                                  at: update.at,
                                  actorId: update.actorId,
                                )
                              : update,
                        )
                        .toList()
                  : r.updates;
              if (r.canViewPrivateDetails(user) || assigned) {
                return BarrierReport(
                  id: r.id,
                  organizationId: r.organizationId,
                  authorId: r.authorId,
                  locationId: r.locationId,
                  title: r.title,
                  description: r.description,
                  category: r.category,
                  status: communityStatus,
                  priority: r.priority,
                  moderationStatus: r.moderationStatus,
                  expectedPoints: r.expectedPoints,
                  moderationNote: r.moderationNote,
                  duplicateOfReportId: r.duplicateOfReportId,
                  publicAreaLabel: r.publicAreaLabel,
                  exactLocationDetail: r.exactLocationDetail,
                  isOwn: r.isOwn,
                  isAssignedToViewer: assigned,
                  assignedPartnerId: r.assignedPartnerId,
                  resolutionValidated: r.resolutionValidated,
                  createdAt: r.createdAt,
                  updates: visibleUpdates,
                  photoBase64: r.photoBase64,
                  photoPath: r.photoPath,
                  locationSnapshot: r.locationSnapshot,
                );
              }
              // Preserve privacy of exact location and photos for other community users.
              return BarrierReport(
                id: r.id,
                organizationId: r.organizationId,
                authorId: 'anonymous',
                locationId: r.locationId,
                title: r.title,
                description: r.description,
                category: r.category,
                status: communityStatus,
                priority: r.priority,
                moderationStatus: r.moderationStatus,
                expectedPoints: r.expectedPoints,
                moderationNote: r.moderationNote,
                duplicateOfReportId: r.duplicateOfReportId,
                publicAreaLabel: r.publicAreaLabel,
                exactLocationDetail: null,
                isOwn: false,
                createdAt: r.createdAt,
                updates: visibleUpdates,
                photoBase64: null,
                photoPath: null,
                locationSnapshot: Location(
                  r.locationId,
                  r.publicAreaLabel,
                  r.publicAreaLabel,
                  organizationId: r.organizationId,
                ),
                assignedPartnerId: r.assignedPartnerId,
                resolutionValidated: r.resolutionValidated,
              );
            })
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return all;
  }

  @override
  Future<BarrierReport?> getReport(String id) async =>
      (await listReports()).where((r) => r.id == id).firstOrNull;

  @override
  Future<BarrierReport> createReport(NewReport input) async {
    final user = await _requireUser();
    if (user.role != UserRole.user) {
      throw const AppFailure('Somente a comunidade pode criar relatos.');
    }
    final error =
        requiredText(input.title, min: 5, max: 100) ??
        requiredText(input.description, min: 15, max: 2000);
    if (error != null) throw AppFailure(error);

    final locations = await listLocations();
    final resolvedLocation =
        input.location ??
        locations.where((l) => l.id == input.locationId).firstOrNull;
    if (resolvedLocation == null ||
        resolvedLocation.organizationId != user.organizationId) {
      throw const AppFailure('Escolha um local válido pelo OpenStreetMap.');
    }

    if (input.photoBase64 != null) {
      try {
        if (base64Decode(input.photoBase64!).length > 1024 * 1024) {
          throw const FormatException();
        }
      } catch (_) {
        throw const AppFailure('A imagem deve ser válida e ter até 1 MB.');
      }
    }

    final now = DateTime.now().toUtc();
    return _mutate((data) {
      if (data['session'] != user.id) {
        throw const AppFailure('A sessão mudou. Entre novamente.');
      }
      final storedLocations = data['locations'] as List;
      if (!storedLocations.any(
        (l) => (l as Map)['id'] == resolvedLocation.id,
      )) {
        storedLocations.add(resolvedLocation.toJson());
      }
      final points =
          (data['pointsPerReport'] as num?)?.toInt() ?? defaultPointsPerReport;
      final report = BarrierReport(
        id: _id(),
        organizationId: user.organizationId,
        authorId: user.id,
        locationId: resolvedLocation.id,
        title: input.title.trim(),
        description: input.description.trim(),
        category: input.category,
        status: ReportStatus.open,
        moderationStatus: ModerationStatus.pending,
        expectedPoints: points,
        publicAreaLabel: resolvedLocation.publicAreaLabel,
        exactLocationDetail: input.exactLocationDetail?.trim(),
        isOwn: true,
        createdAt: now,
        photoBase64: input.photoBase64,
        locationSnapshot: resolvedLocation,
        updates: [
          ReportUpdate(
            status: ReportStatus.open,
            note:
                'Salvo neste dispositivo. Aguardando validação; nenhum envio ao servidor foi realizado.',
            at: now,
            actorId: user.id,
          ),
        ],
      );
      (data['reports'] as List).add(report.toJson());
      return report;
    });
  }

  @override
  Future<BarrierReport> moderateReport({
    required String reportId,
    required ModerationStatus moderationStatus,
    String note = '',
    String? duplicateOfReportId,
    ReportStatus? resolutionStatus,
  }) async {
    final user = await _requireUser();
    if (user.role != UserRole.admin) {
      throw const AppFailure(
        'Apenas moderadores autorizados podem validar relatos.',
      );
    }
    if (moderationStatus == ModerationStatus.duplicate &&
        duplicateOfReportId == reportId) {
      throw const AppFailure('Um relato não pode ser duplicado de si mesmo.');
    }

    return _mutate((data) {
      final reports = data['reports'] as List;
      final idx = reports.indexWhere((r) => (r as Map)['id'] == reportId);
      if (idx < 0) throw const AppFailure('Relato não encontrado.');

      final current = BarrierReport.fromJson(
        Map<String, dynamic>.from(reports[idx] as Map),
      );
      final now = DateTime.now().toUtc();
      final nextResolution = resolutionStatus ?? current.status;
      final effectiveNote = note.trim().isNotEmpty
          ? note.trim()
          : switch (moderationStatus) {
              ModerationStatus.approved => 'Relato aprovado pela moderação.',
              ModerationStatus.rejected => 'Relato rejeitado pela moderação.',
              ModerationStatus.duplicate =>
                'Relato marcado como duplicado pela moderação.',
              ModerationStatus.pending =>
                'Andamento atualizado pela moderação.',
            };

      final updated = BarrierReport(
        id: current.id,
        organizationId: current.organizationId,
        authorId: current.authorId,
        locationId: current.locationId,
        title: current.title,
        description: current.description,
        category: current.category,
        status: nextResolution,
        priority: current.priority,
        moderationStatus: moderationStatus,
        expectedPoints: current.expectedPoints,
        moderationNote: note.trim().isEmpty
            ? current.moderationNote
            : note.trim(),
        duplicateOfReportId: moderationStatus == ModerationStatus.duplicate
            ? duplicateOfReportId
            : null,
        publicAreaLabel: current.publicAreaLabel,
        exactLocationDetail: current.exactLocationDetail,
        createdAt: current.createdAt,
        photoBase64: current.photoBase64,
        photoPath: current.photoPath,
        locationSnapshot: current.locationSnapshot,
        updates: [
          ...current.updates,
          ReportUpdate(
            status: nextResolution,
            note: effectiveNote,
            at: now,
            actorId: user.id,
          ),
        ],
      );
      reports[idx] = updated.toJson();

      // Credit points ONCE per report even under repeated or concurrent approvals.
      if (moderationStatus == ModerationStatus.approved) {
        final txs = data['transactions'] as List;
        final alreadyCredited = txs.any(
          (t) =>
              (t as Map)['type'] == PointTransactionType.creditReport.name &&
              t['reportId'] == current.id,
        );
        if (!alreadyCredited) {
          txs.add(
            PointTransaction(
              id: _id(),
              userId: current.authorId,
              type: PointTransactionType.creditReport,
              amount: current.expectedPoints,
              reportId: current.id,
              note: 'Crédito por relato aprovado: ${current.title}',
              createdAt: now,
            ).toJson(),
          );
        }
      }
      return updated;
    });
  }

  @override
  Future<void> updateOwnPendingReport(
    String reportId,
    NewReport input, {
    required bool removePhoto,
  }) async {
    final user = await _requireUser();
    if (user.role != UserRole.user) {
      throw const AppFailure('Somente a comunidade pode editar relatos.');
    }
    final error =
        requiredText(input.title, min: 5, max: 100) ??
        requiredText(input.description, min: 15, max: 2000);
    if (error != null) throw AppFailure(error);
    if ((input.exactLocationDetail?.trim().length ?? 0) > 140) {
      throw const AppFailure(
        'A referência privada deve ter no máximo 140 caracteres.',
      );
    }
    if (removePhoto && input.photoBase64 != null) {
      throw const AppFailure('Remova a foto selecionada antes de salvar.');
    }
    if (input.photoBase64 != null) {
      try {
        if (base64Decode(input.photoBase64!).length > 1024 * 1024) {
          throw const FormatException();
        }
      } catch (_) {
        throw const AppFailure('A imagem deve ser válida e ter até 1 MB.');
      }
    }
    final locations = await listLocations();
    final resolvedLocation =
        input.location ??
        locations
            .where((location) => location.id == input.locationId)
            .firstOrNull;
    if (resolvedLocation == null ||
        resolvedLocation.organizationId != user.organizationId) {
      throw const AppFailure('Escolha um local válido pelo OpenStreetMap.');
    }
    await _mutate((data) {
      final reports = data['reports'] as List;
      final index = reports.indexWhere((r) => (r as Map)['id'] == reportId);
      if (index < 0) throw const AppFailure('Relato não encontrado.');
      final row = Map<String, dynamic>.from(reports[index] as Map);
      if (row['authorId'] != user.id ||
          row['moderationStatus'] != ModerationStatus.pending.name ||
          row['status'] != ReportStatus.open.name ||
          row['assignedPartnerId'] != null ||
          row['resolutionValidated'] == true) {
        throw const AppFailure(
          'Somente relatos próprios pendentes podem ser editados.',
        );
      }
      final storedLocations = data['locations'] as List;
      if (!storedLocations.any(
        (location) => (location as Map)['id'] == resolvedLocation.id,
      )) {
        storedLocations.add(resolvedLocation.toJson());
      }
      row['title'] = input.title.trim();
      row['description'] = input.description.trim();
      row['category'] = input.category.name;
      row['locationId'] = resolvedLocation.id;
      row['locationSnapshot'] = resolvedLocation.toJson();
      row['publicAreaLabel'] = resolvedLocation.publicAreaLabel;
      row['exactLocationDetail'] =
          input.exactLocationDetail?.trim().isEmpty ?? true
          ? null
          : input.exactLocationDetail!.trim();
      if (removePhoto) {
        row['photoBase64'] = null;
        row['photoPath'] = null;
      } else if (input.photoBase64 != null) {
        row['photoBase64'] = input.photoBase64;
      }
      final now = DateTime.now().toUtc();
      final updates = List<Map<String, dynamic>>.from(
        (row['updates'] as List).map(
          (u) => Map<String, dynamic>.from(u as Map),
        ),
      );
      updates.add({
        'status': row['status'],
        'note': 'Relato editado pelo autor.',
        'at': now.toIso8601String(),
        'actorId': user.id,
      });
      row['updates'] = updates;
      reports[index] = row;
    });
  }

  @override
  Future<void> deleteOwnPendingReport(String reportId) async {
    final user = await _requireUser();
    if (user.role != UserRole.user)
      throw const AppFailure('Somente a comunidade pode excluir relatos.');
    await _mutate((data) {
      final reports = data['reports'] as List;
      final index = reports.indexWhere((r) => (r as Map)['id'] == reportId);
      if (index < 0) throw const AppFailure('Relato não encontrado.');
      final report = BarrierReport.fromJson(
        Map<String, dynamic>.from(reports[index] as Map),
      );
      if (report.authorId != user.id ||
          report.moderationStatus != ModerationStatus.pending)
        throw const AppFailure(
          'Somente relatos próprios pendentes podem ser excluídos.',
        );
      reports.removeAt(index);
    });
  }

  @override
  Future<void> setReportPriority(
    String reportId,
    ReportPriority priority,
  ) async {
    final user = await _requireUser();
    if (user.role != UserRole.admin)
      throw const AppFailure('Only administrators can set report priority.');
    await _mutate((data) {
      final reports = data['reports'] as List;
      final index = reports.indexWhere((r) => (r as Map)['id'] == reportId);
      if (index < 0) throw const AppFailure('Report not found.');
      final row = Map<String, dynamic>.from(reports[index] as Map);
      if (row['organizationId'] != user.organizationId)
        throw const AppFailure('Report belongs to another organization.');
      row['priority'] = priority.name;
      final updates = List<Map<String, dynamic>>.from(
        (row['updates'] as List).map(
          (u) => Map<String, dynamic>.from(u as Map),
        ),
      );
      updates.add({
        'status': row['status'],
        'note': 'Priority changed to ${priority.label}.',
        'at': DateTime.now().toUtc().toIso8601String(),
        'actorId': user.id,
      });
      row['updates'] = updates;
      reports[index] = row;
    });
  }

  @override
  Future<void> assignReport(String reportId, String partnerId) async {
    final user = await _requireUser();
    if (user.role != UserRole.admin)
      throw const AppFailure('Apenas admins podem encaminhar relatos.');
    await _mutate((data) {
      final reports = data['reports'] as List;
      final index = reports.indexWhere((r) => (r as Map)['id'] == reportId);
      if (index < 0) throw const AppFailure('Relato não encontrado.');
      final row = Map<String, dynamic>.from(reports[index] as Map);
      final company = (data['partners'] as List)
          .map(
            (p) => PartnerCompany.fromJson(Map<String, dynamic>.from(p as Map)),
          )
          .where((p) => p.id == partnerId)
          .firstOrNull;
      final report = BarrierReport.fromJson(row);
      if (company == null ||
          company.organizationId != report.organizationId ||
          company.approvalStatus != PartnerApprovalStatus.approved ||
          report.moderationStatus != ModerationStatus.approved)
        throw const AppFailure(
          'A empresa e o relato precisam estar aprovados na mesma organização.',
        );
      final now = DateTime.now().toUtc();
      row['assignedPartnerId'] = partnerId;
      row['status'] = ReportStatus.review.name;
      row['resolutionValidated'] = false;
      final updates = List<Map<String, dynamic>>.from(
        (row['updates'] as List).map(
          (u) => Map<String, dynamic>.from(u as Map),
        ),
      );
      updates.add({
        'status': ReportStatus.review.name,
        'note': 'Relato encaminhado à empresa responsável.',
        'at': now.toIso8601String(),
        'actorId': user.id,
      });
      row['updates'] = updates;
      reports[index] = row;
    });
  }

  @override
  Future<void> updateAssignedReport(
    String reportId,
    ReportStatus status,
    String note,
  ) async {
    final user = await _requireUser();
    if (user.role != UserRole.partner ||
        !{ReportStatus.progress, ReportStatus.resolved}.contains(status))
      throw const AppFailure(
        'Somente empresas aprovadas podem atualizar para em andamento ou concluído.',
      );
    await _mutate((data) {
      final company = (data['partners'] as List)
          .map(
            (p) => PartnerCompany.fromJson(Map<String, dynamic>.from(p as Map)),
          )
          .where(
            (p) =>
                p.ownerUserId == user.id &&
                p.approvalStatus == PartnerApprovalStatus.approved,
          )
          .firstOrNull;
      final reports = data['reports'] as List;
      final index = reports.indexWhere((r) => (r as Map)['id'] == reportId);
      if (company == null || index < 0)
        throw const AppFailure('Empresa ou relato não encontrado.');
      final row = Map<String, dynamic>.from(reports[index] as Map);
      if (row['assignedPartnerId'] != company.id ||
          row['moderationStatus'] != ModerationStatus.approved.name ||
          row['status'] == ReportStatus.resolved.name)
        throw const AppFailure(
          'Este relato não está atribuído à sua empresa ou já foi concluído.',
        );
      final now = DateTime.now().toUtc();
      row['status'] = status.name;
      row['resolutionValidated'] = false;
      final updates = List<Map<String, dynamic>>.from(
        (row['updates'] as List).map(
          (u) => Map<String, dynamic>.from(u as Map),
        ),
      );
      updates.add({
        'status': status.name,
        'note': note.trim().isEmpty
            ? 'Andamento atualizado pela empresa.'
            : note.trim(),
        'at': now.toIso8601String(),
        'actorId': user.id,
      });
      row['updates'] = updates;
      reports[index] = row;
    });
  }

  @override
  Future<bool> validateResolution(String reportId) async {
    final user = await _requireUser();
    if (user.role != UserRole.admin)
      throw const AppFailure('Apenas admins podem validar conclusões.');
    return _mutate((data) {
      final reports = data['reports'] as List;
      final index = reports.indexWhere((r) => (r as Map)['id'] == reportId);
      if (index < 0) throw const AppFailure('Relato não encontrado.');
      final row = Map<String, dynamic>.from(reports[index] as Map);
      if (row['status'] != ReportStatus.resolved.name ||
          row['assignedPartnerId'] == null)
        throw const AppFailure('Não há conclusão pendente para validar.');
      if (row['resolutionValidated'] == true) {
        return false;
      }
      final company = (data['partners'] as List)
          .map(
            (p) => PartnerCompany.fromJson(Map<String, dynamic>.from(p as Map)),
          )
          .where(
            (p) =>
                p.id == row['assignedPartnerId'] &&
                p.approvalStatus == PartnerApprovalStatus.approved,
          )
          .firstOrNull;
      if (company == null)
        throw const AppFailure('Empresa atribuída não está aprovada.');
      final txs = data['transactions'] as List;
      final exists = txs.any(
        (t) =>
            (t as Map)['type'] == PointTransactionType.creditResolution.name &&
            t['reportId'] == reportId,
      );
      final now = DateTime.now().toUtc();
      if (!exists)
        txs.add(
          PointTransaction(
            id: _id(),
            userId: company.ownerUserId,
            type: PointTransactionType.creditResolution,
            amount:
                (data['pointsPerResolvedReport'] as num?)?.toInt() ??
                defaultPointsPerReport,
            reportId: reportId,
            note: 'Crédito por barreira resolvida: ${row['title']}',
            createdAt: now,
          ).toJson(),
        );
      row['resolutionValidated'] = true;
      final updates = List<Map<String, dynamic>>.from(
        (row['updates'] as List).map(
          (u) => Map<String, dynamic>.from(u as Map),
        ),
      );
      updates.add({
        'status': ReportStatus.resolved.name,
        'note': 'Conclusão validada pela administração.',
        'at': now.toIso8601String(),
        'actorId': user.id,
      });
      row['updates'] = updates;
      reports[index] = row;
      return !exists;
    });
  }

  @override
  Future<int> updatePointsPerReport(int points) async {
    final user = await _requireUser();
    if (user.role != UserRole.admin) {
      throw const AppFailure(
        'Apenas administradores podem configurar a pontuação.',
      );
    }
    if (points <= 0 || points > 10000) {
      throw const AppFailure('Informe uma pontuação válida entre 1 e 10000.');
    }
    return _mutate((data) {
      data['pointsPerReport'] = points;
      return points;
    });
  }

  @override
  Future<int> updatePointsPerResolution(int points) async {
    final user = await _requireUser();
    if (user.role != UserRole.admin)
      throw const AppFailure(
        'Somente administradores podem configurar pontos.',
      );
    if (points <= 0 || points > 10000)
      throw const AppFailure('Informe uma pontuação entre 1 e 10000.');
    return _mutate((data) {
      data['pointsPerResolvedReport'] = points;
      return points;
    });
  }

  @override
  Future<List<PointTransaction>> listPointTransactions() async {
    final user = await _requireUser();
    final txs =
        (_data!['transactions'] as List)
            .map(
              (t) => PointTransaction.fromJson(
                Map<String, dynamic>.from(t as Map),
              ),
            )
            .where((t) => t.userId == user.id)
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return txs;
  }

  List<_RankStats> _computeRankStats(Map<String, dynamic> data) {
    final accounts = (data['accounts'] as List)
        .map((a) => CommunityUser.fromJson(Map<String, dynamic>.from(a as Map)))
        .toList();
    final txs = (data['transactions'] as List)
        .map(
          (t) => PointTransaction.fromJson(Map<String, dynamic>.from(t as Map)),
        )
        .toList();

    final list = <_RankStats>[];
    for (final acc in accounts) {
      final credits = txs
          .where(
            (t) =>
                t.userId == acc.id &&
                t.type ==
                    (acc.role == UserRole.partner
                        ? PointTransactionType.creditResolution
                        : PointTransactionType.creditReport),
          )
          .toList();
      final earned = credits.fold<int>(0, (sum, t) => sum + t.amount);
      final lastCreditAt = credits.isEmpty
          ? null
          : credits
                .map((c) => c.createdAt)
                .reduce((a, b) => a.isAfter(b) ? a : b);
      list.add(
        _RankStats(
          user: acc,
          earnedPoints: earned,
          approvedCount: credits.length,
          lastCreditAt: lastCreditAt,
        ),
      );
    }
    list.sort((a, b) {
      final pts = b.earnedPoints.compareTo(a.earnedPoints);
      if (pts != 0) return pts;
      final cnt = b.approvedCount.compareTo(a.approvedCount);
      if (cnt != 0) return cnt;
      if (a.lastCreditAt != null && b.lastCreditAt != null) {
        final dt = a.lastCreditAt!.compareTo(b.lastCreditAt!);
        if (dt != 0) return dt;
      } else if (a.lastCreditAt != null) {
        return -1;
      } else if (b.lastCreditAt != null) {
        return 1;
      }
      return a.user.id.compareTo(b.user.id);
    });
    return list;
  }

  @override
  Future<List<LeaderboardEntry>> getLeaderboard() async {
    final current = await currentUser();
    final stats = _computeRankStats(_data!);
    final entries = <LeaderboardEntry>[];
    var pos = 1;
    for (final item in stats) {
      if (item.user.role == UserRole.admin) continue;
      if (item.earnedPoints <= 0 && item.user.id != current?.id) continue;
      final isMe = item.user.id == current?.id;
      final alias = (item.user.rankingVisible || isMe)
          ? item.user.displayAlias
          : 'Participante #${item.user.id.substring(0, min(4, item.user.id.length))}';
      entries.add(
        LeaderboardEntry(
          rankPosition: pos++,
          publicAlias: alias,
          earnedPoints: item.earnedPoints,
          approvedReportsCount: item.approvedCount,
          isCurrentUser: isMe,
        ),
      );
    }
    return entries;
  }

  @override
  Future<UserWallet> getWallet() async {
    final user = await _requireUser();
    if (user.role == UserRole.admin)
      return UserWallet(
        availableBalance: 0,
        earnedPoints: 0,
        spentPoints: 0,
        refundedPoints: 0,
        pointsPerApprovedReport: _pointsPerReport,
        pointsPerResolvedReport:
            (_data!['pointsPerResolvedReport'] as num?)?.toInt() ??
            defaultPointsPerReport,
      );
    final txs = (_data!['transactions'] as List)
        .map(
          (t) => PointTransaction.fromJson(Map<String, dynamic>.from(t as Map)),
        )
        .where((t) => t.userId == user.id)
        .toList();
    final available = txs.fold<int>(0, (sum, t) => sum + t.amount);
    final earned = txs
        .where(
          (t) =>
              t.type ==
              (user.role == UserRole.partner
                  ? PointTransactionType.creditResolution
                  : PointTransactionType.creditReport),
        )
        .fold<int>(0, (sum, t) => sum + t.amount);
    final spent = txs
        .where((t) => t.type == PointTransactionType.debitRedemption)
        .fold<int>(0, (sum, t) => sum + (-t.amount));
    final refunded = txs
        .where((t) => t.type == PointTransactionType.refundRedemption)
        .fold<int>(0, (sum, t) => sum + t.amount);
    final lb = await getLeaderboard();
    final myEntry = lb.where((e) => e.isCurrentUser).firstOrNull;
    return UserWallet(
      availableBalance: available,
      earnedPoints: earned,
      spentPoints: spent,
      refundedPoints: refunded,
      rankPosition: myEntry?.rankPosition,
      approvedReportsCount: myEntry?.approvedReportsCount ?? 0,
      pointsPerApprovedReport: _pointsPerReport,
      pointsPerResolvedReport:
          (_data!['pointsPerResolvedReport'] as num?)?.toInt() ??
          defaultPointsPerReport,
    );
  }

  @override
  Future<List<PartnerOffer>> listActiveCatalog() async {
    final user = await _requireUser();
    final partners = {
      for (final raw in (_data!['partners'] as List))
        (raw as Map)['id'] as String: PartnerCompany.fromJson(
          Map<String, dynamic>.from(raw),
        ),
    };
    if (user.role == UserRole.partner &&
        !partners.values.any(
          (p) =>
              p.ownerUserId == user.id &&
              p.approvalStatus == PartnerApprovalStatus.approved,
        ))
      return const [];
    final now = DateTime.now().toUtc();
    return (_data!['offers'] as List)
        .map((o) => PartnerOffer.fromJson(Map<String, dynamic>.from(o as Map)))
        .where((o) {
          final p = partners[o.partnerId];
          return p != null &&
              p.approvalStatus == PartnerApprovalStatus.approved &&
              o.audience ==
                  (user.role == UserRole.partner
                      ? RewardAudience.partner
                      : RewardAudience.community) &&
              o.isActive &&
              o.stockRemaining > 0 &&
              o.validUntil.isAfter(now);
        })
        .toList()
      ..sort((a, b) => a.pointsCost.compareTo(b.pointsCost));
  }

  @override
  Future<List<ServiceRedemption>> listMyRedemptions() async {
    final user = await _requireUser();
    if (user.role == UserRole.admin)
      throw const AppFailure('Administradores não podem resgatar recompensas.');
    return (_data!['redemptions'] as List)
        .map(
          (r) =>
              ServiceRedemption.fromJson(Map<String, dynamic>.from(r as Map)),
        )
        .where((r) => r.userId == user.id)
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  @override
  Future<List<ServiceRedemption>> listAllRedemptionsForAdmin() async {
    final user = await _requireUser();
    if (user.role != UserRole.admin) return const [];
    return (_data!['redemptions'] as List)
        .map(
          (r) =>
              ServiceRedemption.fromJson(Map<String, dynamic>.from(r as Map)),
        )
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  @override
  Future<ServiceRedemption> redeemOffer({
    required String offerId,
    required String idempotencyKey,
  }) async {
    final user = await _requireUser();
    if (user.role == UserRole.admin)
      throw const AppFailure('Administradores não podem resgatar recompensas.');
    if (idempotencyKey.trim().isEmpty) {
      throw const AppFailure('Chave de solicitação inválida.');
    }
    return _mutate((data) {
      final redemptions = data['redemptions'] as List;
      final existingRaw = redemptions
          .where(
            (r) =>
                (r as Map)['userId'] == user.id &&
                r['idempotencyKey'] == idempotencyKey,
          )
          .firstOrNull;
      if (existingRaw != null) {
        return ServiceRedemption.fromJson(
          Map<String, dynamic>.from(existingRaw as Map),
        );
      }

      final offers = data['offers'] as List;
      final offerIdx = offers.indexWhere((o) => (o as Map)['id'] == offerId);
      if (offerIdx < 0) throw const AppFailure('Oferta não encontrada.');
      final offer = PartnerOffer.fromJson(
        Map<String, dynamic>.from(offers[offerIdx] as Map),
      );
      if (user.role == UserRole.partner &&
          !(data['partners'] as List)
              .map(
                (p) => PartnerCompany.fromJson(
                  Map<String, dynamic>.from(p as Map),
                ),
              )
              .any(
                (p) =>
                    p.ownerUserId == user.id &&
                    p.approvalStatus == PartnerApprovalStatus.approved,
              ))
        throw const AppFailure(
          'A empresa precisa estar aprovada para resgatar recompensas.',
        );

      final partnerRaw = (data['partners'] as List)
          .where((p) => (p as Map)['id'] == offer.partnerId)
          .firstOrNull;
      if (partnerRaw == null) {
        throw const AppFailure('Empresa parceira não encontrada.');
      }
      final partner = PartnerCompany.fromJson(
        Map<String, dynamic>.from(partnerRaw as Map),
      );
      if (partner.approvalStatus != PartnerApprovalStatus.approved) {
        throw const AppFailure('Esta empresa parceira ainda não foi aprovada.');
      }
      if (offer.audience !=
          (user.role == UserRole.partner
              ? RewardAudience.partner
              : RewardAudience.community))
        throw const AppFailure(
          'Esta recompensa não está disponível para o seu perfil.',
        );
      final now = DateTime.now().toUtc();
      if (!offer.isActive || !offer.validUntil.isAfter(now)) {
        throw const AppFailure('Esta oferta expirou ou foi pausada.');
      }
      if (offer.stockRemaining <= 0) {
        throw const AppFailure('Oferta esgotada.');
      }

      final txs = (data['transactions'] as List)
          .map(
            (t) =>
                PointTransaction.fromJson(Map<String, dynamic>.from(t as Map)),
          )
          .where((t) => t.userId == user.id)
          .toList();
      final balance = txs.fold<int>(0, (sum, t) => sum + t.amount);
      if (balance < offer.pointsCost) {
        throw const AppFailure('Saldo insuficiente para este resgate.');
      }

      final updatedOffer = PartnerOffer(
        id: offer.id,
        partnerId: offer.partnerId,
        companyName: partner.companyName,
        city: partner.city,
        publicRegionLabel: partner.publicRegionLabel,
        partnerAccessibilitySummary: partner.accessibilitySummary,
        title: offer.title,
        description: offer.description,
        pointsCost: offer.pointsCost,
        stockTotal: offer.stockTotal,
        stockRemaining: offer.stockRemaining - 1,
        validUntil: offer.validUntil,
        usageTerms: offer.usageTerms,
        accessibilityInfo: offer.accessibilityInfo,
        isActive: offer.isActive,
      );
      offers[offerIdx] = updatedOffer.toJson();

      final expiresAt =
          offer.validUntil.isBefore(now.add(const Duration(days: 30)))
          ? offer.validUntil
          : now.add(const Duration(days: 30));

      final redemption = ServiceRedemption(
        id: _id(),
        userId: user.id,
        offerId: offer.id,
        partnerId: partner.id,
        offerTitle: offer.title,
        companyName: partner.companyName,
        idempotencyKey: idempotencyKey,
        code: _code(),
        pointsSpent: offer.pointsCost,
        status: RedemptionStatus.active,
        expiresAt: expiresAt,
        createdAt: now,
        usageTerms: offer.usageTerms,
        accessibilityInfo: offer.accessibilityInfo,
      );
      redemptions.add(redemption.toJson());

      (data['transactions'] as List).add(
        PointTransaction(
          id: _id(),
          userId: user.id,
          type: PointTransactionType.debitRedemption,
          amount: -offer.pointsCost,
          redemptionId: redemption.id,
          note: 'Resgate simulado: ${offer.title} (${partner.companyName})',
          createdAt: now,
        ).toJson(),
      );
      return redemption;
    });
  }

  @override
  Future<ServiceRedemption> cancelOrExpireRedemption(
    String redemptionId, {
    bool expired = false,
  }) async {
    final user = await _requireUser();
    return _mutate((data) {
      final redemptions = data['redemptions'] as List;
      final idx = redemptions.indexWhere(
        (r) => (r as Map)['id'] == redemptionId,
      );
      if (idx < 0) throw const AppFailure('Resgate não encontrado.');
      final current = ServiceRedemption.fromJson(
        Map<String, dynamic>.from(redemptions[idx] as Map),
      );
      if (current.userId != user.id && user.role != UserRole.admin) {
        throw const AppFailure(
          'Você não tem permissão para alterar este resgate.',
        );
      }
      if (current.status != RedemptionStatus.active) {
        throw const AppFailure(
          'Somente resgates ativos podem ser cancelados ou estornados.',
        );
      }
      final now = DateTime.now().toUtc();
      final nextStatus = (expired || !current.expiresAt.isAfter(now))
          ? RedemptionStatus.expired
          : RedemptionStatus.cancelled;
      final updated = ServiceRedemption(
        id: current.id,
        userId: current.userId,
        offerId: current.offerId,
        partnerId: current.partnerId,
        offerTitle: current.offerTitle,
        companyName: current.companyName,
        idempotencyKey: current.idempotencyKey,
        code: current.code,
        pointsSpent: current.pointsSpent,
        status: nextStatus,
        expiresAt: current.expiresAt,
        createdAt: current.createdAt,
        cancelledAt: nextStatus == RedemptionStatus.cancelled ? now : null,
        refundedAt: now,
        usageTerms: current.usageTerms,
        accessibilityInfo: current.accessibilityInfo,
      );
      redemptions[idx] = updated.toJson();

      final offers = data['offers'] as List;
      final offerIdx = offers.indexWhere(
        (o) => (o as Map)['id'] == current.offerId,
      );
      if (offerIdx >= 0) {
        final o = PartnerOffer.fromJson(
          Map<String, dynamic>.from(offers[offerIdx] as Map),
        );
        if (o.validUntil.isAfter(now) && o.stockRemaining < o.stockTotal) {
          offers[offerIdx] = PartnerOffer(
            id: o.id,
            partnerId: o.partnerId,
            companyName: o.companyName,
            city: o.city,
            publicRegionLabel: o.publicRegionLabel,
            partnerAccessibilitySummary: o.partnerAccessibilitySummary,
            title: o.title,
            description: o.description,
            pointsCost: o.pointsCost,
            stockTotal: o.stockTotal,
            stockRemaining: o.stockRemaining + 1,
            validUntil: o.validUntil,
            usageTerms: o.usageTerms,
            accessibilityInfo: o.accessibilityInfo,
            isActive: o.isActive,
          ).toJson();
        }
      }

      final txs = data['transactions'] as List;
      final alreadyRefunded = txs.any(
        (t) =>
            (t as Map)['redemptionId'] == current.id &&
            t['type'] == PointTransactionType.refundRedemption.name,
      );
      if (!alreadyRefunded) {
        txs.add(
          PointTransaction(
            id: _id(),
            userId: current.userId,
            type: PointTransactionType.refundRedemption,
            amount: current.pointsSpent,
            redemptionId: current.id,
            note: nextStatus == RedemptionStatus.expired
                ? 'Estorno por expiração do resgate'
                : 'Estorno por cancelamento do resgate',
            createdAt: now,
          ).toJson(),
        );
      }
      return updated;
    });
  }

  @override
  Future<PartnerCompany?> getMyPartnerApplication() async {
    final user = await _requireUser();
    return (_data!['partners'] as List)
        .map(
          (p) => PartnerCompany.fromJson(Map<String, dynamic>.from(p as Map)),
        )
        .where((p) => p.ownerUserId == user.id)
        .firstOrNull;
  }

  @override
  Future<List<PartnerCompany>> listAllPartnersForAdmin() async {
    final user = await _requireUser();
    if (user.role != UserRole.admin) {
      throw const AppFailure(
        'Apenas administradores podem visualizar todas as empresas.',
      );
    }
    return (_data!['partners'] as List)
        .map(
          (p) => PartnerCompany.fromJson(Map<String, dynamic>.from(p as Map)),
        )
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  @override
  Future<List<PartnerOffer>> listMyPartnerOffers() async {
    final mine = await getMyPartnerApplication();
    if (mine == null) return const [];
    return (_data!['offers'] as List)
        .map((o) => PartnerOffer.fromJson(Map<String, dynamic>.from(o as Map)))
        .where((o) => o.partnerId == mine.id)
        .toList();
  }

  @override
  Future<List<PartnerOffer>> listOrganizationRewards() async {
    final user = await _requireUser();
    if (user.role != UserRole.admin) return const [];
    return (_data!['offers'] as List)
        .map((o) => PartnerOffer.fromJson(Map<String, dynamic>.from(o as Map)))
        .toList();
  }

  @override
  Future<PartnerOffer> saveOrganizationReward({
    String? offerId,
    required String partnerId,
    required RewardAudience audience,
    required String title,
    required String description,
    required int pointsCost,
    required int stockTotal,
    required DateTime validUntil,
    required String usageTerms,
    required String accessibilityInfo,
    required bool isActive,
  }) async {
    final user = await _requireUser();
    if (user.role != UserRole.admin)
      throw const AppFailure(
        'Somente administradores podem gerenciar recompensas.',
      );
    final error =
        requiredText(title, min: 3, max: 120) ??
        requiredText(description, min: 10, max: 1000) ??
        requiredText(usageTerms, min: 5, max: 1000) ??
        requiredText(accessibilityInfo, min: 5, max: 500);
    if (error != null || pointsCost <= 0 || stockTotal < 0)
      throw AppFailure(error ?? 'Custo ou estoque inválido.');
    return _mutate((data) {
      final partner = (data['partners'] as List)
          .map(
            (p) => PartnerCompany.fromJson(Map<String, dynamic>.from(p as Map)),
          )
          .where(
            (p) =>
                p.id == partnerId &&
                p.organizationId == user.organizationId &&
                p.approvalStatus == PartnerApprovalStatus.approved,
          )
          .firstOrNull;
      if (partner == null)
        throw const AppFailure(
          'Selecione uma empresa aprovada da organização.',
        );
      final offers = data['offers'] as List;
      final index = offerId == null
          ? -1
          : offers.indexWhere((o) => (o as Map)['id'] == offerId);
      final old = index < 0
          ? null
          : PartnerOffer.fromJson(
              Map<String, dynamic>.from(offers[index] as Map),
            );
      final saved = PartnerOffer(
        id: old?.id ?? _id(),
        partnerId: partner.id,
        companyName: partner.companyName,
        city: partner.city,
        publicRegionLabel: partner.publicRegionLabel,
        partnerAccessibilitySummary: partner.accessibilitySummary,
        title: title.trim(),
        description: description.trim(),
        pointsCost: pointsCost,
        stockTotal: stockTotal,
        stockRemaining: old == null
            ? stockTotal
            : min(old.stockRemaining, stockTotal),
        validUntil: validUntil.toUtc(),
        usageTerms: usageTerms.trim(),
        accessibilityInfo: accessibilityInfo.trim(),
        isActive: isActive,
        audience: audience,
      );
      if (index < 0)
        offers.add(saved.toJson());
      else
        offers[index] = saved.toJson();
      return saved;
    });
  }

  @override
  Future<void> deleteOrganizationReward(String offerId) async {
    final user = await _requireUser();
    if (user.role != UserRole.admin)
      throw const AppFailure(
        'Somente administradores podem excluir recompensas.',
      );
    await _mutate((data) {
      final offers = data['offers'] as List;
      final index = offers.indexWhere((o) => (o as Map)['id'] == offerId);
      if (index < 0) throw const AppFailure('Recompensa não encontrada.');
      final current = PartnerOffer.fromJson(
        Map<String, dynamic>.from(offers[index] as Map),
      );
      offers[index] = PartnerOffer(
        id: current.id,
        partnerId: current.partnerId,
        companyName: current.companyName,
        city: current.city,
        publicRegionLabel: current.publicRegionLabel,
        partnerAccessibilitySummary: current.partnerAccessibilitySummary,
        title: current.title,
        description: current.description,
        pointsCost: current.pointsCost,
        stockTotal: current.stockTotal,
        stockRemaining: current.stockRemaining,
        validUntil: current.validUntil,
        usageTerms: current.usageTerms,
        accessibilityInfo: current.accessibilityInfo,
        isActive: false,
        audience: current.audience,
      ).toJson();
    });
  }

  @override
  Future<List<ServiceRedemption>> listMyPartnerRedemptions() async {
    final mine = await getMyPartnerApplication();
    if (mine == null) return const [];
    return (_data!['redemptions'] as List)
        .map(
          (r) =>
              ServiceRedemption.fromJson(Map<String, dynamic>.from(r as Map)),
        )
        .where((r) => r.partnerId == mine.id)
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  @override
  Future<PartnerCompany> submitPartnerApplication({
    required String companyName,
    required String documentId,
    required String city,
    required String neighborhood,
    required String commercialContact,
    required String responsibleName,
    required String accessibilitySummary,
    String? osmPlaceId,
  }) async {
    final user = await _requireUser();
    final err =
        requiredText(companyName, min: 2, max: 120) ??
        requiredText(documentId, min: 5, max: 30) ??
        requiredText(city, min: 2, max: 80) ??
        requiredText(commercialContact, min: 4, max: 120) ??
        requiredText(responsibleName, min: 2, max: 100);
    if (err != null) throw AppFailure(err);

    return _mutate((data) {
      final partners = data['partners'] as List;
      final existingIdx = partners.indexWhere(
        (p) => (p as Map)['ownerUserId'] == user.id,
      );
      final now = DateTime.now().toUtc();
      final region = neighborhood.trim().isEmpty
          ? city.trim()
          : '${city.trim()} · ${neighborhood.trim()}';
      if (existingIdx >= 0) {
        final existing = PartnerCompany.fromJson(
          Map<String, dynamic>.from(partners[existingIdx] as Map),
        );
        final updated = PartnerCompany(
          id: existing.id,
          organizationId: existing.organizationId,
          ownerUserId: existing.ownerUserId,
          companyName: companyName.trim(),
          documentId: documentId.trim(),
          city: city.trim(),
          neighborhood: neighborhood.trim(),
          publicRegionLabel: region,
          osmPlaceId: osmPlaceId ?? existing.osmPlaceId,
          commercialContact: commercialContact.trim(),
          responsibleName: responsibleName.trim(),
          accessibilitySummary: accessibilitySummary.trim(),
          approvalStatus:
              existing.approvalStatus == PartnerApprovalStatus.rejected
              ? PartnerApprovalStatus.pending
              : existing.approvalStatus,
          reviewNote: existing.approvalStatus == PartnerApprovalStatus.rejected
              ? null
              : existing.reviewNote,
          createdAt: existing.createdAt,
        );
        partners[existingIdx] = updated.toJson();
        return updated;
      }

      final created = PartnerCompany(
        id: _id(),
        organizationId: user.organizationId,
        ownerUserId: user.id,
        companyName: companyName.trim(),
        documentId: documentId.trim(),
        city: city.trim(),
        neighborhood: neighborhood.trim(),
        publicRegionLabel: region,
        osmPlaceId: osmPlaceId,
        commercialContact: commercialContact.trim(),
        responsibleName: responsibleName.trim(),
        accessibilitySummary: accessibilitySummary.trim(),
        approvalStatus: PartnerApprovalStatus.pending,
        createdAt: now,
      );
      partners.add(created.toJson());
      return created;
    });
  }

  @override
  Future<PartnerCompany> reviewPartner({
    required String partnerId,
    required PartnerApprovalStatus decision,
    String note = '',
  }) async {
    final user = await _requireUser();
    if (user.role != UserRole.admin) {
      throw const AppFailure(
        'Apenas administradores podem aprovar ou rejeitar parcerias.',
      );
    }
    return _mutate((data) {
      final partners = data['partners'] as List;
      final idx = partners.indexWhere((p) => (p as Map)['id'] == partnerId);
      if (idx < 0) throw const AppFailure('Solicitação não encontrada.');
      final existing = PartnerCompany.fromJson(
        Map<String, dynamic>.from(partners[idx] as Map),
      );
      final updated = PartnerCompany(
        id: existing.id,
        organizationId: existing.organizationId,
        ownerUserId: existing.ownerUserId,
        companyName: existing.companyName,
        documentId: existing.documentId,
        city: existing.city,
        neighborhood: existing.neighborhood,
        publicRegionLabel: existing.publicRegionLabel,
        osmPlaceId: existing.osmPlaceId,
        commercialContact: existing.commercialContact,
        responsibleName: existing.responsibleName,
        accessibilitySummary: existing.accessibilitySummary,
        approvalStatus: decision,
        reviewNote: note.trim().isEmpty ? null : note.trim(),
        createdAt: existing.createdAt,
      );
      partners[idx] = updated.toJson();

      for (final raw in data['accounts'] as List) {
        final acc = raw as Map;
        if (acc['id'] == existing.ownerUserId && acc['role'] != 'admin') {
          acc['role'] = decision == PartnerApprovalStatus.approved
              ? UserRole.partner.name
              : UserRole.user.name;
          acc['partnerCompanyId'] = decision == PartnerApprovalStatus.approved
              ? existing.id
              : null;
        }
      }
      return updated;
    });
  }

  @override
  Future<PartnerOffer> savePartnerOffer({
    String? offerId,
    required String title,
    required String description,
    required int pointsCost,
    required int stockTotal,
    required DateTime validUntil,
    required String usageTerms,
    required String accessibilityInfo,
    bool isActive = true,
  }) async {
    final user = await _requireUser();
    final err =
        requiredText(title, min: 3, max: 120) ??
        requiredText(description, min: 10, max: 1000) ??
        requiredText(usageTerms, min: 5, max: 1000) ??
        requiredText(accessibilityInfo, min: 5, max: 500);
    if (err != null) throw AppFailure(err);
    if (pointsCost <= 0) throw const AppFailure('Informe um custo positivo.');
    if (stockTotal < 0) throw const AppFailure('Estoque inválido.');

    return _mutate((data) {
      final partnerRaw = (data['partners'] as List)
          .where((p) => (p as Map)['ownerUserId'] == user.id)
          .firstOrNull;
      if (partnerRaw == null) {
        throw const AppFailure('Cadastre sua empresa parceira primeiro.');
      }
      final partner = PartnerCompany.fromJson(
        Map<String, dynamic>.from(partnerRaw as Map),
      );
      if (partner.approvalStatus != PartnerApprovalStatus.approved) {
        throw const AppFailure(
          'A empresa precisa estar aprovada para publicar ofertas.',
        );
      }

      final offers = data['offers'] as List;
      if (offerId != null) {
        final idx = offers.indexWhere((o) => (o as Map)['id'] == offerId);
        if (idx < 0) throw const AppFailure('Oferta não encontrada.');
        final existing = PartnerOffer.fromJson(
          Map<String, dynamic>.from(offers[idx] as Map),
        );
        if (existing.partnerId != partner.id) {
          throw const AppFailure(
            'Você só pode gerenciar ofertas da sua própria empresa.',
          );
        }
        final updated = PartnerOffer(
          id: existing.id,
          partnerId: partner.id,
          companyName: partner.companyName,
          city: partner.city,
          publicRegionLabel: partner.publicRegionLabel,
          partnerAccessibilitySummary: partner.accessibilitySummary,
          title: title.trim(),
          description: description.trim(),
          pointsCost: pointsCost,
          stockTotal: stockTotal,
          stockRemaining: min(stockTotal, existing.stockRemaining),
          validUntil: validUntil.toUtc(),
          usageTerms: usageTerms.trim(),
          accessibilityInfo: accessibilityInfo.trim(),
          isActive: isActive,
        );
        offers[idx] = updated.toJson();
        return updated;
      }

      final created = PartnerOffer(
        id: _id(),
        partnerId: partner.id,
        companyName: partner.companyName,
        city: partner.city,
        publicRegionLabel: partner.publicRegionLabel,
        partnerAccessibilitySummary: partner.accessibilitySummary,
        title: title.trim(),
        description: description.trim(),
        pointsCost: pointsCost,
        stockTotal: stockTotal,
        stockRemaining: stockTotal,
        validUntil: validUntil.toUtc(),
        usageTerms: usageTerms.trim(),
        accessibilityInfo: accessibilityInfo.trim(),
        isActive: isActive,
      );
      offers.add(created.toJson());
      return created;
    });
  }

  @override
  Future<ServiceRedemption> validateRedemptionCode(String code) async {
    final user = await _requireUser();
    final normalizedCode = code.trim().toUpperCase();
    if (normalizedCode.isEmpty) {
      throw const AppFailure('Informe o código de resgate.');
    }
    return _mutate((data) {
      final partnerRaw = (data['partners'] as List)
          .where((p) => (p as Map)['ownerUserId'] == user.id)
          .firstOrNull;
      if (partnerRaw == null) {
        throw const AppFailure(
          'Apenas empresas parceiras aprovadas podem validar códigos.',
        );
      }
      final partner = PartnerCompany.fromJson(
        Map<String, dynamic>.from(partnerRaw as Map),
      );
      if (partner.approvalStatus != PartnerApprovalStatus.approved) {
        throw const AppFailure('Sua empresa ainda não foi aprovada.');
      }

      final redemptions = data['redemptions'] as List;
      final idx = redemptions.indexWhere(
        (r) => ((r as Map)['code'] as String).toUpperCase() == normalizedCode,
      );
      if (idx < 0) throw const AppFailure('Código de resgate não encontrado.');

      final current = ServiceRedemption.fromJson(
        Map<String, dynamic>.from(redemptions[idx] as Map),
      );
      if (current.partnerId != partner.id) {
        throw const AppFailure(
          'Este código pertence a outra empresa parceira.',
        );
      }
      if (current.status == RedemptionStatus.used) {
        throw const AppFailure('Este código já foi utilizado.');
      }
      if (current.status == RedemptionStatus.cancelled) {
        throw const AppFailure(
          'Este resgate foi cancelado e não pode ser validado.',
        );
      }
      final now = DateTime.now().toUtc();
      if (current.status == RedemptionStatus.expired ||
          !current.expiresAt.isAfter(now)) {
        throw const AppFailure('Este código está expirado.');
      }

      final updated = ServiceRedemption(
        id: current.id,
        userId: current.userId,
        offerId: current.offerId,
        partnerId: current.partnerId,
        offerTitle: current.offerTitle,
        companyName: current.companyName,
        idempotencyKey: current.idempotencyKey,
        code: current.code,
        pointsSpent: current.pointsSpent,
        status: RedemptionStatus.used,
        expiresAt: current.expiresAt,
        createdAt: current.createdAt,
        usedAt: now,
        usageTerms: current.usageTerms,
        accessibilityInfo: current.accessibilityInfo,
      );
      redemptions[idx] = updated.toJson();
      return updated;
    });
  }

  @override
  Future<AccessibilityPreferences> getPreferences() async =>
      AccessibilityPreferences.fromJson(
        Map<String, dynamic>.from(_data!['preferences'] as Map),
      );

  @override
  Future<void> savePreferences(AccessibilityPreferences preferences) =>
      _mutate((data) {
        data['preferences'] = preferences.toJson();
      });
}

class _RankStats {
  const _RankStats({
    required this.user,
    required this.earnedPoints,
    required this.approvedCount,
    required this.lastCreditAt,
  });

  final CommunityUser user;
  final int earnedPoints;
  final int approvedCount;
  final DateTime? lastCreditAt;
}
