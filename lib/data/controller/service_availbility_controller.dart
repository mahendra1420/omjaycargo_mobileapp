import 'package:get/get.dart';
import 'package:omjaycargo/assets/app_colors.dart';
import 'package:omjaycargo/data/models/service_availbility_model.dart';
import 'package:omjaycargo/data/repository/service_availbility_repository.dart';
import 'package:omjaycargo/helpers/helper.dart';

class ServiceAvailbilityController extends GetxController {
  final ServiceAvailbilityRepository _serviceAvailbilityRepository = ServiceAvailbilityRepository();

  var isLoading = false.obs;
  var serviceAvailbilityResponse = Rxn<ServiceAvailbilityResponse>();
  var errorMessage = ''.obs;

  Future<void> serviceAvailbility(String customerId,String pinCode) async {
    try {
      isLoading(true);
      errorMessage('');
      final response = await _serviceAvailbilityRepository.serviceAvailbility(customerId,pinCode);
      serviceAvailbilityResponse.value = response;

      final msg = (response.message is List)
          ? (response.message as List).join(', ')
          : (response.message?.toString() ?? '');

      if (response.result == true) {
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
          msg.isNotEmpty ? msg : 'Unable to check availability',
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
