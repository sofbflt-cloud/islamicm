import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:muslim_ai/main.dart';

void main() {
  testWidgets('brand mark uses the text-free monochrome asset', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: Center(child: MuslimMark(size: 64))),
      ),
    );

    final image = tester.widget<Image>(find.byType(Image));
    expect(image.image, isA<AssetImage>());
    expect((image.image as AssetImage).assetName, 'assets/muslim_icon.png');
    expect(find.text('م'), findsNothing);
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
