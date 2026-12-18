import 'package:get/get.dart';
import 'package:omjaycargo/assets/app_colors.dart';
import 'package:omjaycargo/data/models/credit_bill_model.dart';
import 'package:omjaycargo/data/repository/credit_bill_repository.dart';
import 'package:omjaycargo/helpers/helper.dart';

class CreditBillController extends GetxController {
  final CreditBillRepository _creditBillRepository = CreditBillRepository();

  var isLoading = false.obs;
  var creditBillResponse = Rxn<CreditBillListResponse>();
  var errorMessage = ''.obs;

  Future<void> creditBill(String customerId,{String? startDate,String? fromDate,String? billNo,String? pageNo}) async {
    try {
      isLoading(true);
      errorMessage('');
      final response = await _creditBillRepository.creditBillList(customerId,pageNo: pageNo,startDate: startDate,billNo: billNo,fromDate: fromDate);
      creditBillResponse.value = response;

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
          msg.isNotEmpty ? msg : 'Unable to fetch invoices',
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
