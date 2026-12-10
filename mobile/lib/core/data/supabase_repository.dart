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
    final profile = await _loadProfile(authUser.id, authEmail: authUser.email);
    try {
      await _ensurePartnerApplicationFromMetadata(authUser, profile);
    } catch (error) {
      try {
        await client.auth.signOut();
      } catch (signOutError) {
        throw AppFailure(
          'Não foi possível recuperar a solicitação de empresa ($error) nem encerrar a sessão ($signOutError).',
        );
      }
      throw AppFailure(
        'Não foi possível recuperar a solicitação de empresa. Tente novamente ou contate a administração. Detalhes: $error',
      );
    }
    return profile;
  });

  Future<CommunityUser> _loadProfile(String userId, {String? authEmail}) async {
    final profile = await client
        .from('ponto_cego_profiles')
        .select(
          'id,name,public_alias,ranking_visible,email,role,organization_id,organization:ponto_cego_organizations(name)',
        )
        .eq('id', userId)
        .maybeSingle();
    if (profile == null) {
      throw const AppFailure(
        'Sua conta ainda não está vinculada à comunidade. Tente novamente.',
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
      publicAlias: profile['public_alias'] as String?,
      rankingVisible: profile['ranking_visible'] != false,
      email: profile['email'] as String? ?? authEmail ?? '',
      role: UserRole.values.firstWhere(
        (r) => r.name == profile['role'],
        orElse: () => UserRole.user,
      ),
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
    final profile = await _loadProfile(user.id, authEmail: user.email);
    try {
      await _ensurePartnerApplicationFromMetadata(user, profile);
    } catch (error) {
      try {
        await client.auth.signOut();
      } catch (signOutError) {
        throw AppFailure(
          'Não foi possível recuperar a solicitação de empresa ($error) nem encerrar a sessão ($signOutError).',
        );
      }
      throw AppFailure(
        'Não foi possível recuperar a solicitação de empresa. Tente novamente ou contate a administração. Detalhes: $error',
      );
    }
    return profile;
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
  Future<CommunityUser?> signUpPartner({
    required String name,
    required String email,
    required String password,
    required String companyName,
    required String documentId,
    required String city,
    required String commercialContact,
    required String accessibilitySummary,
  }) => _run(() async {
    final error =
        requiredText(name, min: 2, max: 80) ??
        validateEmail(email) ??
        validatePassword(password) ??
        requiredText(companyName, min: 2, max: 120) ??
        requiredText(documentId, min: 5, max: 30) ??
        requiredText(city, min: 2, max: 80) ??
        requiredText(commercialContact, min: 4, max: 120) ??
        requiredText(accessibilitySummary, min: 2, max: 1000);
    if (error != null) throw AppFailure(error);
    final response = await client.auth.signUp(
      email: email.trim().toLowerCase(),
      password: password,
      data: {
        'name': name.trim(),
        'account_type': 'partner_request',
        'company_name': companyName.trim(),
        'document_id': documentId.trim(),
        'city': city.trim(),
        'commercial_contact': commercialContact.trim(),
        'accessibility_summary': accessibilitySummary.trim(),
      },
    );
    final authUser = response.user;
    if (authUser == null) {
      throw const AppFailure(
        'Não foi possível confirmar a criação da conta. Tente entrar com esse e-mail ou envie a solicitação novamente.',
      );
    }
    if (authUser.identities?.isEmpty == true) {
      throw const AppFailure(
        'Este e-mail já possui uma conta. A solicitação de empresa não foi enviada. Entre com a conta existente ou use outro e-mail.',
      );
    }
    if (response.session == null) {
      if (!_hasPartnerRequestMetadata(authUser.userMetadata)) {
        throw const AppFailure(
          'O Supabase não confirmou os dados da solicitação. A conta pode ter sido criada; tente entrar com esse e-mail e não faça outro cadastro antes de verificar.',
        );
      }
      return null;
    }
    try {
      final profile = await _loadProfile(
        authUser.id,
        authEmail: authUser.email,
      );
      await _ensurePartnerApplicationFromMetadata(authUser, profile);
      return profile;
    } catch (error) {
      try {
        await client.auth.signOut();
      } catch (signOutError) {
        throw AppFailure(
          'A conta foi criada, mas não foi possível salvar a solicitação de empresa ($error) nem encerrar a sessão ($signOutError).',
        );
      }
      throw AppFailure(
        'A conta foi criada, mas não foi possível salvar a solicitação de empresa. Entre novamente após corrigir o problema; não tente cadastrar outra vez. Detalhes: $error',
      );
    }
  });

  Future<void> _ensurePartnerApplicationFromMetadata(
    User authUser,
    CommunityUser profile,
  ) async {
    final metadata = authUser.userMetadata ?? const <String, dynamic>{};
    if (metadata['account_type'] != 'partner_request') return;
    if (!_hasPartnerRequestMetadata(metadata)) {
      throw const AppFailure(
        'A solicitação de empresa está incompleta. Entre em contato com a administração para corrigir o cadastro.',
      );
    }
    final existing = await client
        .from('ponto_cego_partners')
        .select('id')
        .eq('owner_user_id', authUser.id)
        .maybeSingle();
    if (existing != null) return;

    final name = (metadata['name'] as String).trim();
    final companyName = (metadata['company_name'] as String).trim();
    final documentId = (metadata['document_id'] as String).trim();
    final city = (metadata['city'] as String).trim();
    final contact = (metadata['commercial_contact'] as String).trim();
    final accessibility = (metadata['accessibility_summary'] as String).trim();
    await client.from('ponto_cego_partners').insert({
      'organization_id': profile.organizationId,
      'owner_user_id': profile.id,
      'company_name': companyName,
      'document_id': documentId,
      'city': city,
      'neighborhood': '',
      'public_region_label': city,
      'commercial_contact': contact,
      'responsible_name': name,
      'accessibility_summary': accessibility,
      'approval_status': PartnerApprovalStatus.pending.name,
    });
  }

  bool _hasPartnerRequestMetadata(Map<String, dynamic>? metadata) {
    if (metadata?['account_type'] != 'partner_request') return false;
    const requiredFields = [
      'name',
      'company_name',
      'document_id',
      'city',
      'commercial_contact',
      'accessibility_summary',
    ];
    return requiredFields.every((field) {
      final value = metadata?[field];
      return value is String && value.trim().isNotEmpty;
    });
  }

  @override
  Future<void> createAdminAccount(
    String name,
    String email,
    String password,
  ) => _run(() async {
    await _requireUser();
    final result = await client.functions.invoke(
      'create-admin',
      body: {
        'name': name.trim(),
        'email': email.trim().toLowerCase(),
        'password': password,
      },
    );
    if (result.status < 200 || result.status >= 300) {
      final message = result.data is Map ? (result.data as Map)['error'] : null;
      throw AppFailure(
        message?.toString() ?? 'Não foi possível criar a conta administrativa.',
      );
    }
  });

  @override
  Future<void> signOut() => _run(client.auth.signOut);

  @override
  Future<CommunityUser> updatePublicAlias({
    required String publicAlias,
    required bool rankingVisible,
  }) => _run(() async {
    final user = await _requireUser();
    final err = requiredText(publicAlias, min: 2, max: 40);
    if (err != null) throw AppFailure(err);
    await client
        .from('ponto_cego_profiles')
        .update({
          'public_alias': publicAlias.trim(),
          'ranking_visible': rankingVisible,
        })
        .eq('id', user.id);
    return _loadProfile(user.id, authEmail: user.email);
  });

  @override
  Future<List<Location>> listLocations() => _run(() async {
    final user = await _requireUser();
    final rows = await client
        .from('ponto_cego_locations')
        .select(
          'id,block,room,organization_id,osm_place_id,osm_display_name,city,neighborhood,latitude,longitude,source',
        )
        .eq('organization_id', user.organizationId)
        .order('block')
        .order('room');
    return rows.map((row) => _locationFrom(row)).toList();
  });

  Location _locationFrom(Map<String, dynamic> row) => Location(
    row['id'] as String,
    row['block'] as String,
    row['room'] as String,
    organizationId: row['organization_id'] as String? ?? demoOrganizationId,
    osmPlaceId: row['osm_place_id'] as String?,
    osmDisplayName: row['osm_display_name'] as String?,
    city: row['city'] as String?,
    neighborhood: row['neighborhood'] as String?,
    latitude: (row['latitude'] as num?)?.toDouble(),
    longitude: (row['longitude'] as num?)?.toDouble(),
    source: row['source'] as String? ?? 'osm',
  );

  @override
  Future<List<BarrierReport>> listReports() => _run(() async {
    await _requireUser();
    final rows = await client.rpc<List<dynamic>>(
      'ponto_cego_list_community_reports',
    );
    return rows
        .map((row) => _reportFromRpc(Map<String, dynamic>.from(row as Map)))
        .toList();
  });

  @override
  Future<BarrierReport?> getReport(String id) => _run(() async {
    final reports = await listReports();
    return reports.where((r) => r.id == id).firstOrNull;
  });

  BarrierReport _reportFromRpc(Map<String, dynamic> row) {
    final updates = (row['updates'] as List<dynamic>? ?? const [])
        .map(
          (value) =>
              ReportUpdate.fromJson(Map<String, dynamic>.from(value as Map)),
        )
        .toList();
    final location = Location(
      row['location_id'] as String,
      row['location_block'] as String? ?? 'Área pública',
      row['location_room'] as String? ?? 'Área pública',
      organizationId: row['organization_id'] as String,
      city: row['location_city'] as String?,
      neighborhood: row['location_neighborhood'] as String?,
    );
    return BarrierReport(
      id: row['id'] as String,
      organizationId: row['organization_id'] as String,
      authorId: row['author_id'] as String,
      locationId: row['location_id'] as String,
      title: row['title'] as String,
      description: row['description'] as String,
      category: Category.values.byName(row['category'] as String),
      status: ReportStatus.values.byName(row['status'] as String),
      priority: ReportPriority.values.firstWhere(
        (p) => p.name == row['priority'],
        orElse: () => ReportPriority.normal,
      ),
      moderationStatus: ModerationStatus.values.firstWhere(
        (m) => m.name == row['moderation_status'],
        orElse: () => ModerationStatus.pending,
      ),
      expectedPoints: (row['expected_points'] as num?)?.toInt() ?? 50,
      moderationNote: row['moderation_note'] as String?,
      duplicateOfReportId: row['duplicate_of_report_id'] as String?,
      publicAreaLabel:
          row['public_area_label'] as String? ?? location.publicAreaLabel,
      isOwn: row['is_own'] == true,
      createdAt: DateTime.parse(row['created_at'] as String),
      updates: updates,
      photoPath: row['photo_path'] as String?,
      locationSnapshot: location,
      assignedPartnerId: row['assigned_partner_id'] as String?,
      exactLocationDetail: row['exact_location_detail'] as String?,
      isAssignedToViewer: row['is_assigned_to_viewer'] == true,
      resolutionValidated: row['resolution_validated'] == true,
    );
  }

  @override
  Future<BarrierReport> createReport(NewReport input) => _run(() async {
    final user = await _requireUser();
    final error =
        requiredText(input.title, min: 5, max: 100) ??
        requiredText(input.description, min: 15, max: 2000);
    if (error != null) throw AppFailure(error);

    final (resolvedLocationId, areaLabel) = await _resolveReportLocation(
      input,
      user,
    );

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

    final settingsRow = await client
        .from('ponto_cego_app_settings')
        .select('points_per_approved_report')
        .eq('id', 1)
        .maybeSingle();
    final expectedPoints =
        (settingsRow?['points_per_approved_report'] as num?)?.toInt() ??
        defaultPointsPerReport;

    final now = DateTime.now().toUtc();
    final inserted = await client
        .from('ponto_cego_reports')
        .insert({
          'organization_id': user.organizationId,
          'author_id': user.id,
          'location_id': resolvedLocationId,
          'title': input.title.trim(),
          'description': input.description.trim(),
          'category': input.category.name,
          'status': ReportStatus.open.name,
          'moderation_status': ModerationStatus.pending.name,
          'expected_points': expectedPoints,
          'public_area_label': areaLabel,
          'exact_location_detail': input.exactLocationDetail?.trim(),
          'created_at': now.toIso8601String(),
          'updates': [
            {
              'status': ReportStatus.open.name,
              'note': 'Relato enviado e aguardando validação da moderação.',
              'at': now.toIso8601String(),
              'actorId': user.id,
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

  Future<(String, String)> _resolveReportLocation(
    NewReport input,
    CommunityUser user,
  ) async {
    final selectedLocation = input.location;
    if (selectedLocation != null && selectedLocation.osmPlaceId != null) {
      final existing = await listLocations();
      final match = existing
          .where(
            (location) =>
                location.id == selectedLocation.id ||
                location.osmPlaceId == selectedLocation.osmPlaceId,
          )
          .firstOrNull;
      if (match != null) return (match.id, match.publicAreaLabel);

      final id = await client.rpc<String>(
        'ponto_cego_ensure_osm_location',
        params: {
          'p_osm_place_id': selectedLocation.osmPlaceId,
          'p_block': selectedLocation.block,
          'p_room': selectedLocation.room,
          'p_osm_display_name':
              selectedLocation.osmDisplayName ?? selectedLocation.label,
          'p_city': selectedLocation.city ?? '',
          'p_neighborhood': selectedLocation.neighborhood ?? '',
          'p_latitude': selectedLocation.latitude,
          'p_longitude': selectedLocation.longitude,
        },
      );
      return (id, selectedLocation.publicAreaLabel);
    }

    final locations = await listLocations();
    final location = locations
        .where(
          (candidate) =>
              candidate.id == input.locationId &&
              candidate.organizationId == user.organizationId,
        )
        .firstOrNull;
    if (location == null) {
      throw const AppFailure('Escolha um local válido via OpenStreetMap.');
    }
    return (location.id, location.publicAreaLabel);
  }

  @override
  Future<BarrierReport> moderateReport({
    required String reportId,
    required ModerationStatus moderationStatus,
    String note = '',
    String? duplicateOfReportId,
    ReportStatus? resolutionStatus,
  }) => _run(() async {
    await _requireUser();
    await client.rpc<dynamic>(
      'ponto_cego_moderate_report',
      params: {
        'p_report_id': reportId,
        'p_moderation_status': moderationStatus.name,
        'p_note': note,
        'p_duplicate_of_report_id': duplicateOfReportId,
        'p_resolution_status': resolutionStatus?.name,
      },
    );
    final updated = await getReport(reportId);
    if (updated == null) {
      throw const AppFailure('Relato atualizado, mas não encontrado.');
    }
    return updated;
  });

  @override
  Future<void> updateOwnPendingReport(
    String reportId,
    NewReport input, {
    required bool removePhoto,
  }) => _run(() async {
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

    final current = await getReport(reportId);
    if (current == null ||
        current.authorId != user.id ||
        current.moderationStatus != ModerationStatus.pending ||
        current.status != ReportStatus.open ||
        current.assignedPartnerId != null ||
        current.resolutionValidated) {
      throw const AppFailure(
        'Somente relatos próprios pendentes podem ser editados.',
      );
    }
    final (locationId, _) = await _resolveReportLocation(input, user);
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

    String? uploadedPath;
    if (photoBytes != null) {
      final suffix = DateTime.now().toUtc().microsecondsSinceEpoch;
      uploadedPath = '${user.organizationId}/$reportId/photo-$suffix.jpg';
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
    }

    try {
      await client.rpc<void>(
        'ponto_cego_edit_own_pending_report',
        params: {
          'p_report_id': reportId,
          'p_title': input.title.trim(),
          'p_description': input.description.trim(),
          'p_category': input.category.name,
          'p_location_id': locationId,
          'p_exact_location_detail': input.exactLocationDetail?.trim(),
          'p_photo_path': uploadedPath,
          'p_remove_photo': removePhoto,
        },
      );
    } catch (error) {
      if (uploadedPath != null) {
        try {
          await client.storage.from(photoBucket).remove([uploadedPath]);
        } catch (cleanupError) {
          throw AppFailure(
            'Não foi possível salvar o relato nem remover a foto temporária: $cleanupError',
          );
        }
      }
      rethrow;
    }

    final previousPhotoPath = current.photoPath;
    if (previousPhotoPath != null && (removePhoto || uploadedPath != null)) {
      await client.storage.from(photoBucket).remove([previousPhotoPath]);
    }
  });

  @override
  Future<void> setReportPriority(String reportId, ReportPriority priority) =>
      _run(() async {
        await _requireUser();
        await client.rpc<void>(
          'ponto_cego_set_report_priority',
          params: {'p_report_id': reportId, 'p_priority': priority.name},
        );
      });

  @override
  Future<void> deleteOwnPendingReport(String reportId) => _run(() async {
    final user = await _requireUser();
    final row = await client
        .from('ponto_cego_reports')
        .select('photo_path')
        .eq('id', reportId)
        .eq('author_id', user.id)
        .eq('moderation_status', 'pending')
        .maybeSingle();
    if (row == null)
      throw const AppFailure(
        'Somente relatos pendentes próprios podem ser excluídos.',
      );
    final photo = row['photo_path'] as String?;
    if (photo != null) await client.storage.from(photoBucket).remove([photo]);
    await client
        .from('ponto_cego_reports')
        .delete()
        .eq('id', reportId)
        .eq('author_id', user.id);
  });

  @override
  Future<void> assignReport(String reportId, String partnerId) =>
      _run(() async {
        await _requireUser();
        await client.rpc<dynamic>(
          'ponto_cego_assign_report',
          params: {'p_report_id': reportId, 'p_partner_id': partnerId},
        );
      });

  @override
  Future<void> updateAssignedReport(
    String reportId,
    ReportStatus status,
    String note,
  ) => _run(() async {
    await _requireUser();
    await client.rpc<dynamic>(
      'ponto_cego_partner_update_report',
      params: {
        'p_report_id': reportId,
        'p_status': status.name,
        'p_note': note,
      },
    );
  });

  @override
  Future<bool> validateResolution(String reportId) => _run(() async {
    await _requireUser();
    return await client.rpc<bool>(
      'ponto_cego_validate_resolution',
      params: {'p_report_id': reportId},
    );
  });

  @override
  Future<int> updatePointsPerReport(int points) => _run(() async {
    await _requireUser();
    return await client.rpc<int>(
      'ponto_cego_update_points_setting',
      params: {'p_points': points},
    );
  });

  @override
  Future<UserWallet> getWallet() => _run(() async {
    await _requireUser();
    final data = await client.rpc<Map<String, dynamic>>(
      'ponto_cego_get_my_wallet',
    );
    return UserWallet(
      availableBalance: (data['available_balance'] as num?)?.toInt() ?? 0,
      earnedPoints: (data['earned_points'] as num?)?.toInt() ?? 0,
      spentPoints: (data['spent_points'] as num?)?.toInt() ?? 0,
      refundedPoints: (data['refunded_points'] as num?)?.toInt() ?? 0,
      rankPosition: (data['rank_position'] as num?)?.toInt(),
      approvedReportsCount:
          (data['approved_reports_count'] as num?)?.toInt() ?? 0,
      pointsPerApprovedReport:
          (data['points_per_approved_report'] as num?)?.toInt() ?? 50,
      pointsPerResolvedReport:
          (data['points_per_resolved_report'] as num?)?.toInt() ?? 50,
    );
  });

  @override
  Future<int> updatePointsPerResolution(int points) => _run(() async {
    await _requireUser();
    return await client.rpc<int>(
      'ponto_cego_update_resolution_points_setting',
      params: {'p_points': points},
    );
  });

  @override
  Future<List<PointTransaction>> listPointTransactions() => _run(() async {
    final user = await _requireUser();
    final rows = await client
        .from('ponto_cego_point_transactions')
        .select('*')
        .eq('user_id', user.id)
        .order('created_at', ascending: false);
    return rows.map((r) {
      final type = switch (r['type'] as String) {
        'credit_report' => PointTransactionType.creditReport,
        'credit_resolution' => PointTransactionType.creditResolution,
        'debit_redemption' => PointTransactionType.debitRedemption,
        _ => PointTransactionType.refundRedemption,
      };
      return PointTransaction(
        id: r['id'] as String,
        userId: r['user_id'] as String,
        type: type,
        amount: (r['amount'] as num).toInt(),
        reportId: r['report_id'] as String?,
        redemptionId: r['redemption_id'] as String?,
        note: r['note'] as String,
        createdAt: DateTime.parse(r['created_at'] as String),
      );
    }).toList();
  });

  @override
  Future<List<LeaderboardEntry>> getLeaderboard() => _run(() async {
    final rows = await client.rpc<List<dynamic>>('ponto_cego_get_leaderboard');
    return rows.map((raw) {
      final r = Map<String, dynamic>.from(raw as Map);
      return LeaderboardEntry(
        rankPosition: (r['rank_position'] as num).toInt(),
        publicAlias: r['public_alias'] as String,
        earnedPoints: (r['earned_points'] as num).toInt(),
        approvedReportsCount: (r['approved_reports_count'] as num).toInt(),
        isCurrentUser: r['is_current_user'] == true,
      );
    }).toList();
  });

  @override
  Future<List<PartnerOffer>> listActiveCatalog() => _run(() async {
    final rows = await client.rpc<List<dynamic>>(
      'ponto_cego_list_public_catalog',
    );
    return rows.map((raw) {
      final r = Map<String, dynamic>.from(raw as Map);
      return PartnerOffer(
        id: r['offer_id'] as String,
        partnerId: r['partner_id'] as String,
        companyName: r['company_name'] as String,
        city: r['city'] as String,
        publicRegionLabel: r['public_region_label'] as String,
        partnerAccessibilitySummary:
            r['partner_accessibility_summary'] as String? ?? '',
        title: r['title'] as String,
        description: r['description'] as String,
        pointsCost: (r['points_cost'] as num).toInt(),
        stockTotal: (r['stock_total'] as num).toInt(),
        stockRemaining: (r['stock_remaining'] as num).toInt(),
        validUntil: DateTime.parse(r['valid_until'] as String),
        usageTerms: r['usage_terms'] as String,
        accessibilityInfo: r['accessibility_info'] as String,
        isActive: true,
        audience: r['audience'] == 'partner'
            ? RewardAudience.partner
            : RewardAudience.community,
      );
    }).toList();
  });

  @override
  Future<List<ServiceRedemption>> listMyRedemptions() => _run(() async {
    final user = await _requireUser();
    final rows = await client
        .from('ponto_cego_redemptions')
        .select(
          '*,offer:ponto_cego_partner_offers(title,usage_terms,accessibility_info),partner:ponto_cego_partners(company_name)',
        )
        .eq('user_id', user.id)
        .order('created_at', ascending: false);
    return rows.map(_redemptionFrom).toList();
  });

  @override
  Future<List<ServiceRedemption>>
  listAllRedemptionsForAdmin() => _run(() async {
    final user = await _requireUser();
    if (user.role != UserRole.admin) return const [];
    final rows = await client
        .from('ponto_cego_redemptions')
        .select(
          '*,offer:ponto_cego_partner_offers(title,usage_terms,accessibility_info),partner:ponto_cego_partners(company_name)',
        )
        .order('created_at', ascending: false);
    return rows
        .map((r) => _redemptionFrom(Map<String, dynamic>.from(r)))
        .toList();
  });

  ServiceRedemption _redemptionFrom(Map<String, dynamic> r) {
    final offer = r['offer'] is Map ? r['offer'] as Map : const {};
    final partner = r['partner'] is Map ? r['partner'] as Map : const {};
    return ServiceRedemption(
      id: r['id'] as String,
      userId: r['user_id'] as String,
      offerId: r['offer_id'] as String,
      partnerId: r['partner_id'] as String,
      offerTitle: offer['title'] as String? ?? 'Serviço parceiro',
      companyName: partner['company_name'] as String? ?? 'Empresa parceira',
      idempotencyKey: r['idempotency_key'] as String,
      code: r['code'] as String,
      pointsSpent: (r['points_spent'] as num).toInt(),
      status: RedemptionStatus.values.byName(r['status'] as String),
      expiresAt: DateTime.parse(r['expires_at'] as String),
      createdAt: DateTime.parse(r['created_at'] as String),
      usedAt: r['used_at'] == null
          ? null
          : DateTime.parse(r['used_at'] as String),
      cancelledAt: r['cancelled_at'] == null
          ? null
          : DateTime.parse(r['cancelled_at'] as String),
      refundedAt: r['refunded_at'] == null
          ? null
          : DateTime.parse(r['refunded_at'] as String),
      usageTerms: offer['usage_terms'] as String? ?? '',
      accessibilityInfo: offer['accessibility_info'] as String? ?? '',
    );
  }

  @override
  Future<ServiceRedemption> redeemOffer({
    required String offerId,
    required String idempotencyKey,
  }) => _run(() async {
    await _requireUser();
    final row = await client.rpc<Map<String, dynamic>>(
      'ponto_cego_redeem_offer',
      params: {'p_offer_id': offerId, 'p_idempotency_key': idempotencyKey},
    );
    final list = await listMyRedemptions();
    return list.where((r) => r.id == row['id']).firstOrNull ??
        _redemptionFrom(row);
  });

  @override
  Future<ServiceRedemption> cancelOrExpireRedemption(
    String redemptionId, {
    bool expired = false,
  }) => _run(() async {
    await _requireUser();
    final row = await client.rpc<Map<String, dynamic>>(
      'ponto_cego_refund_redemption',
      params: {
        'p_redemption_id': redemptionId,
        'p_reason': expired ? 'expired' : 'cancelled',
      },
    );
    final list = await listMyRedemptions();
    return list.where((r) => r.id == row['id']).firstOrNull ??
        _redemptionFrom(row);
  });

  PartnerCompany _partnerFrom(Map<String, dynamic> r) => PartnerCompany(
    id: r['id'] as String,
    organizationId: r['organization_id'] as String,
    ownerUserId: r['owner_user_id'] as String,
    companyName: r['company_name'] as String,
    documentId: r['document_id'] as String,
    city: r['city'] as String,
    neighborhood: r['neighborhood'] as String? ?? '',
    publicRegionLabel: r['public_region_label'] as String? ?? '',
    osmPlaceId: r['osm_place_id'] as String?,
    commercialContact: r['commercial_contact'] as String,
    responsibleName: r['responsible_name'] as String,
    accessibilitySummary: r['accessibility_summary'] as String? ?? '',
    approvalStatus: PartnerApprovalStatus.values.byName(
      r['approval_status'] as String,
    ),
    reviewNote: r['review_note'] as String?,
    createdAt: DateTime.parse(r['created_at'] as String),
  );

  @override
  Future<PartnerCompany?> getMyPartnerApplication() => _run(() async {
    final user = await _requireUser();
    final row = await client
        .from('ponto_cego_partners')
        .select('*')
        .eq('owner_user_id', user.id)
        .maybeSingle();
    return row == null ? null : _partnerFrom(row);
  });

  @override
  Future<List<PartnerCompany>> listAllPartnersForAdmin() => _run(() async {
    await _requireUser();
    final rows = await client
        .from('ponto_cego_partners')
        .select('*')
        .order('created_at', ascending: false);
    return rows.map(_partnerFrom).toList();
  });

  @override
  Future<List<PartnerOffer>> listMyPartnerOffers() => _run(() async {
    final mine = await getMyPartnerApplication();
    if (mine == null) return const [];
    final rows = await client
        .from('ponto_cego_partner_offers')
        .select('*')
        .eq('partner_id', mine.id)
        .order('created_at', ascending: false);
    return rows
        .map(
          (r) => PartnerOffer(
            id: r['id'] as String,
            partnerId: r['partner_id'] as String,
            companyName: mine.companyName,
            city: mine.city,
            publicRegionLabel: mine.publicRegionLabel,
            partnerAccessibilitySummary: mine.accessibilitySummary,
            title: r['title'] as String,
            description: r['description'] as String,
            pointsCost: (r['points_cost'] as num).toInt(),
            stockTotal: (r['stock_total'] as num).toInt(),
            stockRemaining: (r['stock_remaining'] as num).toInt(),
            validUntil: DateTime.parse(r['valid_until'] as String),
            usageTerms: r['usage_terms'] as String,
            accessibilityInfo: r['accessibility_info'] as String,
            isActive: r['is_active'] != false,
          ),
        )
        .toList();
  });

  PartnerOffer _organizationOfferFrom(Map<String, dynamic> r) {
    final p = r['partner'] is Map
        ? Map<String, dynamic>.from(r['partner'] as Map)
        : <String, dynamic>{};
    return PartnerOffer(
      id: r['id'] as String,
      partnerId: r['partner_id'] as String,
      companyName: p['company_name'] as String? ?? '',
      city: p['city'] as String? ?? '',
      publicRegionLabel: p['public_region_label'] as String? ?? '',
      partnerAccessibilitySummary: p['accessibility_summary'] as String? ?? '',
      title: r['title'] as String,
      description: r['description'] as String,
      pointsCost: (r['points_cost'] as num).toInt(),
      stockTotal: (r['stock_total'] as num).toInt(),
      stockRemaining: (r['stock_remaining'] as num).toInt(),
      validUntil: DateTime.parse(r['valid_until'] as String),
      usageTerms: r['usage_terms'] as String,
      accessibilityInfo: r['accessibility_info'] as String,
      isActive: r['is_active'] == true,
      audience: r['audience'] == 'partner'
          ? RewardAudience.partner
          : RewardAudience.community,
    );
  }

  @override
  Future<List<PartnerOffer>> listOrganizationRewards() => _run(() async {
    final user = await _requireUser();
    if (user.role != UserRole.admin) return const [];
    final rows = await client
        .from('ponto_cego_partner_offers')
        .select(
          '*,partner:ponto_cego_partners(company_name,city,public_region_label,accessibility_summary)',
        )
        .order('created_at', ascending: false);
    return rows
        .map((r) => _organizationOfferFrom(Map<String, dynamic>.from(r)))
        .toList();
  });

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
  }) => _run(() async {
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
    final values = {
      'partner_id': partnerId,
      'audience': audience.name,
      'title': title.trim(),
      'description': description.trim(),
      'points_cost': pointsCost,
      'stock_total': stockTotal,
      'valid_until': validUntil.toUtc().toIso8601String(),
      'usage_terms': usageTerms.trim(),
      'accessibility_info': accessibilityInfo.trim(),
      'is_active': isActive,
    };
    final Map<String, dynamic> row;
    if (offerId == null) {
      row = await client
          .from('ponto_cego_partner_offers')
          .insert({...values, 'stock_remaining': stockTotal})
          .select(
            '*,partner:ponto_cego_partners(company_name,city,public_region_label,accessibility_summary)',
          )
          .single();
    } else {
      final current = await client
          .from('ponto_cego_partner_offers')
          .select('stock_remaining')
          .eq('id', offerId)
          .single();
      row = await client
          .from('ponto_cego_partner_offers')
          .update({
            ...values,
            'stock_remaining': (current['stock_remaining'] as num)
                .toInt()
                .clamp(0, stockTotal),
          })
          .eq('id', offerId)
          .select(
            '*,partner:ponto_cego_partners(company_name,city,public_region_label,accessibility_summary)',
          )
          .single();
    }
    return _organizationOfferFrom(Map<String, dynamic>.from(row));
  });

  @override
  Future<void> deleteOrganizationReward(String offerId) => _run(() async {
    final user = await _requireUser();
    if (user.role != UserRole.admin)
      throw const AppFailure(
        'Somente administradores podem excluir recompensas.',
      );
    await client
        .from('ponto_cego_partner_offers')
        .update({'is_active': false})
        .eq('id', offerId);
  });

  @override
  Future<List<ServiceRedemption>> listMyPartnerRedemptions() => _run(() async {
    final mine = await getMyPartnerApplication();
    if (mine == null) return const [];
    final rows = await client
        .from('ponto_cego_redemptions')
        .select(
          '*,offer:ponto_cego_partner_offers(title,usage_terms,accessibility_info),partner:ponto_cego_partners(company_name)',
        )
        .eq('partner_id', mine.id)
        .order('created_at', ascending: false);
    return rows.map(_redemptionFrom).toList();
  });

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
  }) => _run(() async {
    final user = await _requireUser();
    final existing = await getMyPartnerApplication();
    final region = neighborhood.trim().isEmpty
        ? city.trim()
        : '${city.trim()} · ${neighborhood.trim()}';
    if (existing != null) {
      await client
          .from('ponto_cego_partners')
          .update({
            'company_name': companyName.trim(),
            'document_id': documentId.trim(),
            'city': city.trim(),
            'neighborhood': neighborhood.trim(),
            'public_region_label': region,
            'osm_place_id': osmPlaceId,
            'commercial_contact': commercialContact.trim(),
            'responsible_name': responsibleName.trim(),
            'accessibility_summary': accessibilitySummary.trim(),
          })
          .eq('id', existing.id);
      if (existing.approvalStatus == PartnerApprovalStatus.rejected) {
        await client.rpc<dynamic>('ponto_cego_resubmit_partner');
      }
      return (await getMyPartnerApplication())!;
    }
    final inserted = await client
        .from('ponto_cego_partners')
        .insert({
          'organization_id': user.organizationId,
          'owner_user_id': user.id,
          'company_name': companyName.trim(),
          'document_id': documentId.trim(),
          'city': city.trim(),
          'neighborhood': neighborhood.trim(),
          'public_region_label': region,
          'osm_place_id': osmPlaceId,
          'commercial_contact': commercialContact.trim(),
          'responsible_name': responsibleName.trim(),
          'accessibility_summary': accessibilitySummary.trim(),
        })
        .select('*')
        .single();
    return _partnerFrom(inserted);
  });

  @override
  Future<PartnerCompany> reviewPartner({
    required String partnerId,
    required PartnerApprovalStatus decision,
    String note = '',
  }) => _run(() async {
    await _requireUser();
    await client.rpc<dynamic>(
      'ponto_cego_review_partner',
      params: {
        'p_partner_id': partnerId,
        'p_decision': decision.name,
        'p_note': note,
      },
    );
    final row = await client
        .from('ponto_cego_partners')
        .select('*')
        .eq('id', partnerId)
        .single();
    return _partnerFrom(row);
  });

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
  }) => _run(() async {
    final mine = await getMyPartnerApplication();
    if (mine == null || mine.approvalStatus != PartnerApprovalStatus.approved) {
      throw const AppFailure(
        'A empresa precisa estar aprovada para gerenciar ofertas.',
      );
    }
    if (offerId != null) {
      await client
          .from('ponto_cego_partner_offers')
          .update({
            'title': title.trim(),
            'description': description.trim(),
            'points_cost': pointsCost,
            'stock_total': stockTotal,
            'valid_until': validUntil.toUtc().toIso8601String(),
            'usage_terms': usageTerms.trim(),
            'accessibility_info': accessibilityInfo.trim(),
            'is_active': isActive,
          })
          .eq('id', offerId)
          .eq('partner_id', mine.id);
    } else {
      await client.from('ponto_cego_partner_offers').insert({
        'partner_id': mine.id,
        'title': title.trim(),
        'description': description.trim(),
        'points_cost': pointsCost,
        'stock_total': stockTotal,
        'stock_remaining': stockTotal,
        'valid_until': validUntil.toUtc().toIso8601String(),
        'usage_terms': usageTerms.trim(),
        'accessibility_info': accessibilityInfo.trim(),
        'is_active': isActive,
      });
    }
    final offers = await listMyPartnerOffers();
    return offers.firstWhere(
      (o) => offerId != null ? o.id == offerId : o.title == title.trim(),
    );
  });

  @override
  Future<ServiceRedemption> validateRedemptionCode(String code) =>
      _run(() async {
        await _requireUser();
        final row = await client.rpc<Map<String, dynamic>>(
          'ponto_cego_validate_redemption_code',
          params: {'p_code': code.trim().toUpperCase()},
        );
        return _redemptionFrom(row);
      });

  @override
  Future<AccessibilityPreferences> getPreferences() => _run(() async {
    final user = await _requireUser();
    final row = await client
        .from('ponto_cego_accessibility_preferences')
        .select('high_contrast,reduce_motion,large_text')
        .eq('user_id', user.id)
        .maybeSingle();
    if (row == null) return const AccessibilityPreferences();
    return AccessibilityPreferences(
      highContrast: row['high_contrast'] == true,
      reduceMotion: row['reduce_motion'] == true,
      largeText: row['large_text'] == true,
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
          'large_text': preferences.largeText,
        }, onConflict: 'user_id');
      });
}
