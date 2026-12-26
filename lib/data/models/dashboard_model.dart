import '../../helpers/helper.dart';

class DashboardResponse {
  bool? result;
  String? message;
  DashBoardData? data;

  DashboardResponse({this.result, this.message, this.data});

  DashboardResponse.fromJson(Map<String, dynamic> json) {
    result = _parseBool(json['result']);
    message = json['message'] is List
        ? (json['message'] as List).join(', ')
        : json['message']?.toString();
    final rawData = json['data'];
    if (rawData is Map<String, dynamic>) {
      data = DashBoardData.fromJson(rawData);
    } else if (rawData is Map) {
      data = DashBoardData.fromJson(Map<String, dynamic>.from(rawData));
    } else {
      data = null;
    }
  }

  Map<String, dynamic> toJson() {
    final Map<String, dynamic> data = <String, dynamic>{};
    data['result'] = result;
    data['message'] = message;
    if (this.data != null) {
      data['data'] = this.data!.toJson();
    }
    return data;
  }
}

class DashBoardData {
  int? bookingDetails;
  int? invoice;
  int? outstandingAmt;
  String? companyName;
  String? companyLogo;

  DashBoardData({
    this.bookingDetails,
    this.invoice,
    this.outstandingAmt,
    this.companyName,
    this.companyLogo,
  });

  /// Resolves [companyLogo] into a full HTTP(S) image URL, or returns `null`
  /// when empty or invalid so callers can show the fallback asset logo.
  String? get resolvedCompanyLogoUrl =>
      Helper.resolveCompanyLogoUrl(companyLogo);

  DashBoardData.fromJson(Map<String, dynamic> json) {
    bookingDetails = _parseInt(json['Booking_Details']);
    invoice = _parseInt(json['Invoice']);
    outstandingAmt = _parseInt(json['Outstanding_amt']);
    companyName = json['company_name']?.toString();
    companyLogo = json['company_logo']?.toString();
  }

  Map<String, dynamic> toJson() {
    final Map<String, dynamic> data = <String, dynamic>{};
    data['Booking_Details'] = bookingDetails;
    data['Invoice'] = invoice;
    data['Outstanding_amt'] = outstandingAmt;
    data['company_name'] = companyName;
    data['company_logo'] = companyLogo;
    return data;
  }

  static int? _parseInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString().trim());
  }
}

bool? _parseBool(dynamic rawResult) {
  if (rawResult is bool) return rawResult;
  final normalized = rawResult?.toString().trim().toLowerCase();
  if (normalized == 'true' || normalized == '1') return true;
  if (normalized == 'false' || normalized == '0') return false;
  return null;
}
