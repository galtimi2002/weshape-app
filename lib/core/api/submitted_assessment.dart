import 'package:flutter/material.dart' show DateUtils;

/// A finished assessment the backend has kept (POST /api/v1/assessments).
class SubmittedAssessment {
  const SubmittedAssessment({
    required this.reportNumber,
    required this.madeOn,
    required this.validUntil,
    this.address = '',
    this.tier = 'FREE',
    this.regenerable = false,
    this.generatedOn,
    this.regenerableUntil,
    this.name,
  });

  factory SubmittedAssessment.fromJson(Map<String, dynamic> json) => SubmittedAssessment(
        reportNumber: json['reportNumber'] as String,
        madeOn: DateTime.parse(json['madeOn'] as String),
        validUntil: DateTime.parse(json['validUntil'] as String),
        address: json['address'] as String? ?? '',
        tier: json['tier'] as String? ?? 'FREE',
        regenerable: json['regenerable'] as bool? ?? false,
        generatedOn: _date(json['generatedOn']),
        regenerableUntil: _date(json['regenerableUntil']),
        name: json['name'] as String?,
      );

  static DateTime? _date(Object? v) => v is String ? DateTime.parse(v) : null;

  /// The place as the app named it when it was sent ("Strada X 29, Cluj-Napoca"); may be empty.
  final String address;

  /// WSE-date-time-NNNNN-initials-country-tier, e.g. WSE-2026-12-06-13-10-45-00001-GT-RO-PREMIUM.
  final String reportNumber;

  /// The day it was made, and the last day the report is valid (the last day of the month before,
  /// a year on).
  final DateTime madeOn;
  final DateTime validUntil;

  /// The report type: FREE, PREMIUM1 (one-time) or PREMIUM2 (regenerable for a year) (Gál Timea, 2026-12-15).
  final String tier;

  /// Whether the report is regenerated on fresh data (PREMIUM2 only).
  final bool regenerable;

  /// The day the report was last made (first opened, or regenerated); null until it is first opened.
  final DateTime? generatedOn;

  /// Updated report only: the last day it may be regenerated (a year from buying it).
  final DateTime? regenerableUntil;

  /// The person's own name for it (at most 60 characters); null when not given. The report number stays its
  /// identifier; the name is only shown in the app and names the downloaded file (Gál Timea, 2026-12-15).
  final String? name;

  /// The downloaded file's name: the person's name for it when there is one, else the report number.
  String get fileName {
    final own = name?.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    return '${own == null || own.isEmpty ? reportNumber : own}.pdf';
  }

  /// Saved assessments are kept 3 years from the day they were answered, then deleted (Gál Timea, 2026-12-15).
  DateTime get deletedOn => DateTime(madeOn.year + 3, madeOn.month, madeOn.day);

  /// Regenerating is still allowed today; after that the kept report can only be downloaded.
  bool get canRegenerate =>
      regenerable && regenerableUntil != null && !DateUtils.dateOnly(DateTime.now()).isAfter(regenerableUntil!);
}

/// One page of the saved assessments (GET /api/v1/assessments): at most [pageSize], newest first, and how many
/// there are in all, or match the search (Gál Timea, 2026-12-15: 20 on a page, the pages only once there are more).
class AssessmentPage {
  const AssessmentPage({required this.items, required this.total, this.page = 0, this.pageSize = 20});

  factory AssessmentPage.fromJson(Map<String, dynamic> json) => AssessmentPage(
        items: [for (final j in json['items'] as List<dynamic>) SubmittedAssessment.fromJson(j as Map<String, dynamic>)],
        total: (json['total'] as num).toInt(),
        page: (json['page'] as num?)?.toInt() ?? 0,
        pageSize: (json['pageSize'] as num?)?.toInt() ?? 20,
      );

  final List<SubmittedAssessment> items;
  final int total;

  /// This page, from 0.
  final int page;
  final int pageSize;

  /// How many pages there are; at least one.
  int get pages => total <= pageSize ? 1 : (total + pageSize - 1) ~/ pageSize;
}
