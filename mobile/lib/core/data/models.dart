import 'dart:convert';
import 'dart:typed_data';

const demoOrganizationId = 'osm-community';
const demoOrganizationName = 'Comunidade Ponto Cego · OpenStreetMap';
const demoEmail = 'comunidade@pontocego.demo';
const demoPartnerEmail = 'parceiro@pontocego.demo';
const demoAdminEmail = 'admin@pontocego.demo';
const demoPassword = 'PontoCego123!';
const defaultPointsPerReport = 50;

class AppFailure implements Exception {
  const AppFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

enum UserRole {
  user('Comunidade'),
  partner('Empresa parceira'),
  admin('Moderação e gestão');

  const UserRole(this.label);
  final String label;
}

enum ModerationStatus {
  pending('Aguardando validação'),
  approved('Aprovado'),
  rejected('Rejeitado'),
  duplicate('Duplicado');

  const ModerationStatus(this.label);
  final String label;
}

enum ReportStatus {
  open('Aberta'),
  review('Em análise'),
  progress('Em andamento'),
  resolved('Resolvida');

  const ReportStatus(this.label);
  final String label;
}

enum ReportPriority {
  low('Baixa'),
  normal('Normal'),
  high('Alta'),
  urgent('Urgente');

  const ReportPriority(this.label);
  final String label;
}

enum Category {
  mobility('Mobilidade'),
  signage('Sinalização'),
  access('Acesso'),
  communication('Comunicação'),
  other('Outros');

  const Category(this.label);
  final String label;
}

enum PointTransactionType {
  creditResolution('Credit for resolved barrier'),
  creditReport('Crédito por relato aprovado'),
  debitRedemption('Resgate de serviço'),
  refundRedemption('Estorno de resgate');

  const PointTransactionType(this.label);
  final String label;
}

enum PartnerApprovalStatus {
  pending('Em análise'),
  approved('Aprovada'),
  rejected('Rejeitada');

  const PartnerApprovalStatus(this.label);
  final String label;
}

enum RewardAudience { community, partner }

enum RedemptionStatus {
  active('Ativo'),
  used('Utilizado'),
  cancelled('Cancelado'),
  expired('Expirado');

  const RedemptionStatus(this.label);
  final String label;
}

class CommunityUser {
  const CommunityUser({
    required this.id,
    required this.name,
    required this.email,
    required this.organizationId,
    this.publicAlias,
    this.rankingVisible = true,
    this.role = UserRole.user,
    this.organizationName = demoOrganizationName,
    this.partnerCompanyId,
  });

  final String id, name, email, organizationId, organizationName;
  final String? publicAlias;
  final bool rankingVisible;
  final UserRole role;
  final String? partnerCompanyId;

  String get displayAlias {
    final alias = publicAlias?.trim();
    if (alias != null && alias.isNotEmpty) return alias;
    final first = name.trim().split(' ').first;
    final suffix = id.length >= 4 ? id.substring(0, 4) : id;
    return '$first #$suffix';
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'publicAlias': displayAlias,
    'rankingVisible': rankingVisible,
    'email': email,
    'role': role.name,
    'organizationId': organizationId,
    'organizationName': organizationName,
    'partnerCompanyId': partnerCompanyId,
  };

  factory CommunityUser.fromJson(Map<String, dynamic> json) => CommunityUser(
    id: json['id'] as String,
    name: json['name'] as String,
    publicAlias: json['publicAlias'] as String?,
    rankingVisible: json['rankingVisible'] != false,
    email: json['email'] as String,
    role: UserRole.values.firstWhere(
      (r) => r.name == json['role'],
      orElse: () => UserRole.user,
    ),
    organizationId: json['organizationId'] as String? ?? demoOrganizationId,
    organizationName:
        json['organizationName'] as String? ?? demoOrganizationName,
    partnerCompanyId: json['partnerCompanyId'] as String?,
  );
}

class Location {
  const Location(
    this.id,
    this.block,
    this.room, {
    this.organizationId = demoOrganizationId,
    this.osmPlaceId,
    this.osmDisplayName,
    this.city,
    this.neighborhood,
    this.latitude,
    this.longitude,
    this.source = 'osm',
  });

