import 'package:cinema_clone/app/app.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('shows the Cinemana shell', (tester) async {
    await tester.pumpWidget(
      const CinemanaApp(home: Scaffold(body: Text('Cinemana'))),
    );
    expect(find.text('Cinemana'), findsOneWidget);
  });
}
