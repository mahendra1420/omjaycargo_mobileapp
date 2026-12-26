import 'package:get/get.dart';
import 'package:omjaycargo/assets/app_colors.dart';
import 'package:omjaycargo/data/models/dashboard_model.dart';
import 'package:omjaycargo/data/repository/dashboard_repository.dart';
import 'package:omjaycargo/data/shared_preference.dart';
import 'package:omjaycargo/helpers/helper.dart';

class DashboardController extends GetxController {
  final DashboardRepository _dashboardRepository = DashboardRepository();

  var isLoading = false.obs;
  var dashBoardResponse = Rxn<DashboardResponse>();
  var errorMessage = ''.obs;

  Future<void> dashboard(String customerId) async {
    try {
      isLoading(true);
      errorMessage('');
      final response = await _dashboardRepository.dashboard(customerId);
      dashBoardResponse.value = response;

      // ✅ Normalize message type
      final msg = (response.message is List)
          ? (response.message as List).join(', ')
          : (response.message?.toString() ?? '');

      if (response.result == true) {
        await PreferenceManager.setCompanyLogo(
          response.data?.resolvedCompanyLogoUrl ?? '',
        );
        Helper.showSnackBar(
          'Success',
          msg.isNotEmpty ? msg : 'Fetched successfully',
          backgroundColor: AppColors.successColor.withValues(alpha: 0.9),
          textColor: AppColors.white,
          duration: const Duration(seconds: 2),
        );
      } else {
        Helper.showSnackBar(
          'Failed',
          msg.isNotEmpty ? msg : 'Unable to fetch dashboard',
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
