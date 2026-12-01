import 'dart:convert';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'models.dart';
import 'repositories.dart';

class SupabaseRepository implements CommunityRepository {
  SupabaseRepository(this.client);

  final SupabaseClient client;
  static const photoBucket = 'ponto-cego-report-photos';

  Future<T> _run<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on AppFailure {
      rethrow;
    } on AuthException catch (error) {
      throw AppFailure(error.message);
    } on PostgrestException catch (error) {
      throw AppFailure(error.message);
    } on StorageException catch (error) {
      throw AppFailure(error.message);
    } catch (error) {
      throw AppFailure('Não foi possível concluir a operação online: $error');
    }
  }

  @override
  Future<void> initialize() async {}

  @override
  Future<CommunityUser?> currentUser() => _run(() async {
    final authUser = client.auth.currentUser;
    if (authUser == null) return null;
    return _loadProfile(authUser.id, authEmail: authUser.email);
  });

  Future<CommunityUser> _loadProfile(String userId, {String? authEmail}) async {
    final profile = await client
        .from('ponto_cego_profiles')
        .select(
          'id,name,email,organization_id,organization:ponto_cego_organizations(name)',
        )
        .eq('id', userId)
        .maybeSingle();
    if (profile == null) {
      throw const AppFailure(
        'Sua conta ainda não está vinculada a uma instituição. Peça acesso ao responsável.',
      );
    }
    final organization = profile['organization'];
    final organizationName = organization is Map
        ? organization['name'] as String? ??
              profile['organization_id'] as String
        : profile['organization_id'] as String;
    return CommunityUser(
      id: profile['id'] as String,
      name: profile['name'] as String,
      email: profile['email'] as String? ?? authEmail ?? '',
      organizationId: profile['organization_id'] as String,
      organizationName: organizationName,
    );
  }

  Future<CommunityUser> _requireUser() async =>
      (await currentUser()) ??
      (throw const AppFailure('Entre novamente para continuar.'));

  @override
  Future<CommunityUser> signIn(String email, String password) => _run(() async {
    final response = await client.auth.signInWithPassword(
      email: email.trim().toLowerCase(),
      password: password,
    );
    final user = response.user;
    if (user == null) {
      throw const AppFailure('Não foi possível iniciar a sessão.');
    }
    return _loadProfile(user.id, authEmail: user.email);
  });

  @override
  Future<CommunityUser> signUp(String name, String email, String password) =>
      _run(() async {
        final error =
            requiredText(name, min: 2, max: 80) ??
            validateEmail(email) ??
            validatePassword(password);
        if (error != null) throw AppFailure(error);

        final response = await client.auth.signUp(
          email: email.trim().toLowerCase(),
          password: password,
          data: {'name': name.trim()},
        );
        if (response.session == null || response.user == null) {
          throw const AppFailure(
            'Conta criada. Confirme seu e-mail e depois entre no aplicativo.',
          );
        }
        return _loadProfile(response.user!.id, authEmail: response.user!.email);
      });

  @override
  Future<void> signOut() => _run(client.auth.signOut);

  @override
  Future<List<Location>> listLocations() => _run(() async {
    final user = await _requireUser();
    final rows = await client
        .from('ponto_cego_locations')
        .select('id,block,room,organization_id')
        .eq('organization_id', user.organizationId)
        .order('block')
        .order('room');
    return rows.map((row) => _locationFrom(row)).toList();
  });

  Location _locationFrom(Map<String, dynamic> row) => Location(
    row['id'] as String,
    row['block'] as String,
    row['room'] as String,
    organizationId: row['organization_id'] as String,
  );

  @override
  Future<List<BarrierReport>> listReports() => _run(() async {
    final user = await _requireUser();
    final rows = await client
        .from('ponto_cego_reports')
        .select('*,location:ponto_cego_locations(*)')
        .eq('organization_id', user.organizationId)
        .order('created_at', ascending: false);
    return rows.map(_reportFrom).toList();
  });

  @override
  Future<BarrierReport?> getReport(String id) => _run(() async {
    final user = await _requireUser();
    final row = await client
        .from('ponto_cego_reports')
        .select('*,location:ponto_cego_locations(*)')
        .eq('organization_id', user.organizationId)
        .eq('id', id)
        .maybeSingle();
    return row == null ? null : _reportFrom(row);
  });

  BarrierReport _reportFrom(Map<String, dynamic> row) {
    final locationRow = row['location'];
    if (locationRow is! Map) {
      throw const AppFailure(
        'O local deste relato não está disponível. Atualize os dados da instituição.',
      );
    }
    final photoPath = row['photo_path'] as String?;
    final updates = (row['updates'] as List<dynamic>? ?? const [])
        .map(
          (value) =>
              ReportUpdate.fromJson(Map<String, dynamic>.from(value as Map)),
        )
        .toList();
    return BarrierReport(
      id: row['id'] as String,
      organizationId: row['organization_id'] as String,
      authorId: row['author_id'] as String,
      locationId: row['location_id'] as String,
      title: row['title'] as String,
      description: row['description'] as String,
      category: Category.values.byName(row['category'] as String),
      status: ReportStatus.values.byName(row['status'] as String),
      createdAt: DateTime.parse(row['created_at'] as String),
      updates: updates,
      photoPath: photoPath,
      locationSnapshot: _locationFrom(Map<String, dynamic>.from(locationRow)),
    );
  }

  @override
  Future<BarrierReport> createReport(NewReport input) => _run(() async {
    final user = await _requireUser();
    final error =
        requiredText(input.title, min: 5, max: 100) ??
        requiredText(input.description, min: 15, max: 2000);
    if (error != null) throw AppFailure(error);

    final locations = await listLocations();
    if (!locations.any((location) => location.id == input.locationId)) {
      throw const AppFailure('Escolha um ambiente válido da instituição.');
    }

    List<int>? photoBytes;
    if (input.photoBase64 != null) {
      try {
        photoBytes = base64Decode(input.photoBase64!);
      } catch (_) {
        throw const AppFailure('A imagem selecionada não é válida.');
      }
      if (photoBytes.isEmpty || photoBytes.length > 1024 * 1024) {
        throw const AppFailure('A imagem deve ser válida e ter até 1 MB.');
      }
    }

    final now = DateTime.now().toUtc();
    final inserted = await client
        .from('ponto_cego_reports')
        .insert({
          'organization_id': user.organizationId,
          'author_id': user.id,
          'location_id': input.locationId,
          'title': input.title.trim(),
          'description': input.description.trim(),
          'category': input.category.name,
          'status': ReportStatus.open.name,
          'created_at': now.toIso8601String(),
          'updates': [
            {
              'status': ReportStatus.open.name,
              'note': 'Relato recebido pela comunidade.',
              'at': now.toIso8601String(),
            },
          ],
        })
        .select('id')
        .single();
    final reportId = inserted['id'] as String;
    String? uploadedPath;

    try {
      if (photoBytes != null) {
        uploadedPath = '${user.organizationId}/$reportId/photo.jpg';
        await client.storage
            .from(photoBucket)
            .uploadBinary(
              uploadedPath,
              Uint8List.fromList(photoBytes),
              fileOptions: const FileOptions(
                contentType: 'image/jpeg',
                upsert: false,
              ),
            );
        await client
            .from('ponto_cego_reports')
            .update({'photo_path': uploadedPath})
            .eq('id', reportId);
      }
      final report = await getReport(reportId);
      if (report == null) {
        throw const AppFailure(
          'O relato foi salvo, mas não pôde ser carregado.',
        );
      }
      return report;
    } catch (_) {
      if (uploadedPath != null) {
        try {
          await client.storage.from(photoBucket).remove([uploadedPath]);
        } catch (_) {}
      }
      try {
        await client.from('ponto_cego_reports').delete().eq('id', reportId);
      } catch (_) {}
      rethrow;
    }
  });

  @override
  Future<AccessibilityPreferences> getPreferences() => _run(() async {
    final user = await _requireUser();
    final row = await client
        .from('ponto_cego_accessibility_preferences')
        .select('high_contrast,reduce_motion')
        .eq('user_id', user.id)
        .maybeSingle();
    if (row == null) return const AccessibilityPreferences();
    return AccessibilityPreferences(
      highContrast: row['high_contrast'] == true,
      reduceMotion: row['reduce_motion'] == true,
    );
  });

  @override
  Future<void> savePreferences(AccessibilityPreferences preferences) =>
      _run(() async {
        final user = await _requireUser();
        await client.from('ponto_cego_accessibility_preferences').upsert({
          'user_id': user.id,
          'high_contrast': preferences.highContrast,
          'reduce_motion': preferences.reduceMotion,
        }, onConflict: 'user_id');
      });
}
