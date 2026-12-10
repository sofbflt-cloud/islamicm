import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const supportedLocales = <Locale>[
    Locale('ar'),
    Locale('en'),
    Locale('fr'),
  ];

  const delegates = <LocalizationsDelegate<dynamic>>[
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ];

  Future<TextDirection> directionFor(WidgetTester tester, Locale locale) async {
    late TextDirection direction;
    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        supportedLocales: supportedLocales,
        localizationsDelegates: delegates,
        home: Builder(
          builder: (context) {
            direction = Directionality.of(context);
            return const SizedBox();
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    return direction;
  }

  testWidgets('Arabic locale lays out widgets right-to-left', (tester) async {
    expect(await directionFor(tester, const Locale('ar')), TextDirection.rtl);
  });

  testWidgets('English locale lays out widgets left-to-right', (tester) async {
    expect(await directionFor(tester, const Locale('en')), TextDirection.ltr);
  });

  testWidgets('French locale lays out widgets left-to-right', (tester) async {
    expect(await directionFor(tester, const Locale('fr')), TextDirection.ltr);
  });
}
