String? _cleanOpt(dynamic value) {
  final s = value?.toString().trim();
  return (s != null && s.isNotEmpty) ? s : null;
}

double? _toOptDouble(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value.trim());
  return null;
}

String? _extractShiftLabel(dynamic value) {
  if (value == null) return null;
  if (value is Map) {
    final name = _cleanOpt(value['name'] ?? value['title']);
    final start = _cleanOpt(value['start_time']);
    final end = _cleanOpt(value['end_time']);
    if (name != null && start != null && end != null) {
      return '$name ($start - $end)';
    }
    return name;
  }
  return _cleanOpt(value);
}

String? _extractNameOrString(dynamic value) {
  if (value is Map) {
    return _cleanOpt(value['name'] ?? value['title']);
  }
  return _cleanOpt(value);
}

/// Basic employee details returned in `data.basic_information`.
class HrmsBasicInformation {
  final String? fullName;
  final String? employeeId;
  final String? email;
  final String? phoneNumber;
  final String? employeeCode;
  final String? dateOfBirth;
  final String? gender;

  const HrmsBasicInformation({
    this.fullName,
    this.employeeId,
    this.email,
    this.phoneNumber,
    this.employeeCode,
    this.dateOfBirth,
    this.gender,
  });

  factory HrmsBasicInformation.fromJson(Map<String, dynamic> json) {
    return HrmsBasicInformation(
      fullName: _cleanOpt(json['full_name']),
      employeeId: _cleanOpt(json['employee_id']),
      email: _cleanOpt(json['email']),
      phoneNumber: _cleanOpt(json['phone_number']),
      employeeCode: _cleanOpt(json['employee_code']),
      dateOfBirth: _cleanOpt(json['date_of_birth']),
      gender: _cleanOpt(json['gender']),
    );
  }
}

/// Employment details returned in `data.employment_details`.
class HrmsEmploymentDetails {
  final String? branch;
  final String? department;
  final String? designation;
  final String? staffType;
  final double? officeLatitude;
  final double? officeLongitude;
  final double? allowedRadiusMeters;
  final String? dateOfJoining;
  final String? employmentType;
  final String? shift;
  final String? attendancePolicy;

  const HrmsEmploymentDetails({
    this.branch,
    this.department,
    this.designation,
    this.staffType,
    this.officeLatitude,
    this.officeLongitude,
    this.allowedRadiusMeters,
    this.dateOfJoining,
    this.employmentType,
    this.shift,
    this.attendancePolicy,
  });

  factory HrmsEmploymentDetails.fromJson(Map<String, dynamic> json) {
    return HrmsEmploymentDetails(
      branch: _cleanOpt(json['branch']),
      department: _cleanOpt(json['department']),
      designation: _cleanOpt(json['designation']),
      staffType: _cleanOpt(json['staff_type']),
      officeLatitude: _toOptDouble(json['office_latitude']),
      officeLongitude: _toOptDouble(json['office_longitude']),
      allowedRadiusMeters: _toOptDouble(json['allowed_radius_meters']),
      dateOfJoining: _cleanOpt(json['date_of_joining']),
      employmentType: _cleanOpt(json['employment_type']),
      shift: _extractShiftLabel(json['shift']),
      attendancePolicy: _extractNameOrString(json['attendance_policy']),
    );
  }
}

/// Nested employee record returned in `data.user.employee`.
class HrmsEmployeeRecord {
  final int id;
  final String? employeeId;
  final String? biometricEmpId;
  final String? phone;
  final String? dateOfBirth;
  final String? gender;
  final String? dateOfJoining;
  final String? employmentType;
  final String? staffType;
  final double? officeLatitude;
  final double? officeLongitude;
  final double? allowedRadiusMeters;
  final String? employeeStatus;
  final String? officeAddress;
  final String? officePhone;
  final String? addressLine1;
  final String? addressLine2;
  final String? city;
  final String? state;
  final String? country;
  final String? postalCode;
  final int? sourceStaffId;
  final String? branchName;
  final String? departmentName;
  final String? designationName;
  final String? shiftName;
  final String? attendancePolicyName;

  const HrmsEmployeeRecord({
    required this.id,
    this.employeeId,
    this.biometricEmpId,
    this.phone,
    this.dateOfBirth,
    this.gender,
    this.dateOfJoining,
    this.employmentType,
    this.staffType,
    this.officeLatitude,
    this.officeLongitude,
    this.allowedRadiusMeters,
    this.employeeStatus,
    this.officeAddress,
    this.officePhone,
    this.addressLine1,
    this.addressLine2,
    this.city,
    this.state,
    this.country,
    this.postalCode,
    this.sourceStaffId,
    this.branchName,
    this.departmentName,
    this.designationName,
    this.shiftName,
    this.attendancePolicyName,
  });