  final String id, block, room, organizationId, source;
  final String? osmPlaceId, osmDisplayName, city, neighborhood;
  final double? latitude, longitude;

  String get label => '$block · $room';

  String get publicAreaLabel {
    final c = city?.trim();
    final n = neighborhood?.trim();
    if (c != null && c.isNotEmpty && n != null && n.isNotEmpty) {
      return '$c · $n';
    }
    if (c != null && c.isNotEmpty) return c;
    return block;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'block': block,
    'room': room,
    'organizationId': organizationId,
    'osmPlaceId': osmPlaceId,
    'osmDisplayName': osmDisplayName,
    'city': city,
    'neighborhood': neighborhood,
    'latitude': latitude,
    'longitude': longitude,
    'source': source,
  };

  factory Location.fromJson(Map<String, dynamic> j) => Location(
    j['id'] as String,
    j['block'] as String,
    j['room'] as String,
    organizationId: j['organizationId'] as String? ?? demoOrganizationId,
    osmPlaceId: j['osmPlaceId'] as String?,
    osmDisplayName: j['osmDisplayName'] as String?,
    city: j['city'] as String?,
    neighborhood: j['neighborhood'] as String?,
    latitude: (j['latitude'] as num?)?.toDouble(),
    longitude: (j['longitude'] as num?)?.toDouble(),
    source: j['source'] as String? ?? 'osm',
  );
}

const demoLocations = [
  Location(
    'osm-praca-se',
    'São Paulo · Sé',
    'Praça da Sé (OpenStreetMap)',
    osmPlaceId: 'osm-relation-praca-se',
    osmDisplayName: 'Praça da Sé, Sé, São Paulo, SP, Brasil',
    city: 'São Paulo',
    neighborhood: 'Sé',
    latitude: -23.55052,
    longitude: -46.63331,
  ),
  Location(
    'osm-paulista-masp',
    'São Paulo · Bela Vista',
    'Avenida Paulista · MASP (OpenStreetMap)',
    osmPlaceId: 'osm-way-paulista-masp',
    osmDisplayName: 'Avenida Paulista, Bela Vista, São Paulo, SP, Brasil',
    city: 'São Paulo',
    neighborhood: 'Bela Vista',
    latitude: -23.56141,
    longitude: -46.65588,
  ),
  Location(
    'osm-ibirapuera',
    'São Paulo · Vila Mariana',
    'Parque Ibirapuera · Portão Principal (OpenStreetMap)',
    osmPlaceId: 'osm-way-ibirapuera',
    osmDisplayName: 'Parque Ibirapuera, Vila Mariana, São Paulo, SP, Brasil',
    city: 'São Paulo',
    neighborhood: 'Vila Mariana',
    latitude: -23.58742,
    longitude: -46.65763,
  ),
  Location(
    'osm-estacao-luz',
    'São Paulo · Luz',
    'Estação da Luz · Acesso Calçada (OpenStreetMap)',
    osmPlaceId: 'osm-node-estacao-luz',
    osmDisplayName: 'Estação da Luz, Luz, São Paulo, SP, Brasil',
    city: 'São Paulo',
    neighborhood: 'Luz',
    latitude: -23.53503,
    longitude: -46.63529,
  ),
  Location(
    'osm-curitiba-tiradentes',
    'Curitiba · Centro',
    'Praça Tiradentes (OpenStreetMap)',
    osmPlaceId: 'osm-way-praca-tiradentes-cwb',
    osmDisplayName: 'Praça Tiradentes, Centro, Curitiba, PR, Brasil',
    city: 'Curitiba',
    neighborhood: 'Centro',
    latitude: -25.42895,
    longitude: -49.27158,
  ),
  Location(
    'osm-bh-praca-sete',
    'Belo Horizonte · Centro',
    'Praça Sete de Setembro (OpenStreetMap)',
    osmPlaceId: 'osm-node-praca-sete-bh',
    osmDisplayName:
        'Praça Sete de Setembro, Centro, Belo Horizonte, MG, Brasil',
    city: 'Belo Horizonte',
    neighborhood: 'Centro',
    latitude: -19.91905,
    longitude: -43.93867,
  ),
];

class ReportUpdate {
  const ReportUpdate({
    required this.status,
    required this.note,
    required this.at,
    this.actorId,
  });
  final ReportStatus status;
  final String note;
  final DateTime at;
  final String? actorId;
  Map<String, dynamic> toJson() => {
    'status': status.name,
    'note': note,
    'at': at.toUtc().toIso8601String(),
    'actorId': actorId,
  };
  factory ReportUpdate.fromJson(Map<String, dynamic> j) => ReportUpdate(
    status: ReportStatus.values.byName(j['status'] as String),
    note: j['note'] as String,
    at: DateTime.parse(j['at'] as String),
    actorId: j['actorId'] as String?,
  );
}

class BarrierReport {
  const BarrierReport({
    required this.id,
    required this.organizationId,
    required this.authorId,
    required this.locationId,
    required this.title,
    required this.description,
    required this.category,
    required this.status,
    required this.createdAt,
    required this.updates,
    this.moderationStatus = ModerationStatus.pending,
    this.expectedPoints = defaultPointsPerReport,
    this.moderationNote,
    this.duplicateOfReportId,
    this.publicAreaLabel = 'Área urbana pública',
    this.exactLocationDetail,
    this.isOwn,
    this.isAssignedToViewer = false,
    this.photoBase64,
    this.photoPath,
    this.locationSnapshot,
    this.assignedPartnerId,
    this.resolutionValidated = false,
    this.priority = ReportPriority.normal,
  });

