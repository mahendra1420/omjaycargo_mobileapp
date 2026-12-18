import 'package:get/get.dart';
import 'package:omjaycargo/assets/app_colors.dart';
import 'package:omjaycargo/data/models/country_name_model.dart';
import 'package:omjaycargo/data/models/rate_calculator_model.dart';
import 'package:omjaycargo/data/repository/rate_master_repository.dart';
import 'package:omjaycargo/helpers/helper.dart';

class RateMasterController extends GetxController {
  final RateMasterRepository _rateMasterRepository = RateMasterRepository();

  var isLoading = false.obs;
  var countryNameResponse = Rxn<CountryNameResponse>();
  var rateCalculatorResponse = Rxn<RateCalculatorResponse>();
  var errorMessage = ''.obs;

  Future<void> countryName(String search,String zoneType) async {
    try {
      isLoading(true);
      errorMessage('');
      final response = await _rateMasterRepository.countryName(search: search,zoneType: zoneType);
      countryNameResponse.value = response;

      // ✅ Normalize message type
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
          msg.isNotEmpty ? msg : 'Unable to fetch countries',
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
  Future<void> rateCalculator(String search,String zoneType,String customerId,String docType,String weight) async {
    try {
      isLoading(true);
      errorMessage('');
      final response = await _rateMasterRepository.rateCalculator(destinationCity: search,zoneType: zoneType,customerId:customerId ,docType: docType,weight: weight);
      rateCalculatorResponse.value = response;

      // ✅ Normalize message type
      final msg = (response.message is List)
          ? (response.message as List).join(', ')
          : (response.message?.toString() ?? '');

      if (response.result == true) {
        Helper.showSnackBar(
          'Success',
          msg.isNotEmpty ? msg : 'Calculated successfully',
          backgroundColor: AppColors.successColor.withValues(alpha: 0.9),
          textColor: AppColors.white,
          duration: const Duration(seconds: 2),
        );
      } else {
        Helper.showSnackBar(
          'Failed',
          msg.isNotEmpty ? msg : 'No rate found',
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
