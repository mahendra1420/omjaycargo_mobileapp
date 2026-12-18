class AppSettingResponse {
  bool? result;
  String? message;
  AppSettingData? data;

  AppSettingResponse({this.result, this.message, this.data});

  factory AppSettingResponse.fromJson(Map<String, dynamic> json) {
    final rawData = json['data'];
    AppSettingData? parsedData;
    if (rawData is Map<String, dynamic>) {
      parsedData = AppSettingData.fromJson(rawData);
    } else if (rawData is Map) {
      parsedData = AppSettingData.fromJson(Map<String, dynamic>.from(rawData));
    } else if (rawData is List && rawData.isNotEmpty && rawData.first is Map) {
      parsedData = AppSettingData.fromJson(
        Map<String, dynamic>.from(rawData.first as Map),
      );
    }

    return AppSettingResponse(
      result: _parseBool(json['result'] ?? json['status']),
      message: json['message']?.toString(),
      data: parsedData,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'result': result,
      'message': message,
      if (data != null) 'data': data!.toJson(),
    };
  }
}

class AppSettingData {
  int? androidVersionCode;
  String? androidVersionName;
  String? packageName;
  bool? isForceUpdate;
  String? updateTitle;
  String? updateMessage;

  AppSettingData({
    this.androidVersionCode,
    this.androidVersionName,
    this.packageName,
    this.isForceUpdate,
    this.updateTitle,
    this.updateMessage,
  });

  factory AppSettingData.fromJson(Map<String, dynamic> json) {
    return AppSettingData(
      androidVersionCode: _parseInt(
        json['android_version_code'] ?? json['version_code'],
      ),
      androidVersionName:
          (json['android_version_name'] ?? json['version_name'])?.toString(),
      packageName: json['package_name']?.toString(),
      isForceUpdate: _parseBool(json['is_force_update'] ?? json['force_update']),
      updateTitle: json['update_title']?.toString(),
      updateMessage: json['update_message']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'android_version_code': androidVersionCode,
      'android_version_name': androidVersionName,
      'package_name': packageName,
      'is_force_update': isForceUpdate,
      'update_title': updateTitle,
      'update_message': updateMessage,
    };
  }
}

int? _parseInt(dynamic value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim());
  return null;
}

bool? _parseBool(dynamic value) {
  if (value == null) return null;
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) {
    final normalized = value.trim().toLowerCase();
    if (normalized == 'true' || normalized == '1') return true;
    if (normalized == 'false' || normalized == '0') return false;
  }
  return null;
}