  final String id, organizationId, authorId, locationId, title, description;
  final Category category;
  final ReportStatus status;
  final ModerationStatus moderationStatus;
  final int expectedPoints;
  final String? moderationNote, duplicateOfReportId, exactLocationDetail;
  final String publicAreaLabel;
  final bool? isOwn;
  final bool isAssignedToViewer;
  final DateTime createdAt;
  final List<ReportUpdate> updates;
  final String? photoBase64, photoPath;
  final Location? locationSnapshot;
  final String? assignedPartnerId;
  final bool resolutionValidated;
  final ReportPriority priority;

  bool canViewPrivateDetails(CommunityUser? viewer) {
    if (viewer == null) return false;
    if (isOwn == true || isAssignedToViewer) return true;
    return viewer.id == authorId || viewer.role == UserRole.admin;
  }

  Location get location =>
      locationSnapshot ??
      demoLocations.firstWhere(
        (l) => l.id == locationId && l.organizationId == organizationId,
        orElse: () => Location(
          locationId,
          publicAreaLabel,
          publicAreaLabel,
          organizationId: organizationId,
        ),
      );

  String displayLocation(CommunityUser? viewer) =>
      canViewPrivateDetails(viewer) ? location.label : publicAreaLabel;

  Uint8List? get photoBytes =>
      photoBase64 == null ? null : base64Decode(photoBase64!);

  Map<String, dynamic> toJson() => {
    'id': id,
    'organizationId': organizationId,
    'authorId': authorId,
    'locationId': locationId,
    'title': title,
    'description': description,
    'category': category.name,
    'status': status.name,
    'moderationStatus': moderationStatus.name,
    'expectedPoints': expectedPoints,
    'moderationNote': moderationNote,
    'duplicateOfReportId': duplicateOfReportId,
    'publicAreaLabel': publicAreaLabel,
    'exactLocationDetail': exactLocationDetail,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'updates': updates.map((u) => u.toJson()).toList(),
    'photoBase64': photoBase64,
    'photoPath': photoPath,
    'locationSnapshot': locationSnapshot?.toJson(),
    'assignedPartnerId': assignedPartnerId,
    'resolutionValidated': resolutionValidated,
    'priority': priority.name,
    'isAssignedToViewer': isAssignedToViewer,
  };

