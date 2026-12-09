import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muslim_ai/main.dart';

void main() {
  testWidgets('brand mark renders the Muslim identity', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: Center(child: MuslimMark(size: 64))),
      ),
    );

    expect(find.text('م'), findsOneWidget);
  });

  testWidgets('brand title is Arabic and visible', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: Center(child: BrandHeading())),
      ),
    );

    expect(find.text('مسلم | م'), findsOneWidget);
  });
}
