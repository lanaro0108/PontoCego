import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/data/demo_repository.dart';
import '../core/data/local_store.dart';
import '../core/data/models.dart';
import '../core/data/repositories.dart';
import '../core/data/supabase_repository.dart';
import '../core/network/osm_service.dart';
import '../core/network/supabase_config.dart';
import '../features/reports/photo_service.dart';

final repositoryProvider = Provider<CommunityRepository>(
  (ref) => supabaseConfigured
      ? SupabaseRepository(Supabase.instance.client)
      : DemoRepository(PreferencesStore()),
);
final photoServiceProvider = Provider<PhotoService>((ref) => PhotoService());
final osmServiceProvider = Provider<OsmPlaceService>(
  (ref) => OsmPlaceService(),
);
final appControllerProvider = ChangeNotifierProvider<AppController>(
  (ref) => AppController(ref.watch(repositoryProvider))..initialize(),
);

class AppController extends ChangeNotifier {
  AppController(this.repository);
  final CommunityRepository repository;
  bool ready = false;
  String? startupError;
  CommunityUser? user;
  List<BarrierReport> reports = [];
  List<Location> locations = [];
  UserWallet wallet = const UserWallet();
  List<PointTransaction> transactions = [];
  List<LeaderboardEntry> leaderboard = [];
  List<PartnerOffer> catalog = [];
  List<ServiceRedemption> redemptions = [];
  PartnerCompany? myPartner;
  List<PartnerOffer> myPartnerOffers = [];
  List<ServiceRedemption> myPartnerRedemptions = [];
  List<PartnerCompany> adminPartners = [];
  List<PartnerOffer> adminRewards = [];
  List<ServiceRedemption> adminRedemptions = [];
  AccessibilityPreferences preferences = const AccessibilityPreferences();
  bool _disposed = false;

  bool get isPartnerApplicationPending =>
      user?.role == UserRole.user &&
      myPartner?.approvalStatus == PartnerApprovalStatus.pending;

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  Future<void> initialize() async {
    ready = false;
    startupError = null;
    _changed();
    try {
      await repository.initialize();
      user = await repository.currentUser();
      preferences = user == null
          ? const AccessibilityPreferences()
          : await repository.getPreferences();
      await _reload();
      ready = true;
    } catch (e) {
      startupError = e is AppFailure
          ? e.message
          : 'Não foi possível iniciar. Tente novamente.';
    }
    _changed();
  }

  Future<void> _reload() async {
    if (user == null) {
      reports = [];
      locations = [];
      wallet = const UserWallet();
      transactions = [];
      leaderboard = [];
      catalog = [];
      redemptions = [];
      myPartner = null;
      myPartnerOffers = [];
      myPartnerRedemptions = [];
      adminPartners = [];
      adminRewards = [];
      adminRedemptions = [];
      return;
    }
    reports = await repository.listReports();
    locations = await repository.listLocations();
    wallet = await repository.getWallet();
    transactions = await repository.listPointTransactions();
    leaderboard = await repository.getLeaderboard();
    catalog = await repository.listActiveCatalog();
    redemptions = user!.role == UserRole.admin
        ? []
        : await repository.listMyRedemptions();
    myPartner = await repository.getMyPartnerApplication();
    myPartnerOffers = [];
    myPartnerRedemptions = [];
    if (user!.role == UserRole.admin) {
      adminPartners = await repository.listAllPartnersForAdmin();
      adminRewards = await repository.listOrganizationRewards();
      adminRedemptions = await repository.listAllRedemptionsForAdmin();
    } else {
      adminPartners = [];
      adminRewards = [];
      adminRedemptions = [];
    }
  }

  Future<void> login(String email, String password) async {
    user = await repository.signIn(email, password);
    preferences = await repository.getPreferences();
    await _reload();
    _changed();
  }

  Future<void> register(String name, String email, String password) async {
    user = await repository.signUp(name, email, password);
    preferences = await repository.getPreferences();
    await _reload();
    _changed();
  }

  Future<void> registerPartner({
    required String name,
    required String email,
    required String password,
    required String companyName,
    required String documentId,
    required String city,
    required String commercialContact,
    required String accessibilitySummary,
  }) async {
    final created = await repository.signUpPartner(
      name: name,
      email: email,
      password: password,
      companyName: companyName,
      documentId: documentId,
      city: city,
      commercialContact: commercialContact,
      accessibilitySummary: accessibilitySummary,
    );
    user = created ?? await repository.currentUser();
    try {
      if (user != null) preferences = await repository.getPreferences();
      await _reload();
      if (created != null && !isPartnerApplicationPending) {
        throw const AppFailure(
          'A conta foi criada, mas a solicitação de empresa não foi encontrada.',
        );
      }
    } catch (error) {
      if (created == null) rethrow;
      Object? signOutError;
      try {
        await repository.signOut();
      } catch (failure) {
        signOutError = failure;
      }
      user = null;
      preferences = const AccessibilityPreferences();
      await _reload();
      _changed();
      throw AppFailure(
        'A conta foi criada, mas não foi possível carregar a solicitação da empresa. Entre com o e-mail e a senha; não tente cadastrar novamente. Detalhes: $error${signOutError == null ? '' : ' Falha ao encerrar a sessão: $signOutError'}',
      );
    }
    _changed();
  }

  Future<void> createAdminAccount(
    String name,
    String email,
    String password,
  ) async {
    if (user?.role != UserRole.admin)
      throw const AppFailure(
        'Somente administradores podem criar outra conta administrativa.',
      );
    await repository.createAdminAccount(name, email, password);
    await _reload();
    _changed();
  }

