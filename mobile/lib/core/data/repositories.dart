import 'models.dart';

abstract interface class CommunityRepository
    implements
        AuthRepository,
        ReportsRepository,
        LocationsRepository,
        PreferencesRepository,
        GamificationRepository,
        PartnersRepository {
  Future<void> initialize();
}

abstract interface class AuthRepository {
  Future<CommunityUser?> currentUser();
  Future<CommunityUser> signIn(String email, String password);
  Future<CommunityUser> signUp(String name, String email, String password);
  Future<CommunityUser?> signUpPartner({
    required String name,
    required String email,
    required String password,
    required String companyName,
    required String documentId,
    required String city,
    required String commercialContact,
    required String accessibilitySummary,
  });
  Future<void> createAdminAccount(String name, String email, String password);
  Future<void> signOut();
  Future<CommunityUser> updatePublicAlias({
    required String publicAlias,
    required bool rankingVisible,
  });
}

abstract interface class ReportsRepository {
  Future<List<BarrierReport>> listReports();
  Future<BarrierReport?> getReport(String id);
  Future<BarrierReport> createReport(NewReport report);
  Future<void> updateOwnPendingReport(
    String reportId,
    NewReport report, {
    required bool removePhoto,
  });
  Future<void> deleteOwnPendingReport(String reportId);
  Future<void> setReportPriority(String reportId, ReportPriority priority);
  Future<BarrierReport> moderateReport({
    required String reportId,
    required ModerationStatus moderationStatus,
    String note = '',
    String? duplicateOfReportId,
    ReportStatus? resolutionStatus,
  });
  Future<void> assignReport(String reportId, String partnerId);
  Future<void> updateAssignedReport(
    String reportId,
    ReportStatus status,
    String note,
  );
  Future<bool> validateResolution(String reportId);
}

abstract interface class LocationsRepository {
  Future<List<Location>> listLocations();
}

abstract interface class PreferencesRepository {
  Future<AccessibilityPreferences> getPreferences();
  Future<void> savePreferences(AccessibilityPreferences preferences);
}

abstract interface class GamificationRepository {
  Future<UserWallet> getWallet();
  Future<List<PointTransaction>> listPointTransactions();
  Future<List<LeaderboardEntry>> getLeaderboard();
  Future<int> updatePointsPerReport(int points);
  Future<int> updatePointsPerResolution(int points);
}

abstract interface class PartnersRepository {
  Future<List<PartnerOffer>> listActiveCatalog();
  Future<List<ServiceRedemption>> listMyRedemptions();
  Future<List<ServiceRedemption>> listAllRedemptionsForAdmin();
  Future<ServiceRedemption> redeemOffer({
    required String offerId,
    required String idempotencyKey,
  });
  Future<ServiceRedemption> cancelOrExpireRedemption(
    String redemptionId, {
    bool expired = false,
  });
  Future<PartnerCompany?> getMyPartnerApplication();
  Future<List<PartnerCompany>> listAllPartnersForAdmin();
  Future<List<PartnerOffer>> listMyPartnerOffers();
  Future<List<PartnerOffer>> listOrganizationRewards();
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
  });
  Future<void> deleteOrganizationReward(String offerId);
  Future<List<ServiceRedemption>> listMyPartnerRedemptions();
  Future<PartnerCompany> submitPartnerApplication({
    required String companyName,
    required String documentId,
    required String city,
    required String neighborhood,
    required String commercialContact,
    required String responsibleName,
    required String accessibilitySummary,
    String? osmPlaceId,
  });
  Future<PartnerCompany> reviewPartner({
    required String partnerId,
    required PartnerApprovalStatus decision,
    String note = '',
  });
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
  });
  Future<ServiceRedemption> validateRedemptionCode(String code);
}
