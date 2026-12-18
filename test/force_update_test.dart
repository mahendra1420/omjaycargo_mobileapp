import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omjaycargo/data/models/app_setting_model.dart';
import 'package:omjaycargo/data/repository/app_setting_repository.dart';
import 'package:omjaycargo/data/shared_preference.dart';
import 'package:omjaycargo/generated/l10n.dart';
import 'package:omjaycargo/helpers/app_url.dart';
import 'package:omjaycargo/network/api_client.dart';
import 'package:omjaycargo/screen/force_update_screen.dart';
import 'package:omjaycargo/screen/login.dart';
import 'package:omjaycargo/screen/splash.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockDioAdapter implements HttpClientAdapter {
  final Future<ResponseBody> Function(RequestOptions options) handler;

  _MockDioAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(
  Map<String, dynamic> payload, {
  int statusCode = 200,
}) {
  return ResponseBody.fromString(
    jsonEncode(payload),
    statusCode,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );
}

PackageInfo _fakePackageInfo({
  String packageName = 'com.omjaycargo.android',
  String version = '1.7.0',
  String buildNumber = '8',
}) {
  return PackageInfo(
    appName: 'OmJay Cargo',
    packageName: packageName,
    version: version,
    buildNumber: buildNumber,
    buildSignature: '',
  );
}

