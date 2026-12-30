/// Response model for `GET https://hrms.luckyenterprise.co/api/awards`.
class AwardsResponse {
  final bool? status;
  final String? message;
  final List<AwardItem> data;

  const AwardsResponse({
    this.status,
    this.message,
    this.data = const [],
  });

  /// Returns only awards that have a valid non-null `certificate_url`.
  List<AwardItem> get visibleAwards => data
      .where((item) => item.resolvedCertificateUrl != null)
      .toList(growable: false);

  factory AwardsResponse.fromJson(Map<String, dynamic> json) {
    final rawData = json['data'];
    final items = <AwardItem>[];
    if (rawData is List) {
      for (final entry in rawData) {
        if (entry is Map<String, dynamic>) {
          items.add(AwardItem.fromJson(entry));
        } else if (entry is Map) {
          items.add(AwardItem.fromJson(Map<String, dynamic>.from(entry)));
        }
      }
    }

    return AwardsResponse(
      status: _parseBool(json['status'] ?? json['result']),
      message: json['message'] is List
          ? (json['message'] as List).join(', ')
          : json['message']?.toString(),
      data: items,
    );
  }
}

/// Individual award entry returned inside `AwardsResponse.data`.
class AwardItem {
  final int? id;
  final int? employeeId;
  final int? awardTypeId;
  final String? awardDate;
  final String? gift;
  final String? monetaryValue;
  final String? description;
  final String? certificate;
  final String? photo;
  final String? status;
  final String? certificateUrl;
  final String? photoUrl;
  final AwardType? awardType;
  final AwardEmployee? employee;

  const AwardItem({
    this.id,
    this.employeeId,
    this.awardTypeId,
    this.awardDate,
    this.gift,
    this.monetaryValue,
    this.description,
    this.certificate,
    this.photo,
    this.status,
    this.certificateUrl,
    this.photoUrl,
    this.awardType,
    this.employee,
  });

  /// Uses only `certificate_url` as the banner image; returns `null` when
  /// absent, `"null"`, or not a valid HTTP(S) URL so the item is not shown.
  String? get resolvedCertificateUrl {
    final raw = certificateUrl?.trim();
    if (raw == null || raw.isEmpty || raw.toLowerCase() == 'null') {
      return null;
    }
    final uri = Uri.tryParse(raw);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      return null;
    }
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') {
      return null;
    }
    return raw;
  }

  factory AwardItem.fromJson(Map<String, dynamic> json) {
    final rawAwardType = json['award_type'];
    final rawEmployee = json['employee'];

    return AwardItem(
      id: _parseInt(json['id']),
      employeeId: _parseInt(json['employee_id']),
      awardTypeId: _parseInt(json['award_type_id']),
      awardDate: json['award_date']?.toString(),
      gift: json['gift']?.toString(),
      monetaryValue: json['monetary_value']?.toString(),
      description: json['description']?.toString(),
      certificate: json['certificate']?.toString(),
      photo: json['photo']?.toString(),
      status: json['status']?.toString(),
      certificateUrl: json['certificate_url']?.toString(),
      photoUrl: json['photo_url']?.toString(),
      awardType: rawAwardType is Map<String, dynamic>
          ? AwardType.fromJson(rawAwardType)
          : (rawAwardType is Map
              ? AwardType.fromJson(Map<String, dynamic>.from(rawAwardType))
              : null),
      employee: rawEmployee is Map<String, dynamic>
          ? AwardEmployee.fromJson(rawEmployee)
          : (rawEmployee is Map
              ? AwardEmployee.fromJson(Map<String, dynamic>.from(rawEmployee))
              : null),
    );
  }
}

/// Nested `award_type` metadata on an [AwardItem].
class AwardType {
  final int? id;
  final String? name;
  final String? description;
  final String? status;

  const AwardType({
    this.id,
    this.name,
    this.description,
    this.status,
  });

  factory AwardType.fromJson(Map<String, dynamic> json) {
    return AwardType(
      id: _parseInt(json['id']),
      name: json['name']?.toString(),
      description: json['description']?.toString(),
      status: json['status']?.toString(),
    );
  }
}

/// Nested `employee` metadata on an [AwardItem].
class AwardEmployee {
  final int? id;
  final String? name;
  final String? email;

  const AwardEmployee({
    this.id,
    this.name,
    this.email,
  });

  factory AwardEmployee.fromJson(Map<String, dynamic> json) {
    return AwardEmployee(
      id: _parseInt(json['id']),
      name: json['name']?.toString(),
      email: json['email']?.toString(),
    );
  }
}

int? _parseInt(dynamic value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value.toString().trim());
}

bool? _parseBool(dynamic rawResult) {
  if (rawResult is bool) return rawResult;
  final normalized = rawResult?.toString().trim().toLowerCase();
  if (normalized == 'true' || normalized == '1') return true;
  if (normalized == 'false' || normalized == '0') return false;
  return null;
}
