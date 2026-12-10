import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ponto_cego/app/app.dart';
import 'package:ponto_cego/app/app_controller.dart';
import 'package:ponto_cego/app/router.dart';
import 'package:ponto_cego/core/data/demo_repository.dart';
import 'package:ponto_cego/core/data/models.dart';
import 'support/memory_store.dart';

Future<AppController> openApp(
  WidgetTester tester,
  MemoryStore store, {
  bool authenticated = false,
}) async {
  final app = (await tester.runAsync(() async {
    final app = AppController(DemoRepository(store));
    await app.initialize();
    if (authenticated) await app.login(demoEmail, demoPassword);
    return app;
  }))!;
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [appControllerProvider.overrideWith((ref) => app)],
      child: const PontoCegoApp(),
    ),
  );
  await tester.pumpAndSettle();
  return app;
}

Future<void> tap(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      300,
      scrollable: find
          .byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.down,
          )
          .last,
      maxScrolls: 25,
    );
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> waitForOperation(
  WidgetTester tester,
  Finder button,
  bool Function() done,
) async {
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  for (var i = 0; i < 400 && !done(); i++) {
    await tester.pump(const Duration(milliseconds: 20));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 2)),
    );
  }
  await tester.pumpAndSettle();
  expect(done(), isTrue);
}

