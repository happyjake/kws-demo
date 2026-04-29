import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kws_demo/main.dart';

void main() {
  testWidgets('renders Start button and AccessKey field', (tester) async {
    await tester.pumpWidget(const KwsApp());
    expect(find.text('On-device KWS'), findsOneWidget);
    expect(find.text('Start listening'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
  });
}