  factory HrmsEmployeeRecord.fromJson(Map<String, dynamic> json) {
    final rawBranch = json['branch'];
    final branchMap =
        rawBranch is Map ? Map<String, dynamic>.from(rawBranch) : null;
    return HrmsEmployeeRecord(
      id: int.tryParse((json['id'] ?? 0).toString()) ?? 0,
      employeeId: _cleanOpt(json['employee_id']),
      biometricEmpId: _cleanOpt(json['biometric_emp_id']),
      phone: _cleanOpt(json['phone']),
      dateOfBirth: _cleanOpt(json['date_of_birth']),
      gender: _cleanOpt(json['gender']),
      dateOfJoining: _cleanOpt(json['date_of_joining']),
      employmentType: _cleanOpt(json['employment_type']),
      staffType: _cleanOpt(json['staff_type']),
      officeLatitude: _toOptDouble(
        json['office_latitude'] ?? branchMap?['latitude'] ?? branchMap?['office_latitude'],
      ),
      officeLongitude: _toOptDouble(
        json['office_longitude'] ?? branchMap?['longitude'] ?? branchMap?['office_longitude'],
      ),
      allowedRadiusMeters: _toOptDouble(
        json['allowed_radius_meters'] ?? branchMap?['allowed_radius_meters'],
      ),
      employeeStatus: _cleanOpt(json['employee_status']),
      officeAddress: _cleanOpt(json['office_address']),
      officePhone: _cleanOpt(json['office_phone']),
      addressLine1: _cleanOpt(json['address_line_1']),
      addressLine2: _cleanOpt(json['address_line_2']),
      city: _cleanOpt(json['city']),
      state: _cleanOpt(json['state']),
      country: _cleanOpt(json['country']),
      postalCode: _cleanOpt(json['postal_code']),
      sourceStaffId: int.tryParse((json['source_staff_id'] ?? '').toString()),
      branchName: _extractNameOrString(json['branch']),
      departmentName: _extractNameOrString(json['department']),
      designationName: _extractNameOrString(json['designation']),
      shiftName: _extractShiftLabel(json['shift']),
      attendancePolicyName: _extractNameOrString(json['attendance_policy']),
    );
  }
}

/// User object returned inside `GET /api/profile?email=...`.
class HrmsUser {
  final int id;
  final String name;
  final String email;
  final String? slug;
  final String? lang;
  final String? avatar;
  final String? avatarUrl;
  final String? type;
  final String status;
  final bool isEnableLogin;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final HrmsEmployeeRecord? employee;

  const HrmsUser({
    required this.id,
    required this.name,
    required this.email,
    this.slug,
    this.lang,
    this.avatar,
    this.avatarUrl,
    this.type,
    this.status = 'active',
    this.isEnableLogin = true,
    this.createdAt,
    this.updatedAt,
    this.employee,
  });

  bool get isActive => status.trim().toLowerCase() == 'active';

  static String? _resolveMediaPath(String? candidate) {
    final raw = candidate?.trim();
    if (raw == null || raw.isEmpty || raw.toLowerCase() == 'null') {
      return null;
    }
    if (raw.startsWith('http://') || raw.startsWith('https://')) {
      return raw;
    }
    final clean = raw.replaceFirst(RegExp(r'^/+'), '');
    if (clean.isEmpty || clean.toLowerCase() == 'null') {
      return null;
    }
    if (clean.startsWith('storage/media/')) {
      return 'https://hrms.luckyenterprise.co/$clean';
    }
    if (clean.startsWith('storage/')) {
      return 'https://hrms.luckyenterprise.co/$clean';
    }
    if (clean.startsWith('media/')) {
      return 'https://hrms.luckyenterprise.co/storage/$clean';
    }
    return 'https://hrms.luckyenterprise.co/storage/media/$clean';
  }

  String? get resolvedAvatarUrl =>
      _resolveMediaPath(avatarUrl) ?? _resolveMediaPath(avatar);

  factory HrmsUser.fromJson(Map<String, dynamic> json) {
    final rawEnableLogin = json['is_enable_login'];
    final enableLogin = rawEnableLogin is bool
        ? rawEnableLogin
        : (rawEnableLogin == null
            ? true
            : (rawEnableLogin.toString() == '1' ||
                rawEnableLogin.toString().toLowerCase() == 'true'));

    final rawEmp = json['employee'];
    return HrmsUser(
      id: int.tryParse((json['id'] ?? 0).toString()) ?? 0,
      name: (json['name'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      slug: _cleanOpt(json['slug']),
      lang: _cleanOpt(json['lang']),
      avatar: _cleanOpt(json['avatar']),
      avatarUrl: _cleanOpt(json['avatar_url']),
      type: _cleanOpt(json['type']),
      status: _cleanOpt(json['status']) ?? 'active',
      isEnableLogin: enableLogin,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())?.toLocal()
          : null,
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'].toString())?.toLocal()
          : null,
      employee: rawEmp is Map
          ? HrmsEmployeeRecord.fromJson(Map<String, dynamic>.from(rawEmp))
          : null,
    );
  }
}

/// Profile payload returned by `GET /api/profile?email=...`.
class HrmsProfile {
  final HrmsUser user;
  final bool faceRegistered;
  final HrmsBasicInformation? basicInformation;
  final HrmsEmploymentDetails? employmentDetails;
  final String? companyLogo;

