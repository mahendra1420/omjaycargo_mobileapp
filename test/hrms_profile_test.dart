import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omjaycargo/helpers/app_url.dart';
import 'package:omjaycargo/network/api_client.dart';
import 'package:omjaycargo/staff/models/employee.dart';
import 'package:omjaycargo/staff/models/hrms_profile.dart';
import 'package:omjaycargo/staff/screens/employees_screen.dart';
import 'package:omjaycargo/staff/screens/home_screen.dart';
import 'package:omjaycargo/staff/services/auth_service.dart';
import 'package:omjaycargo/staff/services/firestore_service.dart';
import 'package:omjaycargo/staff/services/hrms_profile_service.dart';
import 'package:omjaycargo/staff/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockDioAdapter implements HttpClientAdapter {
  final Future<ResponseBody> Function(RequestOptions options) handler;

  _MockDioAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    await requestStream?.drain<void>();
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

Map<String, dynamic> _sampleProfilePayload() => {
      'status': true,
      'data': {
        'user': {
          'id': 125,
          'name': 'Test',
          'email': 'test211@gmail.com',
          'slug': 'test-1',
          'email_verified_at': null,
          'lang': 'en',
          'avatar': 'avatars/avatar_1786625086.png',
          'type': 'company',
          'project1_role': 3,
          'is_enable_login': 1,
          'status': 'active',
          'created_at': '2026-12-14T11:37:06.000000Z',
          'updated_at': '2026-12-15T05:17:09.000000Z',
          'employee': {
            'id': 137,
            'employee_id': 'EMP000137',
            'biometric_emp_id': 'EMP000137',
            'phone': '9876543210',
            'date_of_birth': '2026-01-01',
            'gender': 'male',
            'date_of_joining': '2026-01-01',
            'employee_status': 'active',
            'office_address': '104-105 ORBIT PLAZA, RAJKOT-360001',
            'office_phone': '8866000042',
            'city': 'Rajkot',
            'state': 'Gujarat',
            'country': 'India',
            'postal_code': '360001',
            'user_id': 125,
            'source_staff_id': 107,
            'branch': {
              'id': 2,
              'name': 'LUCKY ENTERPRISE',
            },
            'department': {
              'id': 5,
              'name': 'Admin',
            },
          },
        },
        'face_registered': false,
        'basic_information': {
          'full_name': 'Test',
          'employee_id': 'EMP000137',
          'email': 'test211@gmail.com',
          'phone_number': '9876543210',
          'employee_code': 'EMP000137',
          'date_of_birth': '2026-01-01',
          'gender': 'male',
        },
        'employment_details': {
          'branch': 'LUCKY ENTERPRISE',
          'department': 'Admin',
          'designation': null,
          'date_of_joining': '2026-01-01',
          'employment_type': null,
          'shift': null,
          'attendance_policy': null,
        },
      },
    };

