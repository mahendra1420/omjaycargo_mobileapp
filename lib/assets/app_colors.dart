import 'package:flutter/material.dart';

class AppColors {
  static const primary = Color(0xffDE3832);
  static const secoundPrimary = Color(0xff015A91);
  static const allScreenBGColor = Colors.white;
  static const lightPurpleColor = Color(0xff015A91);
  static const windowColor = Color(0xffF4F6F5);
  static const white = Color(0xffFFFFFF);
  static const black = Color(0xff222222);
  static const extraDarkBlack = Color(0xff000000);
  static const darkBlack = Color(0xff333333);
  static const extraBlack = Color(0xff13191B);
  static const labelTextColorBlack = Color(0xff1C1F1E);
  static const subTitleColor = textFieldBgColor;
  static const errorColor = Color(0xffdb3236);
  static const dividerColor = Color(0xffA7A6A5);
  static const disableColor = Color(0xFFE0E0E0);
  static const textFieldHint = Color(0xff666666);
  static const greenNormalColor = Color(0xff44C395);
  static const greenNormalColor2 = Color(0x7944c395);
  static const extraDarkBlackTextColor = Color(0xff000000);
  static const dullBlackColor = Color(0xff777777);
  static const extraLightGrey = Color(0xffBBBBBB);
  static const tabUnSelectedTextColor = Color(0xff777777);
  static const textFieldBgColor = Color(0xffEFF2F1);
  static const lightPinkColor = Color(0xfffff7fb);
  static const transparent = Colors.transparent;

  //Snack bar Success Color
  static const successColor = Colors.green;
  static const bookingStatusRejected = Color(0xffDE3832);
  static const bookingStatusTentative = Color(0xff54abe6);
  static const bookingStatusApproved = Color(0xb5ef6c27);
  static const bookingStatusCompleted = Color(0xff015A91);
  static const bookingStatusSettled = Color(0xff39851b);

  static const todayEventColorCode = Color(0xFF42A5F5);
  static const upcomingEventColorCode = Color(0xFF66BB6A);
  static const completedEventColorCode = Color(0xFF9E9E9E);
  static const pendingEventColorCode = Color(0xFFFFA726);

  static const gradientBackground = LinearGradient(
    colors: [Color(0xFFFFFFFF), Color(0xFFFDD7D5)], // Gradient colors
    begin: Alignment.topCenter, // Start of the gradient
    end: Alignment.bottomCenter, // End of the gradient
  );

  static const lighterBg = Color(0xffeff2f1);
}

/// Dedicated Blue, White, and Black palette for the Customer UI screens.
class CustomerColors {
  CustomerColors._();

  static const Color primaryBlue = Color(0xFF015A91);
  static const Color accentBlue = Color(0xFF0D74B8);
  static const Color deepNavy = Color(0xFF093A5E);
  static const Color softBlueTint = Color(0xFFE9F1FF);

  static const Color black = Color(0xFF1A222D);
  static const Color pureBlack = Color(0xFF000000);
  static const Color textBlack = Color(0xFF111827);
  static const Color darkText = Color(0xFF334155);
  static const Color mutedText = Color(0xFF64748B);

  static const Color white = Color(0xFFFFFFFF);
  static const Color scaffoldBg = Color(0xFFF4F6F9);
  static const Color border = Color(0xFFD9DDE2);
  static const Color cardShadow = Color(0x14015A91);
}
