import 'package:get/get.dart';
import 'package:omjaycargo/assets/app_colors.dart';
import 'package:omjaycargo/helpers/helper.dart';
import '../../staff/services/hrms_profile_service.dart';
import '../models/login_model.dart';
import '../repository/user_repository.dart';
import '../../helpers/screen_constant.dart';
import '../shared_preference.dart';

class UserController extends GetxController {
  final UserRepository _repository;
  final HrmsProfileService _profileService;

  UserController({
    UserRepository? repository,
    HrmsProfileService? profileService,
  })  : _repository = repository ?? UserRepository(),
        _profileService = profileService ?? HrmsProfileService();

  var isLoading = false.obs;
  var loginResponse = Rxn<LoginResponse>();
  var errorMessage = ''.obs;

  Future<void> login(String email, String password) async {
    if (email.isEmpty || password.isEmpty) {
      Helper.showSnackBar(
        'Error',
        'Please enter email and password',
        backgroundColor: AppColors.errorColor.withValues(alpha: 0.9),
        textColor: AppColors.white,
      );
      return;
    }

    try {
      isLoading(true);
      errorMessage('');
      final response = await _repository.loginUser(email, password);
      loginResponse.value = response;

      final msg = response.message ?? '';

      if (response.result == true) {
        final userData = response.data;
        final userType = (userData?.type ?? '').trim().toLowerCase();

        if (userData != null) {
          await Future.wait<void>([
            PreferenceManager.setIsUserLoggedIn(true),
            PreferenceManager.setUserId(userData.id ?? 0),
            PreferenceManager.setHrmsUserId(0),
            PreferenceManager.setFirstName(userData.customerName ?? ''),
            PreferenceManager.setEmail(userData.email ?? ''),
            PreferenceManager.setPhoneNumber(userData.mobileNo ?? ''),
            PreferenceManager.setAccessToken(userData.token ?? ''),
            PreferenceManager.setAgentCode(userData.accountCode ?? ''),
            PreferenceManager.setUserType(
              userType.isNotEmpty ? userType : 'customer',
            ),
            PreferenceManager.setCompanyLogo(
              Helper.resolveCompanyLogoUrl(userData.companyLogo) ?? '',
            ),
          ]);
        }

        if (userType == 'staff') {
          final staffEmail = (userData?.email ?? '').trim().isNotEmpty
              ? userData!.email!.trim()
              : email.trim();
          await _profileService.resolveAndPersistHrmsUserId(
            email: staffEmail,
          );
        }

        Helper.showSnackBar(
          'Success',
          msg.isNotEmpty ? msg : 'Login successful',
          backgroundColor: AppColors.successColor.withValues(alpha: 0.9),
          textColor: AppColors.white,
          duration: const Duration(seconds: 2),
        );

        if (userType == 'staff') {
          Get.offAllNamed(AppScreen.staffHome);
        } else {
          Get.offAllNamed(AppScreen.dashboard);
        }
      } else {
        Helper.showSnackBar(
          'Login Failed',
          msg.isNotEmpty ? msg : 'Invalid credentials',
          backgroundColor: AppColors.errorColor.withValues(alpha: 0.9),
          textColor: AppColors.white,
        );
      }
    } catch (e) {
      errorMessage(e.toString());
      Helper.showSnackBar(
        'Error',
        errorMessage.value,
        backgroundColor: AppColors.errorColor.withValues(alpha: 0.9),
        textColor: AppColors.white,
      );
    } finally {
      isLoading(false);
    }
  }
}
