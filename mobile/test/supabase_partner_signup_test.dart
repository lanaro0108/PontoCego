import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ponto_cego/core/data/models.dart';
import 'package:ponto_cego/core/data/supabase_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<T> withAuthResponse<T>(
  Map<String, dynamic> body,
  Future<T> Function(SupabaseClient client) run,
) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((request) async {
    await request.drain();
    request.response.statusCode = HttpStatus.ok;
    request.response.headers.contentType = ContentType.json;
    request.response.write(jsonEncode(body));
    await request.response.close();
  });
  final client = SupabaseClient(
    'http://${server.address.address}:${server.port}',
    'test-publishable-key',
    authOptions: const AuthClientOptions(authFlowType: AuthFlowType.implicit),
  );
  try {
    return await run(client);
  } finally {
    await client.dispose();
    await server.close(force: true);
  }
}

void main() {
  test('duplicate email is not reported as a sent partner application', () {
    return withAuthResponse(
      {
        'id': 'existing-community-user',
        'aud': 'authenticated',
        'email': 'existing@example.test',
        'created_at': '2026-01-01T00:00:00Z',
        'app_metadata': <String, dynamic>{},
        'user_metadata': {'name': 'Pessoa existente'},
        'identities': <Map<String, dynamic>>[],
      },
      (client) async {
        final repository = SupabaseRepository(client);
        await expectLater(
          repository.signUpPartner(
            name: 'Pessoa',
            email: 'existing@example.test',
            password: 'Senha12345',
            companyName: 'Empresa exemplo',
            documentId: '12.345.678/0001-90',
            city: 'São Paulo',
            commercialContact: 'contato@example.test',
            accessibilitySummary: 'Atendimento acessível.',
          ),
          throwsA(
            isA<AppFailure>().having(
              (failure) => failure.message,
              'message',
              contains('A solicitação de empresa não foi enviada'),
            ),
          ),
        );
      },
    );
  });

  test('new unconfirmed signup requires complete partner metadata', () {
    return withAuthResponse(
      {
        'id': 'new-partner-user',
        'aud': 'authenticated',
        'email': 'new@example.test',
        'created_at': '2026-01-01T00:00:00Z',
        'app_metadata': <String, dynamic>{},
        'user_metadata': {
          'name': 'Pessoa',
          'account_type': 'partner_request',
          'company_name': 'Empresa exemplo',
          'document_id': '12.345.678/0001-90',
          'city': 'São Paulo',
          'commercial_contact': 'contato@example.test',
          'accessibility_summary': 'Atendimento acessível.',
        },
      },
      (client) async {
        final repository = SupabaseRepository(client);
        expect(
          await repository.signUpPartner(
            name: 'Pessoa',
            email: 'new@example.test',
            password: 'Senha12345',
            companyName: 'Empresa exemplo',
            documentId: '12.345.678/0001-90',
            city: 'São Paulo',
            commercialContact: 'contato@example.test',
            accessibilitySummary: 'Atendimento acessível.',
          ),
          isNull,
        );
      },
    );
  });

  test('unconfirmed signup without partner metadata is not accepted', () {
    return withAuthResponse(
      {
        'id': 'unlinked-partner-user',
        'aud': 'authenticated',
        'email': 'unlinked@example.test',
        'created_at': '2026-01-01T00:00:00Z',
        'app_metadata': <String, dynamic>{},
        'user_metadata': {'name': 'Pessoa'},
      },
      (client) async {
        final repository = SupabaseRepository(client);
        await expectLater(
          repository.signUpPartner(
            name: 'Pessoa',
            email: 'unlinked@example.test',
            password: 'Senha12345',
            companyName: 'Empresa exemplo',
            documentId: '12.345.678/0001-90',
            city: 'São Paulo',
            commercialContact: 'contato@example.test',
            accessibilitySummary: 'Atendimento acessível.',
          ),
          throwsA(
            isA<AppFailure>().having(
              (failure) => failure.message,
              'message',
              contains('O Supabase não confirmou os dados da solicitação'),
            ),
          ),
        );
      },
    );
  });
}