AppSettingRepository _createTestRepository({
  required Future<ResponseBody> Function(RequestOptions options) handler,
  PackageInfo? packageInfo,
}) {
  final dio = Dio(BaseOptions(baseUrl: AppUrl.baseURL));
  dio.httpClientAdapter = _MockDioAdapter(handler);
  return AppSettingRepository(
    apiClient: ApiClient(dio: dio),
    packageInfoProvider: () async => packageInfo ?? _fakePackageInfo(),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await PreferenceManager.init();
  });

  group('AppSettingResponse', () {
    test('parses standard setting API response', () {
      final parsed = AppSettingResponse.fromJson({
        'result': true,
        'message': 'App settings fetched successfully',
        'data': {
          'android_version_code': 9,
          'android_version_name': '1.8.0',
          'package_name': 'com.omjaycargo.android',
          'is_force_update': true,
          'update_title': 'Update Required',
          'update_message': 'Please update to latest version.',
        },
      });

      expect(parsed.result, isTrue);
      expect(parsed.data?.androidVersionCode, 9);
      expect(parsed.data?.androidVersionName, '1.8.0');
      expect(parsed.data?.packageName, 'com.omjaycargo.android');
      expect(parsed.data?.isForceUpdate, isTrue);
      expect(parsed.data?.updateTitle, 'Update Required');
      expect(parsed.data?.updateMessage, 'Please update to latest version.');
    });

    test('parses stringified numeric/bool fields and list data safely', () {
      final parsed = AppSettingResponse.fromJson({
        'result': 1,
        'message': 'ok',
        'data': [
          {
            'version_code': '10',
            'version_name': '2.0.0',
            'package_name': 'com.omjaycargo.android',
            'is_force_update': '1',
          }
        ],
      });

      expect(parsed.result, isTrue);
      expect(parsed.data?.androidVersionCode, 10);
      expect(parsed.data?.androidVersionName, '2.0.0');
      expect(parsed.data?.isForceUpdate, isTrue);
    });
  });

  group('AppSettingRepository', () {
    test('does not require force update when APK version code matches API',
        () async {
      RequestOptions? capturedRequest;
      final repo = _createTestRepository(
        packageInfo: _fakePackageInfo(buildNumber: '8'),
        handler: (options) async {
          capturedRequest = options;
          return _jsonResponse({
            'result': true,
            'message': 'OK',
            'data': {
              'android_version_code': 8,
              'android_version_name': '1.7.0',
              'package_name': 'com.omjaycargo.android',
              'is_force_update': true,
            },
          });
        },
      );

      final result = await repo.checkAppVersion();

      expect(capturedRequest?.method, 'GET');
      expect(
        capturedRequest?.uri.toString(),
        'https://hrms.luckyenterprise.co/api/customer/app_setting',
      );
      expect(capturedRequest?.uri.toString(), AppUrl.appSetting);
      expect(capturedRequest?.headers.containsKey('Authorization'), isFalse);
      expect(result.requiresForceUpdate, isFalse);
      expect(result.installedVersionCode, 8);
      expect(result.latestVersionCode, 8);
    });

    test('requires force update only when installed versionCode is less than required versionCode',
        () async {
      Future<AppVersionCheckResult> checkForBuild(
        String buildNumber,
        String versionName,
      ) async {
        final repo = _createTestRepository(
          packageInfo: _fakePackageInfo(
            packageName: 'com.omjaycargo.android',
            version: versionName,
            buildNumber: buildNumber,
          ),
          handler: (_) async => _jsonResponse({
            'result': true,
            'message': 'OK',
            'data': {
              'android_version_code': 10,
              'android_version_name': '1.7.3',
              'package_name': '',
              'is_force_update': true,
              'update_title': 'Update Required',
              'update_message': 'Please install version 1.7.3.',
            },
          }),
        );
        return repo.checkAppVersion();
      }

      // 1.7.2 (9) < 1.7.3 (10) -> Force Update
      final lowerResult = await checkForBuild('9', '1.7.2');
      expect(lowerResult.requiresForceUpdate, isTrue);
      expect(lowerResult.packageName, 'com.omjaycargo.android');
      expect(
        lowerResult.storeUri.toString(),
        'https://play.google.com/store/apps/details?id=com.omjaycargo.android',
      );
      expect(lowerResult.updateTitle, 'Update Required');

      // 1.7.3 (10) == 1.7.3 (10) -> Allow
      final equalResult = await checkForBuild('10', '1.7.3');
      expect(equalResult.requiresForceUpdate, isFalse);

      // 1.7.4 (11) > 1.7.3 (10) -> Allow
      final newerResult = await checkForBuild('11', '1.7.4');
      expect(newerResult.requiresForceUpdate, isFalse);

      // 1.8.0 (12) > 1.7.3 (10) -> Allow
      final muchNewerResult = await checkForBuild('12', '1.8.0');
      expect(muchNewerResult.requiresForceUpdate, isFalse);
    });

    test('respects is_force_update = false even when version code differs',
        () async {
      final repo = _createTestRepository(
        packageInfo: _fakePackageInfo(buildNumber: '8'),
        handler: (_) async => _jsonResponse({
          'result': true,
          'message': 'OK',
          'data': {
            'android_version_code': 9,
            'is_force_update': false,
          },
        }),
      );

      final result = await repo.checkAppVersion();
      expect(result.requiresForceUpdate, isFalse);
    });

    test('fails open when setting API errors out', () async {
      final repo = _createTestRepository(
        packageInfo: _fakePackageInfo(buildNumber: '8'),
        handler: (options) async {
          throw DioException(
            requestOptions: options,
            type: DioExceptionType.connectionError,
          );
        },
      );

      final result = await repo.checkAppVersion();
      expect(result.requiresForceUpdate, isFalse);
    });
  });

  group('ForceUpdateScreen & SplashScreen', () {
    testWidgets('ForceUpdateScreen displays full-screen UI, blocks back, and launches package link',
        (tester) async {
      Uri? launchedUri;

      const versionInfo = AppVersionCheckResult(
        requiresForceUpdate: true,
        installedVersionCode: 8,
        installedVersionName: '1.7.0',
        packageName: 'com.omjaycargo.android',
        latestVersionCode: 9,
        latestVersionName: '1.8.0',
        updateTitle: 'Mandatory Update',
        updateMessage: 'Please update OmJay Cargo to continue.',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ForceUpdateScreen(
                        versionInfo: versionInfo,
                        urlLauncher: (uri) async {
                          launchedUri = uri;
                          return true;
                        },
                      ),
                    ),
                  );
                },
                child: const Text('Previous Screen'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Previous Screen'));
      await tester.pumpAndSettle();

      final scaffoldSize = tester.getSize(find.byType(Scaffold));
      final viewSize = tester.view.physicalSize / tester.view.devicePixelRatio;
      expect(scaffoldSize, viewSize);

      expect(find.byType(AppBar), findsNothing);
      expect(find.text('Mandatory Update'), findsOneWidget);
      expect(
        find.text('Please update OmJay Cargo to continue.'),
        findsOneWidget,
      );
      expect(find.text('v1.7.0 (8)'), findsOneWidget);
      expect(find.text('v1.8.0 (9)'), findsOneWidget);

      await tester.tap(find.text('Update Now'));
      await tester.pumpAndSettle();

      expect(
        launchedUri?.toString(),
        'https://play.google.com/store/apps/details?id=com.omjaycargo.android',
      );

      final NavigatorState navigator = tester.state(find.byType(Navigator));
      await navigator.maybePop();
      await tester.pumpAndSettle();
      expect(find.byType(ForceUpdateScreen), findsOneWidget);
      expect(find.text('Previous Screen'), findsNothing);
    });

    testWidgets('SplashScreen navigates to ForceUpdateScreen when version mismatches',
        (tester) async {
      Uri? launchedUri;
      final repo = _createTestRepository(
        packageInfo: _fakePackageInfo(buildNumber: '8'),
        handler: (_) async => _jsonResponse({
          'result': true,
          'message': 'OK',
          'data': {
            'android_version_code': 10,
            'android_version_name': '1.9.0',
            'package_name': 'com.omjaycargo.android',
            'is_force_update': true,
          },
        }),
      );

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [S.delegate],
          supportedLocales: S.delegate.supportedLocales,
          home: SplashScreen(
            delay: const Duration(milliseconds: 50),
            appSettingRepository: repo,
            storeUrlLauncher: (uri) async {
              launchedUri = uri;
              return true;
            },
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();

      expect(find.byType(ForceUpdateScreen), findsOneWidget);
      expect(find.text('Build 10'), findsNothing);
      expect(find.text('v1.9.0 (10)'), findsOneWidget);

      await tester.tap(find.text('Update Now'));
      await tester.pumpAndSettle();

      expect(
        launchedUri?.toString(),
        'https://play.google.com/store/apps/details?id=com.omjaycargo.android',
      );
    });

    testWidgets('SplashScreen navigates to LoginScreen when version matches',
        (tester) async {
      final repo = _createTestRepository(
        packageInfo: _fakePackageInfo(buildNumber: '8'),
        handler: (_) async => _jsonResponse({
          'result': true,
          'message': 'OK',
          'data': {
            'android_version_code': 8,
            'android_version_name': '1.7.0',
            'package_name': 'com.omjaycargo.android',
            'is_force_update': true,
          },
        }),
      );

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [S.delegate],
          supportedLocales: S.delegate.supportedLocales,
          home: SplashScreen(
            delay: const Duration(milliseconds: 50),
            appSettingRepository: repo,
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();

      expect(find.byType(ForceUpdateScreen), findsNothing);
      expect(find.byType(LoginScreen), findsOneWidget);
    });
  });
}
