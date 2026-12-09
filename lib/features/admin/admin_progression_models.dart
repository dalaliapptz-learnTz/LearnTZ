/// Live learner-progression analytics from `get_admin_progression_analytics`.
/// All values are computed server-side from learner_topic_mastery,
/// learner_daily_activity and learner_gamification_profiles (single source
/// of truth shared with learner/parent dashboards).
class AdminProgressionAnalytics {
  const AdminProgressionAnalytics({
    this.countryCode,
    required this.totalLearners,
    required this.activeLearners7d,
    required this.activeLearners30d,
    required this.averageMasteryPercent,
    required this.completionRatePercent,
    required this.averageStreakDays,
    required this.atRiskCount,
    required this.masteryDistribution,
    required this.engagementTrend,
    required this.subjectMastery,
    required this.atRiskLearners,
    this.generatedAt,
  });

  factory AdminProgressionAnalytics.fromJson(Map<String, dynamic> json) {
    final rawDist = json['mastery_distribution'] as Map<String, dynamic>? ?? const {};
    return AdminProgressionAnalytics(
      countryCode: json['country_code'] as String?,
      totalLearners: (json['total_learners'] as num?)?.toInt() ?? 0,
      activeLearners7d: (json['active_learners_7d'] as num?)?.toInt() ?? 0,
      activeLearners30d: (json['active_learners_30d'] as num?)?.toInt() ?? 0,
      averageMasteryPercent:
          (json['average_mastery_percent'] as num?)?.toDouble() ?? 0,
      completionRatePercent:
          (json['completion_rate_percent'] as num?)?.toDouble() ?? 0,
      averageStreakDays: (json['average_streak_days'] as num?)?.toDouble() ?? 0,
      atRiskCount: (json['at_risk_count'] as num?)?.toInt() ?? 0,
      masteryDistribution: MasteryDistribution.fromJson(rawDist),
      engagementTrend: ((json['engagement_trend'] as List<dynamic>?) ?? const [])
          .whereType<Map>()
          .map((m) => EngagementTrendPoint.fromJson(Map<String, dynamic>.from(m)))
          .toList(growable: false),
      subjectMastery: ((json['subject_mastery'] as List<dynamic>?) ?? const [])
          .whereType<Map>()
          .map((m) => AdminSubjectMastery.fromJson(Map<String, dynamic>.from(m)))
          .toList(growable: false),
      atRiskLearners: ((json['at_risk_learners'] as List<dynamic>?) ?? const [])
          .whereType<Map>()
          .map((m) => AtRiskLearner.fromJson(Map<String, dynamic>.from(m)))
          .toList(growable: false),
      generatedAt: json['generated_at'] == null
          ? null
          : DateTime.tryParse(json['generated_at'] as String),
    );
  }

  final String? countryCode;
  final int totalLearners;
  final int activeLearners7d;
  final int activeLearners30d;
  final double averageMasteryPercent;
  final double completionRatePercent;
  final double averageStreakDays;
  final int atRiskCount;
  final MasteryDistribution masteryDistribution;
  final List<EngagementTrendPoint> engagementTrend;
  final List<AdminSubjectMastery> subjectMastery;
  final List<AtRiskLearner> atRiskLearners;
  final DateTime? generatedAt;
}

class MasteryDistribution {
  const MasteryDistribution({
    this.notStarted = 0,
    this.beginning = 0,
    this.developing = 0,
    this.proficient = 0,
    this.mastered = 0,
  });
  factory MasteryDistribution.fromJson(Map<String, dynamic> json) {
    return MasteryDistribution(
      notStarted: (json['not_started'] as num?)?.toInt() ?? 0,
      beginning: (json['beginning'] as num?)?.toInt() ?? 0,
      developing: (json['developing'] as num?)?.toInt() ?? 0,
      proficient: (json['proficient'] as num?)?.toInt() ?? 0,
      mastered: (json['mastered'] as num?)?.toInt() ?? 0,
    );
  }
  final int notStarted;
  final int beginning;
  final int developing;
  final int proficient;
  final int mastered;
}

class EngagementTrendPoint {
  const EngagementTrendPoint({required this.date, required this.activeLearners});
  factory EngagementTrendPoint.fromJson(Map<String, dynamic> json) {
    return EngagementTrendPoint(
      date: json['date'] as String? ?? '',
      activeLearners: (json['active_learners'] as num?)?.toInt() ?? 0,
    );
  }
  final String date;
  final int activeLearners;
}

class AdminSubjectMastery {
  const AdminSubjectMastery({
    required this.subjectId,
    required this.subjectName,
    required this.averageMasteryPercent,
    required this.learnersCount,
    required this.masteredTopics,
  });
  factory AdminSubjectMastery.fromJson(Map<String, dynamic> json) {
    return AdminSubjectMastery(
      subjectId: json['subject_id'] as String? ?? '',
      subjectName: json['subject_name'] as String? ?? '',
      averageMasteryPercent:
          (json['average_mastery_percent'] as num?)?.toDouble() ?? 0,
      learnersCount: (json['learners_count'] as num?)?.toInt() ?? 0,
      masteredTopics: (json['mastered_topics'] as num?)?.toInt() ?? 0,
    );
  }
  final String subjectId;
  final String subjectName;
  final double averageMasteryPercent;
  final int learnersCount;
  final int masteredTopics;
}

class AtRiskLearner {
  const AtRiskLearner({
    required this.learnerId,
    required this.firstName,
    required this.lastName,
    this.countryCode,
    required this.masteryPercent,
    this.lastActivityDate,
    required this.riskReason,
  });
  factory AtRiskLearner.fromJson(Map<String, dynamic> json) {
    return AtRiskLearner(
      learnerId: json['learner_id'] as String? ?? '',
      firstName: json['first_name'] as String? ?? '',
      lastName: json['last_name'] as String? ?? '',
      countryCode: json['country_code'] as String?,
      masteryPercent: (json['mastery_percent'] as num?)?.toDouble() ?? 0,
      lastActivityDate: json['last_activity_date']?.toString(),
      riskReason: json['risk_reason'] as String? ?? '',
    );
  }
  final String learnerId;
  final String firstName;
  final String lastName;
  final String? countryCode;
  final double masteryPercent;
  final String? lastActivityDate;
  final String riskReason;
  String get fullName => '$firstName $lastName'.trim();
}
