import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../helpers/app_url.dart';
import '../../network/api_client.dart';
import '../models/app_setting_model.dart';

/// Result of comparing the installed APK version against the remote setting API.
class AppVersionCheckResult {
  final bool requiresForceUpdate;
  final int? installedVersionCode;
  final String installedVersionName;
  final String packageName;
  final int? latestVersionCode;
  final String? latestVersionName;
  final String? updateTitle;
  final String? updateMessage;

  const AppVersionCheckResult({
    required this.requiresForceUpdate,
    required this.installedVersionCode,
    required this.installedVersionName,
    required this.packageName,
    this.latestVersionCode,
    this.latestVersionName,
    this.updateTitle,
    this.updateMessage,
  });

  Uri get storeUri => buildStoreUri(packageName);

  /// Builds the Google Play Store listing URL from [packageName].
  static Uri buildStoreUri(String packageName) {
    final normalized = packageName.trim();
    return Uri.https(
      'play.google.com',
      '/store/apps/details',
      {'id': normalized},
    );
  }
}

class AppSettingRepository {
  static const String defaultPackageName = 'com.omjaycargo.android';
  static const Duration splashRequestTimeout = Duration(seconds: 8);

  final ApiClient _apiClient;
  final Future<PackageInfo> Function() _packageInfoProvider;

  AppSettingRepository({
    ApiClient? apiClient,
    Future<PackageInfo> Function()? packageInfoProvider,
  })  : _apiClient = apiClient ??
            ApiClient(
              dio: Dio(
                BaseOptions(
                  baseUrl: AppUrl.baseURL,
                  connectTimeout: splashRequestTimeout,
                  sendTimeout: splashRequestTimeout,
                  receiveTimeout: splashRequestTimeout,
                  headers: const {
                    'Content-Type': 'application/json',
                    'Accept': 'application/json',
                  },
                ),
              ),
            ),
        _packageInfoProvider = packageInfoProvider ?? PackageInfo.fromPlatform;

  Future<AppSettingResponse> fetchAppSettings() async {
    final raw = await _apiClient.get(
      AppUrl.appSetting,
      useToken: false,
      retries: 0,
      sendTimeout: splashRequestTimeout,
      receiveTimeout: splashRequestTimeout,
    );

    if (raw is String) {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return AppSettingResponse.fromJson(decoded);
      }
      if (decoded is Map) {
        return AppSettingResponse.fromJson(Map<String, dynamic>.from(decoded));
      }
      throw const FormatException('Unexpected app setting JSON response.');
    }

    if (raw is Map<String, dynamic>) {
      return AppSettingResponse.fromJson(raw);
    }
    if (raw is Map) {
      return AppSettingResponse.fromJson(Map<String, dynamic>.from(raw));
    }

    throw FormatException(
      'Unexpected app setting response type: ${raw.runtimeType}',
    );
  }

  /// Fetches the remote app settings and compares `android_version_code`
  /// against the installed APK build number (`versionCode`).
  Future<AppVersionCheckResult> checkAppVersion() async {
    String installedVersionName = '';
    int? installedVersionCode;
    String installedPackageName = defaultPackageName;

    try {
      final packageInfo = await _packageInfoProvider();
      installedVersionName = packageInfo.version.trim();
      installedVersionCode = int.tryParse(packageInfo.buildNumber.trim());
      if (packageInfo.packageName.trim().isNotEmpty) {
        installedPackageName = packageInfo.packageName.trim();
      }
    } catch (e) {
      debugPrint('Failed to read PackageInfo: $e');
    }

    try {
      final response = await fetchAppSettings();
      final data = response.data;
      if (response.result != true || data == null) {
        return AppVersionCheckResult(
          requiresForceUpdate: false,
          installedVersionCode: installedVersionCode,
          installedVersionName: installedVersionName,
          packageName: installedPackageName,
        );
      }

      final apiPackageName = data.packageName?.trim() ?? '';
      final resolvedPackageName =
          apiPackageName.isNotEmpty ? apiPackageName : installedPackageName;
      final latestVersionCode = data.androidVersionCode;
      final forceEnabled = data.isForceUpdate ?? true;
      final isUpdateRequired = installedVersionCode != null &&
          latestVersionCode != null &&
          installedVersionCode < latestVersionCode;

      return AppVersionCheckResult(
        requiresForceUpdate: forceEnabled && isUpdateRequired,
        installedVersionCode: installedVersionCode,
        installedVersionName: installedVersionName,
        packageName: resolvedPackageName,
        latestVersionCode: latestVersionCode,
        latestVersionName: data.androidVersionName?.trim(),
        updateTitle: data.updateTitle?.trim(),
        updateMessage: data.updateMessage?.trim(),
      );
    } catch (e) {
      debugPrint('App setting version check skipped due to error: $e');
      return AppVersionCheckResult(
        requiresForceUpdate: false,
        installedVersionCode: installedVersionCode,
        installedVersionName: installedVersionName,
        packageName: installedPackageName,
      );
    }
  }
}