void main() {
  testWidgets('admin vê pontuações atualizadas e confirmação ao salvar', (
    tester,
  ) async {
    final app = await openApp(tester, MemoryStore());
    await tester.runAsync(() => app.login(demoAdminEmail, demoPassword));
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(PontoCegoApp));
    ProviderScope.containerOf(context).read(routerProvider).go('/admin');
    await tester.pumpAndSettle();

    await tap(tester, find.text('Pontuação da comunidade'));
    await tester.enterText(find.byType(TextField).first, '111');

    await waitForOperation(
      tester,
      find.widgetWithText(FilledButton, 'Salvar pontuação').first,
      () => app.wallet.pointsPerApprovedReport == 111,
    );
    expect(find.text('111 pts por relato aprovado'), findsOneWidget);
    expect(
      find.text('Pontuação por relato atualizada para 111 pts.'),
      findsOneWidget,
    );

    await tap(tester, find.text('Pontuação das empresas'));
    await tester.enterText(find.byType(TextField).last, '123');
    await waitForOperation(
      tester,
      find.widgetWithText(FilledButton, 'Salvar pontuação').last,
      () => app.wallet.pointsPerResolvedReport == 123,
    );
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('123 pts por conclusão validada'), findsOneWidget);
    expect(
      find.text('Pontuação por conclusão validada atualizada para 123 pts.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('alterar apelido do ranking mantém navegação utilizável', (
    tester,
  ) async {
    final app = await openApp(tester, MemoryStore(), authenticated: true);
    final context = tester.element(find.byType(PontoCegoApp));
    ProviderScope.containerOf(context).read(routerProvider).go('/profile');
    await tester.pumpAndSettle();

    await tap(tester, find.text('Apelido público no ranking'));
    await tester.enterText(
      find.byType(TextField).last,
      'Ana Mendes atualizada',
    );
    await waitForOperation(
      tester,
      find.widgetWithText(FilledButton, 'Salvar'),
      () => app.user?.publicAlias == 'Ana Mendes atualizada',
    );

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Perfil'), findsOneWidget);
    expect(app.user?.publicAlias, 'Ana Mendes atualizada');
    expect(tester.takeException(), isNull);
  });

  testWidgets('cadastro de empresa pendente não mistura ações da comunidade', (
    tester,
  ) async {
    final app = await openApp(tester, MemoryStore());
    await tester.runAsync(
      () => app.registerPartner(
        name: 'Empresa de teste',
        email: 'empresa.teste@example.test',
        password: 'Senha12345',
        companyName: 'Empresa de teste',
        documentId: '12.345.678/0001-90',
        city: 'São Paulo',
        commercialContact: 'contato@example.test',
        accessibilitySummary: 'Atendimento acessível.',
      ),
    );
    await tester.pumpAndSettle();

    expect(app.user?.role, UserRole.user);
    expect(app.isPartnerApplicationPending, isTrue);
    expect(find.textContaining('Sua solicitação'), findsOneWidget);
    expect(find.text('Registrar barreira'), findsNothing);
    expect(find.text('Solicitação de empresa em análise'), findsOneWidget);
    expect(find.text('Benefícios'), findsNothing);
    expect(find.text('Meus relatos'), findsNothing);
    expect(tester.takeException(), isNull);

    final context = tester.element(find.byType(PontoCegoApp));
    ProviderScope.containerOf(context).read(routerProvider).go('/profile');
    await tester.pumpAndSettle();
    expect(find.textContaining('Empresa em análise'), findsOneWidget);
    expect(find.text('Apelido público no ranking'), findsNothing);
    expect(find.text('Ranking e extrato de pontos'), findsNothing);
    expect(find.text('Comunidade'), findsNothing);

    await tap(tester, find.text('Acompanhar solicitação da empresa'));
    expect(find.text('Cadastro em análise'), findsOneWidget);
    expect(
      find.text('As funções da empresa ficam indisponíveis.'),
      findsNothing,
    );
    expect(
      find.textContaining('as funções da empresa ficam indisponíveis'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('erro ao criar conta de empresa permite corrigir e reenviar', (
    tester,
  ) async {
    final app = await openApp(tester, MemoryStore());
    final context = tester.element(find.byType(PontoCegoApp));
    ProviderScope.containerOf(
      context,
    ).read(routerProvider).go('/register/partner');
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Empresa de teste');
    await tester.enterText(fields.at(1), 'Empresa de teste');
    await tester.enterText(fields.at(2), '12.345.678/0001-90');
    await tester.enterText(fields.at(3), 'São Paulo');
    await tester.enterText(fields.at(4), 'contato@example.test');
    await tester.enterText(fields.at(5), 'Atendimento acessível.');
    await tester.enterText(fields.at(6), demoEmail);
    await tester.enterText(fields.at(7), 'Senha');
    await tap(tester, find.byType(FilledButton).first);

    expect(
      find.text('Use 8 caracteres ou mais, com letras e números.'),
      findsOneWidget,
    );
    expect(app.user, isNull);
    await tester.enterText(fields.at(7), 'Senha12345');
    await waitForOperation(
      tester,
      find.byType(FilledButton).first,
      () =>
          find.textContaining('já tem um cadastro local').evaluate().isNotEmpty,
    );
    expect(find.textContaining('já tem um cadastro local'), findsOneWidget);
    expect(app.user, isNull);
    await tester.enterText(fields.at(7), 'Senha54321');
    expect(
      tester.widget<TextFormField>(fields.at(7)).controller!.text,
      'Senha54321',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('informa que VLibras ainda não está integrado ao app nativo', (
    tester,
  ) async {
    await openApp(tester, MemoryStore(), authenticated: true);
    final context = tester.element(find.byType(PontoCegoApp));
    ProviderScope.containerOf(context).read(routerProvider).go('/profile');
    await tester.pumpAndSettle();

    final notice = find.textContaining(
      'No aplicativo Android/iOS, essa integração ainda não está disponível.',
    );
    await tester.scrollUntilVisible(
      notice,
      300,
      scrollable: find
          .byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.down,
          )
          .last,
    );
    expect(notice, findsOneWidget);
  });

  testWidgets('atualiza relato da empresa sem recriar a raiz da navegaÃ§Ã£o', (
    tester,
  ) async {
    final app = await openApp(tester, MemoryStore());
    await tester.runAsync(() => app.login(demoPartnerEmail, demoPassword));
    await tester.pumpAndSettle();
    expect(app.user?.role, UserRole.partner);

    expect(find.text('Parceria'), findsOneWidget);
    expect(find.text('Benefícios'), findsNothing);
    expect(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.byType(NavigationDestination),
      ),
      findsNWidgets(5),
    );
    await tap(
      tester,
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Parceria'),
      ),
    );
    expect(find.textContaining('Barreiras atribu'), findsOneWidget);
    expect(find.text('Desnível no acesso à Avenida Paulista'), findsOneWidget);

    await tap(tester, find.byType(FilledButton).first);
    await tester.enterText(
      find.byType(TextField).last,
      'Company completed the adjustment.',
    );
    await tap(tester, find.widgetWithText(FilledButton, 'Salvar'));

    for (
      var i = 0;
      i < 100 && app.report('example-entry')?.status != ReportStatus.resolved;
      i++
    ) {
      await tester.pump(const Duration(milliseconds: 20));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 2)),
      );
    }
    await tester.pumpAndSettle();

    expect(app.report('example-entry')?.status, ReportStatus.resolved);
    expect(find.textContaining('Resolvida'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empresa e admin não recebem ações de criação da comunidade', (
    tester,
  ) async {
    final app = await openApp(tester, MemoryStore());
    final context = tester.element(find.byType(PontoCegoApp));
    final router = ProviderScope.containerOf(context).read(routerProvider);

    await tester.runAsync(() => app.login(demoPartnerEmail, demoPassword));
    await tester.pumpAndSettle();
    expect(find.text('Registrar barreira'), findsNothing);
    expect(find.text('Meus relatos'), findsNothing);

    router.go('/mine');
    await tester.pumpAndSettle();
    expect(find.text('Ocorrências'), findsWidgets);
    expect(
      find.text('Ocorrências comunitárias com privacidade preservada.'),
      findsOneWidget,
    );
    expect(
      app.reports.any(
        (report) => report.title == 'Sinalização de orientação ausente',
      ),
      isTrue,
    );

    await tester.runAsync(() => app.login(demoAdminEmail, demoPassword));
    await tester.pumpAndSettle();
    router.go('/home');
    await tester.pumpAndSettle();
    expect(find.text('Registrar barreira'), findsNothing);
    expect(find.text('Meus relatos'), findsNothing);
    expect(find.text('Ranking'), findsOneWidget);
    expect(find.text('Moderação'), findsOneWidget);
    expect(find.text('Benefícios'), findsNothing);
    expect(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.byType(NavigationDestination),
      ),
      findsNWidgets(5),
    );

    await tap(
      tester,
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Ranking'),
      ),
    );
    expect(find.text('Sua posição privada'), findsNothing);
    expect(find.text('Coordenação (você)'), findsNothing);
    expect(find.text('Ranking da organização'), findsOneWidget);
    await tap(
      tester,
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Moderação'),
      ),
    );
    expect(find.text('Moderação e gestão'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('admin valida conclusão e a remove da fila', (tester) async {
    final app = await openApp(tester, MemoryStore());
    await tester.runAsync(() async {
      await app.login(demoPartnerEmail, demoPassword);
      await app.updateAssignedReport(
        'example-entry',
        ReportStatus.resolved,
        'A equipe removeu a barreira.',
      );
      await app.login(demoAdminEmail, demoPassword);
    });
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(PontoCegoApp));
    ProviderScope.containerOf(context).read(routerProvider).go('/admin');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Conclusões para validar'),
      240,
      scrollable: find
          .byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.down,
          )
          .last,
    );
    expect(find.text('Conclusões para validar'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Validar'), findsOneWidget);

    await waitForOperation(
      tester,
      find.widgetWithText(FilledButton, 'Validar'),
      () => app.report('example-entry')?.resolutionValidated == true,
    );
    expect(find.widgetWithText(FilledButton, 'Validar'), findsNothing);
    await tap(tester, find.text('Recompensas por categoria'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('comunidade edita todos os dados do relato pendente', (
    tester,
  ) async {
    final app = await openApp(tester, MemoryStore(), authenticated: true);
    final report = (await tester.runAsync(
      () => app.create(
        NewReport(
          title: 'Rampa bloqueada na Praça da Sé',
          description:
              'Uma estrutura impede a passagem segura de pessoas com mobilidade reduzida.',
          category: Category.mobility,
          locationId: demoLocations[0].id,
          location: demoLocations[0],
          exactLocationDetail: 'Ao lado da entrada norte',
        ),
      ),
    ))!;
    final context = tester.element(find.byType(PontoCegoApp));
    ProviderScope.containerOf(
      context,
    ).read(routerProvider).go('/reports/${report.id}');
    await tester.pumpAndSettle();

    await tap(tester, find.text('Editar enquanto pendente'));
    expect(find.text('Editar relato'), findsOneWidget);
    await tester.enterText(
      find.byType(TextFormField).at(0),
      'Acesso bloqueado na Avenida Paulista',
    );
    await tester.enterText(
      find.byType(TextFormField).at(1),
      'Em frente ao número 120',
    );
    await tester.enterText(
      find.byType(TextFormField).at(2),
      'Uma estrutura bloqueia a passagem de cadeirantes na calçada.',
    );
    await tap(tester, find.byType(DropdownButtonFormField<Category>));
    await tap(tester, find.text('Acesso').last);
    await tap(tester, find.textContaining('Praça da Sé'));
    await tap(tester, find.text('Avenida Paulista · MASP (OpenStreetMap)'));
    await tap(tester, find.text('Revisar alterações'));

    await waitForOperation(
      tester,
      find.widgetWithText(FilledButton, 'Salvar alterações'),
      () =>
          app.report(report.id)?.title ==
          'Acesso bloqueado na Avenida Paulista',
    );

    final updated = app.report(report.id)!;
    expect(updated.category, Category.access);
    expect(updated.locationId, demoLocations[1].id);
    expect(updated.exactLocationDetail, 'Em frente ao número 120');
    expect(
      updated.description,
      'Uma estrutura bloqueia a passagem de cadeirantes na calçada.',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('encaminhar remove o relato da fila administrativa', (
    tester,
  ) async {
    final app = await openApp(tester, MemoryStore(), authenticated: true);
    final report = (await tester.runAsync(
      () => app.create(
        NewReport(
          title: 'Obstrução na travessia da Sé',
          description:
              'Materiais de obra bloqueiam a faixa de circulação acessível.',
          category: Category.mobility,
          locationId: demoLocations[0].id,
          location: demoLocations[0],
        ),
      ),
    ))!;
    await tester.runAsync(() async {
      await app.login(demoAdminEmail, demoPassword);
      await app.moderate(
        reportId: report.id,
        moderationStatus: ModerationStatus.approved,
      );
    });
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(PontoCegoApp));
    ProviderScope.containerOf(context).read(routerProvider).go('/admin');
    await tester.pumpAndSettle();
    await tap(tester, find.text('Encaminhar para empresa'));

    final reportCard = find
        .ancestor(of: find.text(report.title), matching: find.byType(Card))
        .first;
    final companyField = find.descendant(
      of: reportCard,
      matching: find.byType(DropdownButtonFormField<String>),
    );
    await tap(tester, companyField);
    await tap(tester, find.text('Café Inclusivo Paulista (Demo)').last);
    final forwardButton = find.descendant(
      of: reportCard,
      matching: find.widgetWithText(FilledButton, 'Encaminhar'),
    );
    await waitForOperation(
      tester,
      forwardButton,
      () => app.report(report.id)?.assignedPartnerId != null,
    );

    expect(find.text(report.title), findsNothing);
    expect(find.textContaining('aguardando destino'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('rejeitar empresa não trava a moderação nem dropdowns', (
    tester,
  ) async {
    final app = await openApp(tester, MemoryStore());
    await tester.runAsync(() async {
      await app.login(demoAdminEmail, demoPassword);
      await app.reviewPartner(
        partnerId: 'partner-cafe-paulista',
        decision: PartnerApprovalStatus.rejected,
      );
    });
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(PontoCegoApp));
    ProviderScope.containerOf(context).read(routerProvider).go('/admin');
    await tester.pumpAndSettle();
    await tap(tester, find.text('Encaminhar para empresa'));

    expect(
      find.text(
        'Não há empresas aprovadas disponíveis para encaminhar relatos.',
      ),
      findsWidgets,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Entrar → registrar → local OSM → confirmar → meus relatos → detalhe → reiniciar → logout',
    (tester) async {
      final store = MemoryStore();
      var app = await openApp(tester, store);
      await tap(tester, find.text('Preencher acesso de demonstração'));
      await waitForOperation(
        tester,
        find.widgetWithText(FilledButton, 'Entrar'),
        () => app.user != null,
      );
      expect(find.text('Olá, Ana.'), findsOneWidget);
      await tap(tester, find.text('Registrar barreira'));
      await tester.enterText(
        find.byType(TextFormField).at(0),
        'Acesso obstruído na Praça da Sé',
      );
      await tester.enterText(
        find.byType(TextFormField).at(2),
        'Uma banca está bloqueando a passagem na praça.',
      );
      await tap(tester, find.byType(DropdownButtonFormField<Category>));
      await tap(tester, find.text('Acesso').last);
      await tap(tester, find.text('Selecionar localização *'));
      await tap(tester, find.text('Praça da Sé (OpenStreetMap)'));
      expect(
        find.text('São Paulo · Sé · Praça da Sé (OpenStreetMap)'),
        findsOneWidget,
      );
      await tap(tester, find.text('Revisar relato'));
      expect(find.textContaining('Proteja a privacidade'), findsOneWidget);
      await waitForOperation(
        tester,
        find.text('Confirmar registro local'),
        () => app.reports.length == 4,
      );
      expect(find.text('Seu relato\nestá salvo.'), findsOneWidget);
      expect(find.textContaining('aguarda validação'), findsOneWidget);
      await tap(tester, find.text('Ver meu relato'));
      expect(find.text('Detalhes do relato'), findsOneWidget);
      expect(find.text('Acesso obstruído na Praça da Sé'), findsOneWidget);
      expect(app.reports.first.authorId, app.user!.id);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tap(
        tester,
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Meus relatos'),
        ),
      );
      await tester.scrollUntilVisible(
        find.text('Acesso obstruído na Praça da Sé'),
        200,
        scrollable: find
            .byWidgetPredicate(
              (widget) =>
                  widget is Scrollable &&
                  widget.axisDirection == AxisDirection.down,
            )
            .last,
      );
      expect(find.text('Acesso obstruído na Praça da Sé'), findsOneWidget);
      await tap(tester, find.text('Acesso obstruído na Praça da Sé'));
      expect(find.textContaining('Uma banca está bloqueando'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      app = await openApp(tester, store);
      expect(find.text('Olá, Ana.'), findsOneWidget);
      await tap(
        tester,
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Meus relatos'),
        ),
      );
      await tester.scrollUntilVisible(
        find.text('Acesso obstruído na Praça da Sé'),
        200,
        scrollable: find
            .byWidgetPredicate(
              (widget) =>
                  widget is Scrollable &&
                  widget.axisDirection == AxisDirection.down,
            )
            .last,
      );
      expect(find.text('Acesso obstruído na Praça da Sé'), findsOneWidget);
      await tap(tester, find.text('Perfil'));
      await tap(tester, find.widgetWithText(OutlinedButton, 'Sair da conta'));
      await waitForOperation(
        tester,
        find.widgetWithText(FilledButton, 'Sair da conta'),
        () => app.user == null,
      );
      expect(find.widgetWithText(FilledButton, 'Entrar'), findsOneWidget);
      expect(await app.repository.currentUser(), isNull);
      expect(store.value, contains('Acesso obstruído na Praça da Sé'));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('fluxo de ranking, catálogo e resgate simulado', (tester) async {
    final store = MemoryStore();
    final app = await openApp(tester, store, authenticated: true);
    await tap(tester, find.text('Ver ranking e extrato'));
    expect(find.text('Ranking de participação'), findsOneWidget);
    expect(find.textContaining('Ana M.'), findsWidgets);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    await tap(tester, find.text('Benefícios'));
    expect(find.text('Catálogo e resgates'), findsOneWidget);
    await tap(tester, find.text('Resgatar por 30 pts'));
    expect(find.text('Confirmar troca de pontos'), findsOneWidget);
    expect(find.text('20 pts'), findsOneWidget);
    await waitForOperation(
      tester,
      find.text('Confirmar resgate simulado'),
      () => app.redemptions.length == 1,
    );
    expect(app.wallet.availableBalance, 20);
    expect(app.wallet.earnedPoints, 50);
    expect(find.textContaining('PC-'), findsWidgets);
  });

  testWidgets('validação impede login e registro incompletos', (tester) async {
    final app = await openApp(tester, MemoryStore());
    await tap(tester, find.widgetWithText(FilledButton, 'Entrar'));
    expect(find.text('Informe um e-mail válido.'), findsOneWidget);
    expect(app.user, isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    final signedIn = await openApp(tester, MemoryStore(), authenticated: true);
    await tap(tester, find.text('Registrar barreira'));
    await tap(tester, find.text('Revisar relato'));
    expect(find.text('Selecione uma categoria.'), findsOneWidget);
    expect(find.text('Selecione um local no mapa.'), findsOneWidget);
    expect(signedIn.reports.length, 3);
    expect(find.text('Confira seu relato'), findsNothing);
  });

  testWidgets('busca e filtros preservam estado ao trocar abas', (
    tester,
  ) async {
    await openApp(tester, MemoryStore(), authenticated: true);
    await tap(tester, find.text('Ocorrências'));
    await tester.enterText(find.byType(TextField), 'SINALIZACAO');
    await tester.pumpAndSettle();
    expect(find.text('Sinalização de orientação ausente'), findsOneWidget);
    expect(find.text('Desnível no acesso à Avenida Paulista'), findsNothing);
    await tap(tester, find.text('Início'));
    await tap(tester, find.text('Ocorrências'));
    expect(find.text('SINALIZACAO'), findsOneWidget);
    await tap(tester, find.text('Resolvida'));
    expect(find.text('Nenhum relato com esses filtros.'), findsOneWidget);
    await tap(tester, find.text('Limpar filtros').first);
    expect(find.text('Desnível no acesso à Avenida Paulista'), findsOneWidget);
  });

  testWidgets('relato inexistente apresenta recuperação', (tester) async {
    final app = await openApp(tester, MemoryStore(), authenticated: true);
    final context = tester.element(find.byType(PontoCegoApp));
    final container = ProviderScope.containerOf(context);
    container.read(routerProvider).go('/reports/missing');
    await tester.pumpAndSettle();
    expect(find.text('Relato não encontrado.'), findsOneWidget);
    expect(app.reports.length, 3);
    await tap(tester, find.text('Ver ocorrências'));
    expect(find.text('Ocorrências'), findsWidgets);
  });

  testWidgets('texto ampliado, movimento reduzido e alvos acessíveis', (
    tester,
  ) async {
    await openApp(tester, MemoryStore(), authenticated: true);
    final semantics = tester.ensureSemantics();

    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    semantics.dispose();
    tester.view.physicalSize = const Size(320, 800);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tap(tester, find.text('Benefícios'));
    expect(tester.takeException(), isNull);
    await tap(tester, find.text('Início'));
    await tap(tester, find.text('Registrar barreira'));
    expect(tester.takeException(), isNull);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tap(tester, find.text('Perfil'));
    expect(tester.takeException(), isNull);
  });
}
