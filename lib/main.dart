import 'package:flutter/material.dart';
import 'package:get/get_navigation/src/root/get_material_app.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:omjaycargo/assets/app_colors.dart';
import 'package:omjaycargo/screen/splash.dart';

import 'data/shared_preference.dart';
import 'generated/l10n.dart';
import 'helpers/helper.dart';
import 'helpers/route_generator.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting();
  await PreferenceManager.init();

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  // This widget is the root of your application.
  @override
  Widget build(BuildContext context) {
    return GetMaterialApp(
        scaffoldMessengerKey: Helper.scaffoldMessengerKey,
        onGenerateRoute: RouteGenerator.generateRoute,
        debugShowCheckedModeBanner: false,
      title: 'OmJay Cargo',
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: CustomerColors.white,
        colorScheme: const ColorScheme.light(
          primary: CustomerColors.primaryBlue,
          onPrimary: CustomerColors.white,
          secondary: CustomerColors.black,
          onSecondary: CustomerColors.white,
          surface: CustomerColors.white,
          onSurface: CustomerColors.textBlack,
          outline: CustomerColors.border,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: CustomerColors.black,
          foregroundColor: CustomerColors.white,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          centerTitle: true,
        ),
        textSelectionTheme: TextSelectionThemeData(
          cursorColor: CustomerColors.primaryBlue,
          selectionColor: CustomerColors.primaryBlue.withValues(alpha: 0.2),
          selectionHandleColor: CustomerColors.primaryBlue,
        ),
        progressIndicatorTheme: const ProgressIndicatorThemeData(
          color: CustomerColors.primaryBlue,
        ),
        datePickerTheme: const DatePickerThemeData(
          backgroundColor: CustomerColors.white,
          headerBackgroundColor: CustomerColors.black,
          headerForegroundColor: CustomerColors.white,
        ),
      ),
        localizationsDelegates:  [
          S.delegate,
          // GlobalMaterialLocalizations.delegate,
          // GlobalWidgetsLocalizations.delegate,
          // GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: S.delegate.supportedLocales,
      home: SplashScreen()
    );
  }
}