  const HrmsProfile({
    required this.user,
    required this.faceRegistered,
    this.basicInformation,
    this.employmentDetails,
    this.companyLogo,
  });

  HrmsEmployeeRecord? get employee => user.employee;

  String get displayName =>
      basicInformation?.fullName ??
      (user.name.trim().isNotEmpty ? user.name : 'Staff');

  String? get employeeCode =>
      basicInformation?.employeeCode ??
      basicInformation?.employeeId ??
      employee?.employeeId;

  String get displayEmail => basicInformation?.email ?? user.email;

  String? get phoneNumber => basicInformation?.phoneNumber ?? employee?.phone;

  String? get dateOfBirth =>
      basicInformation?.dateOfBirth ?? employee?.dateOfBirth;

  String? get gender => basicInformation?.gender ?? employee?.gender;

  String? get branchName => employmentDetails?.branch ?? employee?.branchName;

  String? get departmentName =>
      employmentDetails?.department ?? employee?.departmentName;

  String? get designationName =>
      employmentDetails?.designation ?? employee?.designationName;

  String? get dateOfJoining =>
      employmentDetails?.dateOfJoining ?? employee?.dateOfJoining;

  String? get employmentType =>
      employmentDetails?.employmentType ?? employee?.employmentType;

  String? get staffType => employmentDetails?.staffType ?? employee?.staffType;

  String? get formattedStaffType {
    final raw = staffType?.trim();
    if (raw == null || raw.isEmpty) return null;
    final lower = raw.toLowerCase();
    if (lower == 'field') return 'Field Staff';
    if (lower == 'backoffice') return 'Backoffice Staff';
    final capitalized = '${raw[0].toUpperCase()}${raw.substring(1)}';
    return lower.contains('staff') ? capitalized : '$capitalized Staff';
  }

  bool get isFieldStaff => (staffType ?? '').trim().toLowerCase() == 'field';

  bool get isBackofficeStaff =>
      (staffType ?? '').trim().toLowerCase() == 'backoffice';

  /// Only `backoffice` staff require the 100 m office-radius check for
  /// clock-in and clock-out; `field` staff can clock in/out from any location.
  bool get requiresOfficeGeofence => isBackofficeStaff;

  double? get officeLatitude =>
      employmentDetails?.officeLatitude ?? employee?.officeLatitude;

  double? get officeLongitude =>
      employmentDetails?.officeLongitude ?? employee?.officeLongitude;

  double get allowedRadiusMeters =>
      employmentDetails?.allowedRadiusMeters ??
      employee?.allowedRadiusMeters ??
      100.0;

  bool get hasOfficeCoordinates =>
      officeLatitude != null &&
      officeLongitude != null &&
      (officeLatitude != 0.0 || officeLongitude != 0.0);

  String? get shiftName => employmentDetails?.shift ?? employee?.shiftName;

  String? get attendancePolicyName =>
      employmentDetails?.attendancePolicy ?? employee?.attendancePolicyName;

  String get effectiveStatus => employee?.employeeStatus ?? user.status;

  bool get isEffectiveActive =>
      effectiveStatus.trim().toLowerCase() == 'active';

  factory HrmsProfile.fromJson(Map<String, dynamic> json) {
    final rawUser = json['user'];
    final userMap = rawUser is Map
        ? Map<String, dynamic>.from(rawUser)
        : Map<String, dynamic>.from(json);

    final rawFaceReg = json['face_registered'];
    final faceRegistered = rawFaceReg is bool
        ? rawFaceReg
        : (rawFaceReg?.toString() == '1' ||
            rawFaceReg?.toString().toLowerCase() == 'true');

    final rawBasic = json['basic_information'];
    final rawEmployment = json['employment_details'];
    final rawEmployee = userMap['employee'];
    final rawBranch = rawEmployee is Map ? rawEmployee['branch'] : null;

    if (userMap['avatar'] == null && rawBasic is Map && rawBasic['avatar'] != null) {
      userMap['avatar'] = rawBasic['avatar'];
    }
    if (userMap['avatar_url'] == null &&
        (rawBasic is Map && rawBasic['avatar_url'] != null)) {
      userMap['avatar_url'] = rawBasic['avatar_url'];
    } else if (userMap['avatar_url'] == null && json['avatar_url'] != null) {
      userMap['avatar_url'] = json['avatar_url'];
    }

    return HrmsProfile(
      user: HrmsUser.fromJson(userMap),
      faceRegistered: faceRegistered,
      basicInformation: rawBasic is Map
          ? HrmsBasicInformation.fromJson(Map<String, dynamic>.from(rawBasic))
          : null,
      employmentDetails: rawEmployment is Map
          ? HrmsEmploymentDetails.fromJson(
              Map<String, dynamic>.from(rawEmployment),
            )
          : null,
      companyLogo: _cleanOpt(
        json['company_logo'] ??
            userMap['company_logo'] ??
            (rawBranch is Map ? rawBranch['company_logo'] : null),
      ),
    );
  }
}