  factory BarrierReport.fromJson(Map<String, dynamic> j) => BarrierReport(
    id: j['id'] as String,
    organizationId: j['organizationId'] as String,
    authorId: j['authorId'] as String,
    locationId: j['locationId'] as String,
    title: j['title'] as String,
    description: j['description'] as String,
    category: Category.values.byName(j['category'] as String),
    status: ReportStatus.values.byName(j['status'] as String),
    moderationStatus: ModerationStatus.values.firstWhere(
      (m) => m.name == j['moderationStatus'],
      orElse: () => ModerationStatus.pending,
    ),
    expectedPoints:
        (j['expectedPoints'] as num?)?.toInt() ?? defaultPointsPerReport,
    moderationNote: j['moderationNote'] as String?,
    duplicateOfReportId: j['duplicateOfReportId'] as String?,
    publicAreaLabel: j['publicAreaLabel'] as String? ?? 'Área urbana pública',
    exactLocationDetail: j['exactLocationDetail'] as String?,
    createdAt: DateTime.parse(j['createdAt'] as String),
    updates: (j['updates'] as List)
        .map((u) => ReportUpdate.fromJson(Map<String, dynamic>.from(u as Map)))
        .toList(),
    photoBase64: j['photoBase64'] as String?,
    photoPath: j['photoPath'] as String?,
    locationSnapshot: j['locationSnapshot'] is Map
        ? Location.fromJson(
            Map<String, dynamic>.from(j['locationSnapshot'] as Map),
          )
        : null,
    assignedPartnerId: j['assignedPartnerId'] as String?,
    resolutionValidated: j['resolutionValidated'] == true,
    priority: ReportPriority.values.firstWhere(
      (p) => p.name == j['priority'],
      orElse: () => ReportPriority.normal,
    ),
    isAssignedToViewer: j['isAssignedToViewer'] == true,
  );
}

class NewReport {
  const NewReport({
    required this.title,
    required this.description,
    required this.category,
    required this.locationId,
    this.location,
    this.exactLocationDetail,
    this.photoBase64,
  });
  final String title, description, locationId;
  final Location? location;
  final String? exactLocationDetail;
  final Category category;
  final String? photoBase64;
}

class PointTransaction {
  const PointTransaction({
    required this.id,
    required this.userId,
    required this.type,
    required this.amount,
    required this.note,
    required this.createdAt,
    this.reportId,
    this.redemptionId,
  });

  final String id, userId, note;
  final PointTransactionType type;
  final int amount;
  final DateTime createdAt;
  final String? reportId, redemptionId;

  Map<String, dynamic> toJson() => {
    'id': id,
    'userId': userId,
    'type': type.name,
    'amount': amount,
    'reportId': reportId,
    'redemptionId': redemptionId,
    'note': note,
    'createdAt': createdAt.toUtc().toIso8601String(),
  };

  factory PointTransaction.fromJson(Map<String, dynamic> j) => PointTransaction(
    id: j['id'] as String,
    userId: j['userId'] as String,
    type: PointTransactionType.values.byName(j['type'] as String),
    amount: (j['amount'] as num).toInt(),
    reportId: j['reportId'] as String?,
    redemptionId: j['redemptionId'] as String?,
    note: j['note'] as String,
    createdAt: DateTime.parse(j['createdAt'] as String),
  );
}

class LeaderboardEntry {
  const LeaderboardEntry({
    required this.rankPosition,
    required this.publicAlias,
    required this.earnedPoints,
    required this.approvedReportsCount,
    required this.isCurrentUser,
  });