HrmsProfileService _createTestProfileService(
  Future<ResponseBody> Function(RequestOptions options) handler,
) {
  final dio = Dio(
    BaseOptions(
      baseUrl: AppUrl.baseURL,
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
    ),
  );
  dio.httpClientAdapter = _MockDioAdapter(handler);
  return HrmsProfileService(apiClient: ApiClient(dio: dio));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('HrmsProfile model & service', () {
    test('parses HRMS profile payload and resolves avatar URL', () {
      final profile = HrmsProfile.fromJson(
        Map<String, dynamic>.from(_sampleProfilePayload()['data'] as Map),
      );

      expect(profile.user.id, 125);
      expect(profile.user.name, 'Test');
      expect(profile.user.email, 'test211@gmail.com');
      expect(profile.user.slug, 'test-1');
      expect(profile.user.lang, 'en');
      expect(profile.user.type, 'company');
      expect(profile.user.isActive, isTrue);
      expect(profile.user.isEnableLogin, isTrue);
      expect(profile.faceRegistered, isFalse);
      expect(profile.employeeCode, 'EMP000137');
      expect(profile.phoneNumber, '9876543210');
      expect(profile.branchName, 'LUCKY ENTERPRISE');
      expect(profile.departmentName, 'Admin');
      expect(profile.dateOfJoining, '2026-01-01');
      expect(profile.employee?.sourceStaffId, 107);
      expect(profile.employee?.officePhone, '8866000042');
      expect(
        profile.user.resolvedAvatarUrl,
        'https://hrms.luckyenterprise.co/storage/avatars/avatar_1786625086.png',
      );
    });

    test('getProfile calls GET /api/profile with email query parameter',
        () async {
      RequestOptions? captured;
      final service = _createTestProfileService((options) async {
        captured = options;
        return _jsonResponse(_sampleProfilePayload());
      });

      final profile = await service.getProfile(email: 'test211@gmail.com');

      expect(profile, isNotNull);
      expect(profile!.user.id, 125);
      expect(profile.faceRegistered, isFalse);
      expect(captured, isNotNull);
      expect(captured!.method, 'GET');
      expect(
        captured!.uri.toString(),
        'https://hrms.luckyenterprise.co/api/profile?email=test211%40gmail.com',
      );
    });

    test('getProfile throws when API returns status false', () async {
      final service = _createTestProfileService(
        (_) async => _jsonResponse({
          'status': false,
          'message': 'User not found.',
        }),
      );

      expect(
        () => service.getProfile(email: 'missing@gmail.com'),
        throwsA(isA<Exception>()),
      );
    });
  });

  group('HomeScreen & EmployeesScreen profile integration', () {
    testWidgets('HomeScreen fetches and renders HRMS profile info',
        (tester) async {
      final dio = Dio(BaseOptions(baseUrl: AppUrl.baseURL));
      dio.httpClientAdapter = _MockDioAdapter((options) async {
        if (options.path.contains('/face-data/')) {
          return _jsonResponse({
            'status': true,
            'data': {
              'id': 2,
              'user_id': 107,
              'embeddings': <String, dynamic>{},
            },
          });
        }
        if (options.path.contains('/attendance/history/')) {
          return _jsonResponse({'status': true, 'data': []});
        }
        if (options.path.contains('/profile')) {
          return _jsonResponse(_sampleProfilePayload());
        }
        return _jsonResponse({'status': true, 'data': []});
      });
      final apiClient = ApiClient(dio: dio);

      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(
            authService: AuthService(
              userOverride: const StaffUser(
                uid: '107',
                displayName: 'Staff',
                email: 'test211@gmail.com',
              ),
            ),
            firestoreService: FirestoreService(
              apiClient: apiClient,
              storage: StorageService(),
            ),
            profileService: HrmsProfileService(apiClient: apiClient),
            debugToolsOverride: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Test'), findsOneWidget);
      expect(
        find.text('EMP000137  •  LUCKY ENTERPRISE  •  Admin'),
        findsOneWidget,
      );
    });

    testWidgets('EmployeesScreen displays Basic Info & Employment Details cards',
        (tester) async {
      final profile = HrmsProfile.fromJson(
        Map<String, dynamic>.from(_sampleProfilePayload()['data'] as Map),
      );
      final employee = Employee(
        uid: '107',
        id: '107',
        name: 'Test',
        email: 'test211@gmail.com',
        embeddings: const {},
        registeredAt: DateTime(2026, 12, 18),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: EmployeesScreen(
            initialEmployee: employee,
            initialProfile: profile,
            authService: AuthService(
              userOverride: const StaffUser(
                uid: '107',
                displayName: 'Test',
                email: 'test211@gmail.com',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Basic Information'), findsOneWidget);
      expect(find.text('Employment Details'), findsOneWidget);
      expect(find.text('EMP000137'), findsWidgets);
      expect(find.textContaining('Staff #107'), findsNothing);
      expect(find.text('LUCKY ENTERPRISE'), findsOneWidget);
      expect(find.text('Admin'), findsOneWidget);
      expect(find.text('ACTIVE'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Office & Location'),
        300,
        scrollable: find.byType(Scrollable),
      );
      expect(find.text('Office & Location'), findsOneWidget);
      expect(find.text('8866000042'), findsOneWidget);
      expect(find.text('Rajkot, Gujarat, India - 360001'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Enroll'),
        300,
        scrollable: find.byType(Scrollable),
      );
      expect(find.text('Enroll'), findsOneWidget);
      expect(find.text('Delete My Account & Face Data'), findsNothing);
    });

    testWidgets('EmployeesScreen hides Update and Delete when embeddings exist',
        (tester) async {
      final profile = HrmsProfile.fromJson(
        Map<String, dynamic>.from(_sampleProfilePayload()['data'] as Map),
      );
      final employee = Employee(
        uid: '107',
        id: '107',
        name: 'Test',
        email: 'test211@gmail.com',
        embeddings: const {
          'front': [0.1, 0.2],
          'left': [0.3, 0.4],
          'right': [0.5, 0.6],
        },
        registeredAt: DateTime(2026, 12, 18),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: EmployeesScreen(
            initialEmployee: employee,
            initialProfile: profile,
            authService: AuthService(
              userOverride: const StaffUser(
                uid: '107',
                displayName: 'Test',
                email: 'test211@gmail.com',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('3 angles saved (front, left, right)'),
        300,
        scrollable: find.byType(Scrollable),
      );
      expect(find.text('3 angles saved (front, left, right)'), findsOneWidget);
      expect(find.text('Update'), findsNothing);
      expect(find.text('Enroll'), findsNothing);
      expect(find.text('Delete My Account & Face Data'), findsNothing);
    });
  });
}