  Future<PartnerCompany> submitPartnerApplication({
    required String companyName,
    required String documentId,
    required String city,
    required String commercialContact,
    required String responsibleName,
    required String accessibilitySummary,
  }) async {
    final result = await repository.submitPartnerApplication(
      companyName: companyName,
      documentId: documentId,
      city: city,
      neighborhood: '',
      commercialContact: commercialContact,
      responsibleName: responsibleName,
      accessibilitySummary: accessibilitySummary,
    );
    await _reload();
    _changed();
    return result;
  }

  Future<void> logout() async {
    await repository.signOut();
    user = null;
    preferences = const AccessibilityPreferences();
    await _reload();
    _changed();
  }

  Future<void> updateAlias(String publicAlias, bool rankingVisible) async {
    user = await repository.updatePublicAlias(
      publicAlias: publicAlias,
      rankingVisible: rankingVisible,
    );
    await _reload();
    _changed();
  }

  Future<BarrierReport> create(NewReport input) async {
    final report = await repository.createReport(input);
    await _reload();
    _changed();
    return report;
  }

  Future<void> updateOwnPendingReport(
    String id,
    NewReport report, {
    required bool removePhoto,
  }) async {
    await repository.updateOwnPendingReport(
      id,
      report,
      removePhoto: removePhoto,
    );
    await _reload();
    _changed();
  }

  Future<void> deleteOwnPendingReport(String id) async {
    await repository.deleteOwnPendingReport(id);
    await _reload();
    _changed();
  }

  Future<void> setReportPriority(String id, ReportPriority priority) async {
    await repository.setReportPriority(id, priority);
    await _reload();
    _changed();
  }

  Future<BarrierReport> moderate({
    required String reportId,
    required ModerationStatus moderationStatus,
    String note = '',
    String? duplicateOfReportId,
    ReportStatus? resolutionStatus,
  }) async {
    final updated = await repository.moderateReport(
      reportId: reportId,
      moderationStatus: moderationStatus,
      note: note,
      duplicateOfReportId: duplicateOfReportId,
      resolutionStatus: resolutionStatus,
    );
    await _reload();
    _changed();
    return updated;
  }

  Future<void> assignReport(String reportId, String partnerId) async {
    await repository.assignReport(reportId, partnerId);
    await _reload();
    _changed();
  }

  Future<void> updateAssignedReport(
    String reportId,
    ReportStatus status,
    String note,
  ) async {
    await repository.updateAssignedReport(reportId, status, note);
    await _reload();
    _changed();
  }

  Future<bool> validateResolution(String reportId) async {
    final credited = await repository.validateResolution(reportId);
    await _reload();
    _changed();
    return credited;
  }

  Future<void> setPointsPerReport(int points) async {
    await repository.updatePointsPerReport(points);
    await _reload();
    _changed();
  }

  Future<void> setPointsPerResolution(int points) async {
    await repository.updatePointsPerResolution(points);
    await _reload();
    _changed();
  }

  Future<ServiceRedemption> redeem(
    String offerId,
    String idempotencyKey,
  ) async {
    final redemption = await repository.redeemOffer(
      offerId: offerId,
      idempotencyKey: idempotencyKey,
    );
    await _reload();
    _changed();
    return redemption;
  }

  Future<ServiceRedemption> cancelRedemption(
    String redemptionId, {
    bool expired = false,
  }) async {
    final updated = await repository.cancelOrExpireRedemption(
      redemptionId,
      expired: expired,
    );
    await _reload();
    _changed();
    return updated;
  }

  Future<PartnerCompany> reviewPartner({
    required String partnerId,
    required PartnerApprovalStatus decision,
    String note = '',
  }) async {
    final updated = await repository.reviewPartner(
      partnerId: partnerId,
      decision: decision,
      note: note,
    );
    await _reload();
    _changed();
    return updated;
  }

  Future<PartnerOffer> saveOffer({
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
    final saved = await repository.savePartnerOffer(
      offerId: offerId,
      title: title,
      description: description,
      pointsCost: pointsCost,
      stockTotal: stockTotal,
      validUntil: validUntil,
      usageTerms: usageTerms,
      accessibilityInfo: accessibilityInfo,
      isActive: isActive,
    );
    await _reload();
    _changed();
    return saved;
  }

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
    final offer = await repository.saveOrganizationReward(
      offerId: offerId,
      partnerId: partnerId,
      audience: audience,
      title: title,
      description: description,
      pointsCost: pointsCost,
      stockTotal: stockTotal,
      validUntil: validUntil,
      usageTerms: usageTerms,
      accessibilityInfo: accessibilityInfo,
      isActive: isActive,
    );
    await _reload();
    _changed();
    return offer;
  }

  Future<void> deleteOrganizationReward(String offerId) async {
    await repository.deleteOrganizationReward(offerId);
    await _reload();
    _changed();
  }

  Future<ServiceRedemption> validateCode(String code) async {
    final validated = await repository.validateRedemptionCode(code);
    await _reload();
    _changed();
    return validated;
  }

  Future<void> refresh() async {
    await _reload();
    _changed();
  }

  BarrierReport? report(String id) =>
      reports.where((r) => r.id == id).firstOrNull;

  Future<void> setPreferences(AccessibilityPreferences value) async {
    await repository.savePreferences(value);
    preferences = value;
    _changed();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

String errorMessage(Object error) => error is AppFailure
    ? error.message
    : 'Não foi possível concluir. Tente novamente.';