  final int rankPosition;
  final String publicAlias;
  final int earnedPoints;
  final int approvedReportsCount;
  final bool isCurrentUser;
}

class UserWallet {
  const UserWallet({
    this.availableBalance = 0,
    this.earnedPoints = 0,
    this.spentPoints = 0,
    this.refundedPoints = 0,
    this.rankPosition,
    this.approvedReportsCount = 0,
    this.pointsPerApprovedReport = defaultPointsPerReport,
    this.pointsPerResolvedReport = defaultPointsPerReport,
  });

  final int availableBalance;
  final int earnedPoints;
  final int spentPoints;
  final int refundedPoints;
  final int? rankPosition;
  final int approvedReportsCount;
  final int pointsPerApprovedReport;
  final int pointsPerResolvedReport;
}

class PartnerCompany {
  const PartnerCompany({
    required this.id,
    required this.organizationId,
    required this.ownerUserId,
    required this.companyName,
    required this.documentId,
    required this.city,
    required this.neighborhood,
    required this.publicRegionLabel,
    required this.commercialContact,
    required this.responsibleName,
    required this.accessibilitySummary,
    required this.approvalStatus,
    required this.createdAt,
    this.osmPlaceId,
    this.reviewNote,
  });

  final String id,
      organizationId,
      ownerUserId,
      companyName,
      documentId,
      city,
      neighborhood,
      publicRegionLabel,
      commercialContact,
      responsibleName,
      accessibilitySummary;
  final String? osmPlaceId, reviewNote;
  final PartnerApprovalStatus approvalStatus;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => {
    'id': id,
    'organizationId': organizationId,
    'ownerUserId': ownerUserId,
    'companyName': companyName,
    'documentId': documentId,
    'city': city,
    'neighborhood': neighborhood,
    'publicRegionLabel': publicRegionLabel,
    'osmPlaceId': osmPlaceId,
    'commercialContact': commercialContact,
    'responsibleName': responsibleName,
    'accessibilitySummary': accessibilitySummary,
    'approvalStatus': approvalStatus.name,
    'reviewNote': reviewNote,
    'createdAt': createdAt.toUtc().toIso8601String(),
  };

  factory PartnerCompany.fromJson(Map<String, dynamic> j) => PartnerCompany(
    id: j['id'] as String,
    organizationId: j['organizationId'] as String? ?? demoOrganizationId,
    ownerUserId: j['ownerUserId'] as String,
    companyName: j['companyName'] as String,
    documentId: j['documentId'] as String,
    city: j['city'] as String,
    neighborhood: j['neighborhood'] as String? ?? '',
    publicRegionLabel:
        j['publicRegionLabel'] as String? ?? (j['city'] as String),
    osmPlaceId: j['osmPlaceId'] as String?,
    commercialContact: j['commercialContact'] as String,
    responsibleName: j['responsibleName'] as String,
    accessibilitySummary: j['accessibilitySummary'] as String? ?? '',
    approvalStatus: PartnerApprovalStatus.values.firstWhere(
      (s) => s.name == j['approvalStatus'],
      orElse: () => PartnerApprovalStatus.pending,
    ),
    reviewNote: j['reviewNote'] as String?,
    createdAt: DateTime.parse(j['createdAt'] as String),
  );
}

class PartnerOffer {
  const PartnerOffer({
    required this.id,
    required this.partnerId,
    required this.companyName,
    required this.city,
    required this.publicRegionLabel,
    required this.partnerAccessibilitySummary,
    required this.title,
    required this.description,
    required this.pointsCost,
    required this.stockTotal,
    required this.stockRemaining,
    required this.validUntil,
    required this.usageTerms,
    required this.accessibilityInfo,
    required this.isActive,
    this.audience = RewardAudience.community,
  });

