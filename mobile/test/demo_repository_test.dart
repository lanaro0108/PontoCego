import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponto_cego/core/data/demo_repository.dart';
import 'package:ponto_cego/core/data/local_store.dart';
import 'package:ponto_cego/core/data/models.dart';
import 'package:ponto_cego/core/network/osm_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'support/memory_store.dart';

const draft = NewReport(
  title: 'Desnível na entrada da Praça da Sé',
  description: 'O desnível na guia dificulta o acesso com cadeira de rodas.',
  category: Category.mobility,
  locationId: 'osm-praca-se',
  exactLocationDetail: 'Esquina nordeste próximo ao poste 14',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late MemoryStore store;
  late DemoRepository repository;

  setUp(() async {
    store = MemoryStore();
    repository = DemoRepository(store);
    await repository.initialize();
  });

  test(
    'login valida credenciais e preserva sessão após reinicializar',
    () async {
      await expectLater(
        repository.signIn(demoEmail, 'senha errada'),
        throwsA(isA<AppFailure>()),
      );
      final user = await repository.signIn(
        '  COMUNIDADE@PONTOCEGO.DEMO ',
        demoPassword,
      );
      final restarted = DemoRepository(store);
      await restarted.initialize();
      expect((await restarted.currentUser())!.id, user.id);
      expect(store.value, isNot(contains(demoPassword)));
      expect(
        (jsonDecode(store.value!)['accounts'] as List).first['salt'],
        isNotEmpty,
      );
    },
  );

  test(
    'migra exemplo resolvido sem empresa para fora da fila de validação',
    () async {
      final data = jsonDecode(store.value!) as Map<String, dynamic>;
      data['schema'] = 2;
      final reports = data['reports'] as List;
      final index = reports.indexWhere(
        (raw) => (raw as Map)['id'] == 'example-path',
      );
      final example = Map<String, dynamic>.from(reports[index] as Map);
      example['resolutionValidated'] = false;
      reports[index] = example;
      store.value = jsonEncode(data);

      final migrated = DemoRepository(store);
      await migrated.initialize();
      expect((jsonDecode(store.value!) as Map)['schema'], 3);

      await migrated.signIn(demoAdminEmail, demoPassword);
      expect(
        (await migrated.getReport('example-path'))!.resolutionValidated,
        isTrue,
      );
      expect(
        (await migrated.getLeaderboard()).any(
          (entry) => entry.publicAlias == 'Coordenação',
        ),
        isFalse,
      );
      await expectLater(
        migrated.validateResolution('example-path'),
        throwsA(isA<AppFailure>()),
      );
    },
  );

  test('cadastro local valida dados e impede e-mail duplicado', () async {
    await expectLater(
      repository.signUp('A', 'invalid', '123'),
      throwsA(isA<AppFailure>()),
    );
    final user = await repository.signUp(
      'Marina Lima',
      'marina@example.test',
      'Senha12345',
    );
    expect((await repository.currentUser())!.id, user.id);
    expect(
      (await repository.listReports()).where((r) => r.authorId == user.id),
      isEmpty,
    );
    await expectLater(
      repository.signUp('Outra Marina', 'MARINA@example.test', 'Senha12345'),
      throwsA(isA<AppFailure>()),
    );
  });

  test(
    'criação, autoria, privacidade, histórico e persistência real do adaptador',
    () async {
      SharedPreferences.setMockInitialValues({});
      final first = DemoRepository(PreferencesStore());
      await first.initialize();
      final user = await first.signIn(demoEmail, demoPassword);
      final report = await first.createReport(draft);
      expect(report.moderationStatus, ModerationStatus.pending);
      expect(report.expectedPoints, defaultPointsPerReport);
      expect(report.exactLocationDetail, draft.exactLocationDetail);

      final second = DemoRepository(PreferencesStore());
      await second.initialize();
      final loaded = await second.getReport(report.id);
      expect(loaded!.authorId, user.id);
      expect(loaded.organizationId, demoOrganizationId);
      expect(loaded.status, ReportStatus.open);
      expect(loaded.moderationStatus, ModerationStatus.pending);
      expect(loaded.updates.single.note, contains('nenhum envio'));
      expect((await second.listReports()).length, 4);

      // Outro usuário comum não vê relato pendente nem localização exata de terceiros.
      final peer = await second.signIn('lucas@pontocego.demo', demoPassword);
      final peerReports = await second.listReports();
      expect(peerReports.any((r) => r.id == report.id), isFalse);
      final anaApproved = peerReports.firstWhere((r) => r.id == 'example-sign');
      expect(anaApproved.canViewPrivateDetails(peer), isFalse);
      expect(anaApproved.exactLocationDetail, isNull);
    },
  );

  test('comunidade edita todos os campos somente antes da verificação', () async {
    final user = await repository.signIn(demoEmail, demoPassword);
    final report = await repository.createReport(draft);
    final edited = NewReport(
      title: 'Rampa bloqueada na Avenida Paulista',
      description:
          'Uma estrutura impede a passagem segura de pessoas com mobilidade reduzida.',
      category: Category.access,
      locationId: demoLocations[1].id,
      location: demoLocations[1],
      exactLocationDetail: 'Em frente ao portão principal',
      photoBase64: base64Encode([1, 2, 3]),
    );

    await repository.updateOwnPendingReport(
      report.id,
      edited,
      removePhoto: false,
    );
    var updated = await repository.getReport(report.id);
    expect(updated!.title, edited.title);
    expect(updated.description, edited.description);
    expect(updated.category, edited.category);
    expect(updated.locationId, edited.locationId);
    expect(updated.exactLocationDetail, edited.exactLocationDetail);
    expect(updated.photoBase64, edited.photoBase64);
    expect(updated.updates.last.actorId, user.id);

    final withoutPhoto = NewReport(
      title: edited.title,
      description: edited.description,
      category: edited.category,
      locationId: edited.locationId,
      location: edited.location,
      exactLocationDetail: edited.exactLocationDetail,
    );
    await repository.updateOwnPendingReport(
      report.id,
      withoutPhoto,
      removePhoto: true,
    );
    updated = await repository.getReport(report.id);
    expect(updated!.photoBase64, isNull);

    await repository.signIn(demoAdminEmail, demoPassword);
    await repository.moderateReport(
      reportId: report.id,
      moderationStatus: ModerationStatus.approved,
    );
    await repository.signIn(demoEmail, demoPassword);
    await expectLater(
      repository.updateOwnPendingReport(report.id, edited, removePhoto: false),
      throwsA(isA<AppFailure>()),
    );
  });

  test(
    'filtros combinam título sem acentos, local, status, categoria e autoria',
    () async {
      final user = await repository.signIn(demoEmail, demoPassword);
      await repository.createReport(draft);
      final reports = await repository.listReports();
      expect(
        ReportFilter(
          query: 'DESNIVEL',
          status: ReportStatus.open,
          moderationStatus: ModerationStatus.pending,
          category: Category.mobility,
          locationId: 'osm-praca-se',
        ).apply(reports, viewer: user).single.title,
        draft.title,
      );
      expect(
        ReportFilter(query: 'praca').apply(reports, viewer: user).length,
        2,
      );
      expect(
        ReportFilter(authorId: user.id).apply(reports, viewer: user).length,
        2,
      );
      expect(
        const ReportFilter(
          status: ReportStatus.resolved,
          query: 'paulista',
        ).apply(reports).length,
        0,
      );
      expect(await repository.getReport('not-a-report'), isNull);
    },
  );

  test('não permite operação sem sessão ou local inválido', () async {
    await expectLater(repository.listReports(), throwsA(isA<AppFailure>()));
    await expectLater(
      repository.createReport(draft),
      throwsA(isA<AppFailure>()),
    );
    await repository.signIn(demoEmail, demoPassword);
    await expectLater(
      repository.createReport(
        const NewReport(
          title: 'Um relato de teste',
          description: 'Descrição de uma barreira observada.',
          category: Category.other,
          locationId: 'other-organization',
        ),
      ),
      throwsA(isA<AppFailure>()),
    );
  });

  test('falha ao gravar preserva dados e permite tentar novamente', () async {
    await repository.signIn(demoEmail, demoPassword);
    final before = store.value;
    store.fail = true;
    await expectLater(
      repository.createReport(draft),
      throwsA(isA<AppFailure>()),
    );
    expect(store.value, before);
    expect((await repository.listReports()).length, 3);
    store.fail = false;
    await repository.createReport(draft);
    expect((await repository.listReports()).length, 4);
  });

  test(
    'ciclo completo: relato -> moderação aprova uma vez -> ranking -> resgate -> validação única e estorno',
    () async {
      // 1. Usuário registra barreira
      final ana = await repository.signIn(demoEmail, demoPassword);
      final initialWallet = await repository.getWallet();
      expect(initialWallet.availableBalance, 50);
      expect(initialWallet.earnedPoints, 50);
      expect(initialWallet.rankPosition, 2); // Lucas (earlier) > Ana > Bia

      final created = await repository.createReport(draft);
      expect(created.moderationStatus, ModerationStatus.pending);

      // 2. Moderador aprova (inclusive com chamadas repetidas/paralelas: credita UMA única vez)
      await repository.signIn(demoAdminEmail, demoPassword);
      await Future.wait([
        repository.moderateReport(
          reportId: created.id,
          moderationStatus: ModerationStatus.approved,
          resolutionStatus: ReportStatus.review,
        ),
        repository.moderateReport(
          reportId: created.id,
          moderationStatus: ModerationStatus.approved,
        ),
      ]);

      // 3. Verifica saldo, ranking e desempate atualizado
      await repository.signIn(demoEmail, demoPassword);
      final updatedWallet = await repository.getWallet();
      expect(updatedWallet.earnedPoints, 100);
      expect(updatedWallet.availableBalance, 100);
      expect(updatedWallet.rankPosition, 1);

      final txs = await repository.listPointTransactions();
      expect(txs.where((t) => t.reportId == created.id).length, 1);

      // 4. Usuário resgata serviço (80 pts) e idempotência impede cobrança dupla
      final offers = await repository.listActiveCatalog();
      final oficina = offers.firstWhere((o) => o.pointsCost == 80);
      final r1 = await repository.redeemOffer(
        offerId: oficina.id,
        idempotencyKey: 'key-1',
      );
      final r1Retry = await repository.redeemOffer(
        offerId: oficina.id,
        idempotencyKey: 'key-1',
      );
      expect(r1Retry.id, r1.id);
      expect(r1Retry.code, r1.code);

      // Resgate reduz saldo disponível, mas NÃO reduz pontos do ranking
      final afterRedeemWallet = await repository.getWallet();
      expect(afterRedeemWallet.availableBalance, 20);
      expect(afterRedeemWallet.earnedPoints, 100);
      expect(afterRedeemWallet.rankPosition, 1);

      // 5. Empresa parceira valida código uma única vez; reutilização falha
      await repository.signIn(demoPartnerEmail, demoPassword);
      final validated = await repository.validateRedemptionCode(r1.code);
      expect(validated.status, RedemptionStatus.used);
      await expectLater(
        repository.validateRedemptionCode(r1.code),
        throwsA(isA<AppFailure>()),
      );

      // 6. Cancelamento com estorno em outro resgate
      await repository.signIn(demoEmail, demoPassword);
      final kit = offers.firstWhere((o) => o.pointsCost == 20);
      final r2 = await repository.redeemOffer(
        offerId: kit.id,
        idempotencyKey: 'key-2',
      );
      expect((await repository.getWallet()).availableBalance, 0);
      final refunded = await repository.cancelOrExpireRedemption(r2.id);
      expect(refunded.status, RedemptionStatus.cancelled);
      expect((await repository.getWallet()).availableBalance, 20);
      expect(ana.id, 'demo-community');
    },
  );

  test(
    'relatos duplicados, saldo insuficiente, oferta esgotada e resgates simultâneos',
    () async {
      final ana = await repository.signIn(demoEmail, demoPassword);
      // Saldo inicial de Ana é 50 pts.
      final duplicateReport = await repository.createReport(draft);
      await repository.signIn(demoAdminEmail, demoPassword);
      await repository.moderateReport(
        reportId: duplicateReport.id,
        moderationStatus: ModerationStatus.duplicate,
        duplicateOfReportId: 'example-entry',
      );

      await repository.signIn(demoEmail, demoPassword);
      expect((await repository.getWallet()).availableBalance, 50);

      // Saldo insuficiente para oferta de 80 pts
      final offers = await repository.listActiveCatalog();
      final expensive = offers.firstWhere((o) => o.pointsCost == 80);
      await expectLater(
        repository.redeemOffer(
          offerId: expensive.id,
          idempotencyKey: 'k-insuf',
        ),
        throwsA(isA<AppFailure>()),
      );

      // Resgates simultâneos de 30 pts com saldo de 50 pts: apenas 1 pode ter sucesso!
      final cafe = offers.firstWhere((o) => o.pointsCost == 30);
      final results = await Future.wait([
        repository
            .redeemOffer(offerId: cafe.id, idempotencyKey: 'sim-1')
            .then<Object>((v) => v, onError: (Object e) => e),
        repository
            .redeemOffer(offerId: cafe.id, idempotencyKey: 'sim-2')
            .then<Object>((v) => v, onError: (Object e) => e),
      ]);
      expect(results.whereType<ServiceRedemption>().length, 1);
      expect(results.whereType<AppFailure>().length, 1);
      expect((await repository.getWallet()).availableBalance, 20);

      // Oferta com estoque 1: primeiro resgate esgota, segundo falha
      final kit = offers.firstWhere((o) => o.pointsCost == 20);
      await repository.redeemOffer(offerId: kit.id, idempotencyKey: 'stock-1');
      await expectLater(
        repository.redeemOffer(offerId: kit.id, idempotencyKey: 'stock-2'),
        throwsA(isA<AppFailure>()),
      );
      expect(ana.id, 'demo-community');
    },
  );

  test(
    'isolamento entre empresas parceiras e aprovação de nova empresa',
    () async {
      // Ana resgata oferta do Café Inclusivo Paulista
      await repository.signIn(demoEmail, demoPassword);
      final offers = await repository.listActiveCatalog();
      final cafe = offers.firstWhere((o) => o.pointsCost == 30);
      final redemption = await repository.redeemOffer(
        offerId: cafe.id,
        idempotencyKey: 'iso-1',
      );

      // Lucas solicita/tem empresa pendente; admin aprova Lucas
      await repository.signIn(demoAdminEmail, demoPassword);
      final allPartners = await repository.listAllPartnersForAdmin();
      final livraria = allPartners.firstWhere(
        (p) => p.id == 'partner-livraria-luz',
      );
      await repository.reviewPartner(
        partnerId: livraria.id,
        decision: PartnerApprovalStatus.approved,
      );

      // Lucas (agora parceiro aprovado da Livraria) NÃO pode validar código do Café nem editar oferta do Café
      await repository.signIn('lucas@pontocego.demo', demoPassword);
      await expectLater(
        repository.validateRedemptionCode(redemption.code),
        throwsA(isA<AppFailure>()),
      );
      await expectLater(
        repository.savePartnerOffer(
          offerId: cafe.id,
          title: 'Tentativa indevida',
          description: 'Descrição de tentativa de edição cruzada.',
          pointsCost: 10,
          stockTotal: 5,
          validUntil: DateTime.now().toUtc().add(const Duration(days: 10)),
          usageTerms: 'Termos de teste.',
          accessibilityInfo: 'Acessibilidade de teste.',
        ),
        throwsA(isA<AppFailure>()),
      );
    },
  );

  test('OpenStreetMap Nominatim consulta e fallback offline', () async {
    final dio = Dio();
    dio.httpClientAdapter = _FakeOsmAdapter([
      {
        'osm_type': 'way',
        'osm_id': 12345,
        'name': 'MASP',
        'display_name': 'MASP, Avenida Paulista, Bela Vista, São Paulo, Brasil',
        'lat': '-23.5614',
        'lon': '-46.6558',
        'address': {'city': 'São Paulo', 'suburb': 'Bela Vista'},
      },
    ]);
    final osm = OsmPlaceService(dio: dio);
    final result = await osm.search('MASP Paulista');
    expect(result.fromLiveApi, isTrue);
    expect(result.locations.single.osmPlaceId, 'osm-way-12345');
    expect(result.locations.single.room, contains('OpenStreetMap'));

    // Fallback offline quando adapter falha
    final failingDio = Dio();
    failingDio.httpClientAdapter = _FailingOsmAdapter();
    final offlineOsm = OsmPlaceService(dio: failingDio);
    final fallback = await offlineOsm.search('Paulista');
    expect(fallback.fromLiveApi, isFalse);
    expect(fallback.locations, isNotEmpty);
  });

  test('preferências, logout e nova sessão preservam os relatos', () async {
    await repository.signIn(demoEmail, demoPassword);
    final report = await repository.createReport(draft);
    await repository.savePreferences(
      const AccessibilityPreferences(
        highContrast: true,
        reduceMotion: true,
        largeText: true,
      ),
    );
    await repository.signOut();
    final restarted = DemoRepository(store);
    await restarted.initialize();
    expect(await restarted.currentUser(), isNull);
    final prefs = await restarted.getPreferences();
    expect(prefs.reduceMotion, isTrue);
    expect(prefs.largeText, isTrue);
    await restarted.signIn(demoEmail, demoPassword);
    expect(await restarted.getReport(report.id), isNotNull);
  });

  test(
    'dados ilegíveis não são apagados nem substituídos pelos exemplos',
    () async {
      store.value = 'broken data';
      final writes = store.writes;
      await expectLater(
        DemoRepository(store).initialize(),
        throwsA(isA<AppFailure>()),
      );
      expect(store.value, 'broken data');
      expect(store.writes, writes);
    },
  );
  test(
    'company points require admin validation and reward categories stay separate',
    () async {
      final user = await repository.signIn(demoEmail, demoPassword);
      final communityCatalog = await repository.listActiveCatalog();
      expect(
        communityCatalog.every((r) => r.audience == RewardAudience.community),
        isTrue,
      );
      final partnerReward = (jsonDecode(store.value!)['offers'] as List)
          .map(
            (r) => PartnerOffer.fromJson(Map<String, dynamic>.from(r as Map)),
          )
          .firstWhere((r) => r.audience == RewardAudience.partner);
      await expectLater(
        repository.redeemOffer(
          offerId: partnerReward.id,
          idempotencyKey: 'wrong-audience',
        ),
        throwsA(isA<AppFailure>()),
      );

      await repository.signIn(demoAdminEmail, demoPassword);
      await repository.assignReport('example-sign', 'partner-cafe-paulista');
      await repository.setReportPriority('example-sign', ReportPriority.urgent);
      await repository.signIn(demoPartnerEmail, demoPassword);
      expect(
        (await repository.getReport('example-sign'))!.priority,
        ReportPriority.urgent,
      );
      expect(
        (await repository.listActiveCatalog()).every(
          (r) => r.audience == RewardAudience.partner,
        ),
        isTrue,
      );
      await expectLater(
        repository.createReport(draft),
        throwsA(isA<AppFailure>()),
      );
      await repository.updateAssignedReport(
        'example-sign',
        ReportStatus.progress,
        'Team started work.',
      );
      await repository.updateAssignedReport(
        'example-sign',
        ReportStatus.resolved,
        'The barrier was removed.',
      );
      expect((await repository.getWallet()).availableBalance, 0);

      await repository.signIn(demoAdminEmail, demoPassword);
      expect(await repository.validateResolution('example-sign'), isTrue);
      expect(await repository.validateResolution('example-sign'), isFalse);
      await repository.signIn(demoPartnerEmail, demoPassword);
      expect(
        (await repository.getWallet()).availableBalance,
        defaultPointsPerReport,
      );
      final companyOffer = (await repository.listActiveCatalog()).singleWhere(
        (r) => r.audience == RewardAudience.partner,
      );
      await repository.redeemOffer(
        offerId: companyOffer.id,
        idempotencyKey: 'partner-reward',
      );
      expect(
        (await repository.getWallet()).availableBalance,
        defaultPointsPerReport - companyOffer.pointsCost,
      );

      await repository.signIn(demoAdminEmail, demoPassword);
      expect((await repository.getWallet()).availableBalance, 0);
      await expectLater(
        repository.createReport(draft),
        throwsA(isA<AppFailure>()),
      );
      expect(user.role, UserRole.user);
    },
  );

  test(
    'partner signup remains pending and only an admin can create another admin',
    () async {
      final newUser = await repository.signUpPartner(
        name: 'Lucas Test',
        email: 'lucas.test@example.test',
        password: 'Senha12345',
        companyName: 'Test Company',
        documentId: '12.345.678/0001-22',
        city: 'Santos',
        commercialContact: 'contact@example.test',
        accessibilitySummary: 'Accessible service.',
      );
      expect(newUser!.role, UserRole.user);
      final application = await repository.getMyPartnerApplication();
      expect(application!.approvalStatus, PartnerApprovalStatus.pending);
      await expectLater(
        repository.createAdminAccount(
          'Unauthorized Admin',
          'x@example.test',
          'Senha12345',
        ),
        throwsA(isA<AppFailure>()),
      );
      await repository.signIn(demoAdminEmail, demoPassword);
      await repository.reviewPartner(
        partnerId: application.id,
        decision: PartnerApprovalStatus.approved,
      );
      await repository.createAdminAccount(
        'New Admin',
        'admin.new@example.test',
        'Senha12345',
      );
      final promoted = await repository.signIn(
        'admin.new@example.test',
        'Senha12345',
      );
      expect(promoted.role, UserRole.admin);
    },
  );
}

class _FakeOsmAdapter implements HttpClientAdapter {
  _FakeOsmAdapter(this.payload);
  final List<Map<String, dynamic>> payload;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromString(
      jsonEncode(payload),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }
}

class _FailingOsmAdapter implements HttpClientAdapter {
  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    throw DioException.connectionError(
      requestOptions: options,
      reason: 'Offline',
    );
  }
}
