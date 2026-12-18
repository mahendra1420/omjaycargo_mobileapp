import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:omjaycargo/generated/l10n.dart';
import 'package:omjaycargo/screen/login.dart';

void main() {
  tearDown(() {
    Get.reset();
  });

  testWidgets('LoginScreen toggles password visibility when eye icon is tapped',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.delegate.supportedLocales,
        home: const LoginScreen(),
      ),
    );
    await tester.pumpAndSettle();

    final passwordFieldFinder = find.byType(TextField).at(1);
    expect(tester.widget<TextField>(passwordFieldFinder).obscureText, isTrue);
    expect(find.byIcon(Icons.visibility), findsOneWidget);
    expect(find.byIcon(Icons.visibility_off), findsNothing);

    await tester.tap(find.byIcon(Icons.visibility));
    await tester.pump();

    expect(tester.widget<TextField>(passwordFieldFinder).obscureText, isFalse);
    expect(find.byIcon(Icons.visibility_off), findsOneWidget);
    expect(find.byIcon(Icons.visibility), findsNothing);

    await tester.tap(find.byIcon(Icons.visibility_off));
    await tester.pump();

    expect(tester.widget<TextField>(passwordFieldFinder).obscureText, isTrue);
    expect(find.byIcon(Icons.visibility), findsOneWidget);
  });
}