  final String id,
      partnerId,
      companyName,
      city,
      publicRegionLabel,
      partnerAccessibilitySummary,
      title,
      description,
      usageTerms,
      accessibilityInfo;
  final int pointsCost, stockTotal, stockRemaining;
  final DateTime validUntil;
  final bool isActive;
  final RewardAudience audience;

  bool get isAvailable =>
      isActive &&
      stockRemaining > 0 &&
      validUntil.isAfter(DateTime.now().toUtc());

  Map<String, dynamic> toJson() => {
    'id': id,
    'partnerId': partnerId,
    'companyName': companyName,
    'city': city,
    'publicRegionLabel': publicRegionLabel,
    'partnerAccessibilitySummary': partnerAccessibilitySummary,
    'title': title,
    'description': description,
    'pointsCost': pointsCost,
    'stockTotal': stockTotal,
    'stockRemaining': stockRemaining,
    'validUntil': validUntil.toUtc().toIso8601String(),
    'usageTerms': usageTerms,
    'accessibilityInfo': accessibilityInfo,
    'isActive': isActive,
    'audience': audience.name,
  };

  factory PartnerOffer.fromJson(Map<String, dynamic> j) => PartnerOffer(
    id: j['id'] as String,
    partnerId: j['partnerId'] as String,
    companyName: j['companyName'] as String? ?? '',
    city: j['city'] as String? ?? '',
    publicRegionLabel: j['publicRegionLabel'] as String? ?? '',
    partnerAccessibilitySummary:
        j['partnerAccessibilitySummary'] as String? ?? '',
    title: j['title'] as String,
    description: j['description'] as String,
    pointsCost: (j['pointsCost'] as num).toInt(),
    stockTotal: (j['stockTotal'] as num).toInt(),
    stockRemaining: (j['stockRemaining'] as num).toInt(),
    validUntil: DateTime.parse(j['validUntil'] as String),
    usageTerms: j['usageTerms'] as String,
    accessibilityInfo: j['accessibilityInfo'] as String,
    isActive: j['isActive'] != false,
    audience: RewardAudience.values.firstWhere(
      (a) => a.name == j['audience'],
      orElse: () => RewardAudience.community,
    ),
  );
}

class ServiceRedemption {
  const ServiceRedemption({
    required this.id,
    required this.userId,
    required this.offerId,
    required this.partnerId,
    required this.offerTitle,
    required this.companyName,
    required this.idempotencyKey,
    required this.code,
    required this.pointsSpent,
    required this.status,
    required this.expiresAt,
    required this.createdAt,
    this.usedAt,
    this.cancelledAt,
    this.refundedAt,
    this.usageTerms = '',
    this.accessibilityInfo = '',
  });

  final String id,
      userId,
      offerId,
      partnerId,
      offerTitle,
      companyName,
      idempotencyKey,
      code,
      usageTerms,
      accessibilityInfo;
  final int pointsSpent;
  final RedemptionStatus status;
  final DateTime expiresAt, createdAt;
  final DateTime? usedAt, cancelledAt, refundedAt;

  Map<String, dynamic> toJson() => {
    'id': id,
    'userId': userId,
    'offerId': offerId,
    'partnerId': partnerId,
    'offerTitle': offerTitle,
    'companyName': companyName,
    'idempotencyKey': idempotencyKey,
    'code': code,
    'pointsSpent': pointsSpent,
    'status': status.name,
    'expiresAt': expiresAt.toUtc().toIso8601String(),
    'createdAt': createdAt.toUtc().toIso8601String(),
    'usedAt': usedAt?.toUtc().toIso8601String(),
    'cancelledAt': cancelledAt?.toUtc().toIso8601String(),
    'refundedAt': refundedAt?.toUtc().toIso8601String(),
    'usageTerms': usageTerms,
    'accessibilityInfo': accessibilityInfo,
  };

