class LoginResponse {
  bool? result;
  String? message;
  Data? data;

  LoginResponse({this.result, this.message, this.data});

  LoginResponse.fromJson(Map<String, dynamic> json) {
    result = json['result'];
    message = json['message'] is List
        ? (json['message'] as List).join(', ')
        : json['message']?.toString();
    data = json['data'] != null ? Data.fromJson(json['data']) : null;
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

class Data {
  int? id;
  String? customerName;
  String? email;
  String? mobileNo;
  String? accountCode;
  String? type;
  String? token;
  String? companyName;
  String? companyLogo;

  Data(
      {this.id,
        this.customerName,
        this.email,
        this.mobileNo,
        this.accountCode,
        this.type,
        this.token,
        this.companyName,
        this.companyLogo});

  Data.fromJson(Map<String, dynamic> json) {
    id = json['id'];
    customerName = json['customer_name'];
    email = json['email'];
    mobileNo = json['mobile_no'];
    accountCode = json['account_code'];
    type = json['type']?.toString();
    token = json['token'];
    companyName = json['company_name']?.toString();
    companyLogo = json['company_logo']?.toString();
  }

  Map<String, dynamic> toJson() {
    final Map<String, dynamic> data = <String, dynamic>{};
    data['id'] = id;
    data['customer_name'] = customerName;
    data['email'] = email;
    data['mobile_no'] = mobileNo;
    data['account_code'] = accountCode;
    data['type'] = type;
    data['token'] = token;
    data['company_name'] = companyName;
    data['company_logo'] = companyLogo;
    return data;
  }
}

/// Response model for `POST /api/customer/change_password`.
class ChangePasswordResponse {
  final bool? result;
  final String? message;
  final dynamic data;

  const ChangePasswordResponse({
    this.result,
    this.message,
    this.data,
  });

  factory ChangePasswordResponse.fromJson(Map<String, dynamic> json) {
    final rawResult = json['result'] ?? json['status'];
    bool? parsedResult;
    if (rawResult is bool) {
      parsedResult = rawResult;
    } else {
      final normalized = rawResult?.toString().trim().toLowerCase();
      if (normalized == 'true' || normalized == '1') {
        parsedResult = true;
      } else if (normalized == 'false' || normalized == '0') {
        parsedResult = false;
      }
    }
    return ChangePasswordResponse(
      result: parsedResult,
      message: json['message'] is List
          ? (json['message'] as List).join(', ')
          : json['message']?.toString(),
      data: json['data'],
    );
  }
}
