import 'dart:async';

import '../../data/repository/user_repository.dart';
import '../../data/shared_preference.dart';
import 'firestore_service.dart';

class AuthException implements Exception {
  final String message;

  const AuthException(this.message);

  @override
  String toString() => message;
}

/// Authenticated staff user identity backed by the OmJayCargo login session.
class StaffUser {
  final String uid;
  final String? displayName;
  final String? email;
  final String? mobileNo;

  const StaffUser({
    required this.uid,
    this.displayName,
    this.email,
    this.mobileNo,
  });
}

class AuthService {
  static final RegExp _validIdPattern = RegExp(r'^[A-Za-z0-9._-]+$');

  static final StreamController<StaffUser?> _authStateController =
      StreamController<StaffUser?>.broadcast();

  final StaffUser? _userOverride;

  AuthService({StaffUser? userOverride}) : _userOverride = userOverride;

  Stream<StaffUser?> get authStateChanges async* {
    yield currentUser;
    yield* _authStateController.stream;
  }

  StaffUser? get currentUser {
    if (_userOverride != null) return _userOverride;
    if (!PreferenceManager.getIsUserLoggedIn()) return null;
    final userId = PreferenceManager.getUserId();
    if (userId == 0) return null;
    final name = PreferenceManager.getFirstName();
    final email = PreferenceManager.getEmail();
    final mobileNo = PreferenceManager.getPhoneNumber();
    return StaffUser(
      uid: userId.toString(),
      displayName: name.isNotEmpty ? name : null,
      email: email.isNotEmpty ? email : null,
      mobileNo: mobileNo.isNotEmpty ? mobileNo : null,
    );
  }

  /// Validates that an Employee ID contains only URL/email-safe characters.
  static bool isValidEmployeeId(String id) {
    final trimmed = id.trim();
    return trimmed.isNotEmpty &&
        trimmed.length <= 32 &&
        _validIdPattern.hasMatch(trimmed);
  }

  /// Signs in an employee through the OmJayCargo login API and persists session data.
  Future<StaffUser> signIn({
    required String idOrEmail,
    required String password,
  }) async {
    final response = await UserRepository().loginUser(
      idOrEmail.trim(),
      password,
    );
    final data = response.data;
    if (response.result != true || data == null) {
      throw AuthException(response.message ?? 'Invalid credentials.');
    }

    await Future.wait<void>([
      PreferenceManager.setIsUserLoggedIn(true),
      PreferenceManager.setUserId(data.id ?? 0),
      PreferenceManager.setFirstName(data.customerName ?? ''),
      PreferenceManager.setEmail(data.email ?? ''),
      PreferenceManager.setPhoneNumber(data.mobileNo ?? ''),
      PreferenceManager.setAccessToken(data.token ?? ''),
      PreferenceManager.setAgentCode(data.accountCode ?? ''),
      PreferenceManager.setUserType(
        (data.type ?? 'staff').trim().toLowerCase(),
      ),
    ]);

    final user = currentUser!;
    _authStateController.add(user);
    return user;
  }

  /// Saves an employee profile and face embeddings via [FirestoreService].
  Future<String> registerEmployee({
    required String employeeId,
    required String name,
    required String password,
    required Map<String, List<double>> embeddings,
    bool keepCurrentSession = false,
  }) async {
    final canonicalId = employeeId.trim();
    if (!isValidEmployeeId(canonicalId)) {
      throw const AuthException(
        'Employee ID may only contain letters, numbers, ".", "_", or "-".',
      );
    }

    final existingUid = currentUser?.uid;
    final targetUid = (keepCurrentSession && existingUid != null && existingUid == canonicalId)
        ? existingUid
        : canonicalId;

    await FirestoreService().saveEmployeeProfile(
      uid: targetUid,
      employeeId: canonicalId,
      name: name.trim(),
      embeddings: embeddings,
    );
    return targetUid;
  }

  Future<void> signOut() async {
    await Future.wait<void>([
      PreferenceManager.setIsUserLoggedIn(false),
      PreferenceManager.setUserId(0),
      PreferenceManager.setFirstName(''),
      PreferenceManager.setEmail(''),
      PreferenceManager.setPhoneNumber(''),
      PreferenceManager.setAccessToken(''),
      PreferenceManager.setAgentCode(''),
      PreferenceManager.setUserType(''),
    ]);
    _authStateController.add(null);
  }

  /// Deletes the signed-in employee's stored profile and signs out.
  Future<void> deleteCurrentAccount({
    required FirestoreService firestoreService,
  }) async {
    final user = currentUser;
    if (user == null) {
      throw const AuthException('No user is currently signed in.');
    }
    await firestoreService.deleteEmployeeProfile(user.uid);
    await signOut();
  }
}
