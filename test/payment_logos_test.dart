import 'package:boipotro/commerce.dart';
import 'package:boipotro/hosted_commerce.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('online payments keep their demo labels and show their logos', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PaymentMethodPicker(
            methods: PaymentMethod.values,
            selected: PaymentMethod.cashOnDelivery,
            onChanged: (_) {},
          ),
        ),
      ),
    );
    expect(find.text('Cash on delivery'), findsOneWidget);
    expect(find.text('bKash (demo)'), findsOneWidget);
    expect(find.text('SSLCommerz (demo)'), findsOneWidget);
    final logos = tester
        .widgetList<Image>(find.byType(Image))
        .map((image) => (image.image as ResizeImage).imageProvider)
        .whereType<AssetImage>()
        .map((asset) => asset.assetName);
    expect(logos, [
      'assets/payments/bkash.png',
      'assets/payments/sslcommerz.png',
    ]);
  });
}
