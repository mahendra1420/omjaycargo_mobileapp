import 'package:flutter/material.dart';
import 'package:omjaycargo/helpers/screen_constant.dart';
import 'package:omjaycargo/screen/dashboard.dart';

import '../screen/account_lenger.dart';
import '../screen/complain.dart';
import '../screen/complain_chat_screen.dart';
import '../screen/complain_history.dart';
import '../screen/counter_booking_details.dart';
import '../screen/counter_booking_list.dart';
import '../screen/credit_bill_list.dart';
import '../screen/force_update_screen.dart';
import '../screen/my_profile_screen.dart';
import '../screen/rate_calculator.dart';
import '../screen/service_availibility.dart';
import '../staff/main.dart';
import '../data/controller/complain_controller.dart';
import '../data/models/complain_models.dart';
import '../data/repository/app_setting_repository.dart';

class RouteGenerator {
  static Route<dynamic> generateRoute(RouteSettings settings) {
    final argument = (settings.arguments as Map?) ?? {};

    // switch (settings.name) {
    //   case Screen.loginWithEmail:
    //     return MaterialPageRoute(builder: (_) => LoginWithEmail(email: argument[Extra.emailAddress]));
    switch (settings.name) {
      case AppScreen.dashboard:
        return MaterialPageRoute(builder: (_) => Dashboard());
        case AppScreen.counterBookingList:
        return MaterialPageRoute(builder: (_) => CounterBookingList());
      case AppScreen.counterBookingDetails:
        return MaterialPageRoute(
          builder: (_) => CounterBookingDetails(
            booking: argument['booking'], // 👈 Pass to the constructor
          ),
        );
        case AppScreen.creditBillList:
        return MaterialPageRoute(builder: (_) => CreditBillList());
        case AppScreen.rateCalculator:
        return MaterialPageRoute(builder: (_) => RateCalculator());
        case AppScreen.accountLedgerScreen:
        return MaterialPageRoute(builder: (_) => AccountLedgerScreen());
        case AppScreen.complainHistory:
        return MaterialPageRoute(builder: (_) => ComplainHistory());
        case AppScreen.complainScreen:
        return MaterialPageRoute(builder: (_) => ComplainScreen());
      case AppScreen.complainChat:
        final complain = argument['complain'] is ComplainHistoryItem
            ? argument['complain'] as ComplainHistoryItem
            : const ComplainHistoryItem();
        final controller = argument['controller'] is ComplainController
            ? argument['controller'] as ComplainController
            : null;
        return MaterialPageRoute(
          builder: (_) => ComplainChatScreen(
            complain: complain,
            controller: controller,
          ),
        );
      case AppScreen.myProfile:
        return MaterialPageRoute(builder: (_) => const MyProfileScreen());
        case AppScreen.serviceAvailibilityScreen:
        return MaterialPageRoute(builder: (_) => ServiceAvailibilityScreen());
      case AppScreen.staffHome:
        return MaterialPageRoute(builder: (_) => const StaffModuleScreen());
      case AppScreen.forceUpdate:
        final versionInfo = argument['versionInfo'] is AppVersionCheckResult
            ? argument['versionInfo'] as AppVersionCheckResult
            : const AppVersionCheckResult(
                requiresForceUpdate: true,
                installedVersionCode: null,
                installedVersionName: '',
                packageName: AppSettingRepository.defaultPackageName,
              );
        return MaterialPageRoute(
          builder: (_) => ForceUpdateScreen(versionInfo: versionInfo),
        );


      default:
        return MaterialPageRoute(
            builder: (_) => const Scaffold(body: SizedBox(height: 0)));
    }
  }
}