  factory ServiceRedemption.fromJson(Map<String, dynamic> j) =>
      ServiceRedemption(
        id: j['id'] as String,
        userId: j['userId'] as String,
        offerId: j['offerId'] as String,
        partnerId: j['partnerId'] as String,
        offerTitle: j['offerTitle'] as String? ?? 'Serviço parceiro',
        companyName: j['companyName'] as String? ?? 'Empresa parceira',
        idempotencyKey: j['idempotencyKey'] as String,
        code: j['code'] as String,
        pointsSpent: (j['pointsSpent'] as num).toInt(),
        status: RedemptionStatus.values.byName(j['status'] as String),
        expiresAt: DateTime.parse(j['expiresAt'] as String),
        createdAt: DateTime.parse(j['createdAt'] as String),
        usedAt: j['usedAt'] == null
            ? null
            : DateTime.parse(j['usedAt'] as String),
        cancelledAt: j['cancelledAt'] == null
            ? null
            : DateTime.parse(j['cancelledAt'] as String),
        refundedAt: j['refundedAt'] == null
            ? null
            : DateTime.parse(j['refundedAt'] as String),
        usageTerms: j['usageTerms'] as String? ?? '',
        accessibilityInfo: j['accessibilityInfo'] as String? ?? '',
      );
}

class AccessibilityPreferences {
  const AccessibilityPreferences({
    this.highContrast = false,
    this.reduceMotion = false,
    this.largeText = false,
  });
  final bool highContrast, reduceMotion, largeText;
  Map<String, dynamic> toJson() => {
    'highContrast': highContrast,
    'reduceMotion': reduceMotion,
    'largeText': largeText,
  };
  factory AccessibilityPreferences.fromJson(Map<String, dynamic> j) =>
      AccessibilityPreferences(
        highContrast: j['highContrast'] == true,
        reduceMotion: j['reduceMotion'] == true,
        largeText: j['largeText'] == true,
      );
}

class ReportFilter {
  const ReportFilter({
    this.query = '',
    this.status,
    this.moderationStatus,
    this.category,
    this.locationId,
    this.authorId,
  });
  final String query;
  final ReportStatus? status;
  final ModerationStatus? moderationStatus;
  final Category? category;
  final String? locationId, authorId;
  List<BarrierReport> apply(
    Iterable<BarrierReport> reports, {
    CommunityUser? viewer,
  }) {
    final needle = normalize(query.trim());
    return reports
        .where(
          (r) =>
              (status == null || r.status == status) &&
              (moderationStatus == null ||
                  r.moderationStatus == moderationStatus) &&
              (category == null || r.category == category) &&
              (locationId == null || r.locationId == locationId) &&
              (authorId == null || r.authorId == authorId) &&
              (needle.isEmpty ||
                  normalize(
                    '${r.title} ${r.displayLocation(viewer)} ${r.publicAreaLabel}',
                  ).contains(needle)),
        )
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }
}

String normalize(String value) {
  const from = 'áàâãäéèêëíìîïóòôõöúùûüç';
  const to = 'aaaaaeeeeiiiiooooouuuuc';
  var text = value.toLowerCase();
  for (var i = 0; i < from.length; i++) {
    text = text.replaceAll(from[i], to[i]);
  }
  return text;
}

String? requiredText(String? value, {int min = 1, int max = 500}) {
  final text = value?.trim() ?? '';
  if (text.isEmpty) return 'Preencha este campo.';
  if (text.length < min) return 'Use pelo menos $min caracteres.';
  if (text.length > max) return 'Use no máximo $max caracteres.';
  return null;
}

String? validateEmail(String? value) =>
    RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value?.trim() ?? '')
    ? null
    : 'Informe um e-mail válido.';

String? validatePassword(String? value) {
  if ((value ?? '').length < 8 ||
      !RegExp(r'[0-9]').hasMatch(value!) ||
      !RegExp(r'[a-zA-Z]').hasMatch(value)) {
    return 'Use 8 caracteres ou mais, com letras e números.';
  }
  return null;
}
