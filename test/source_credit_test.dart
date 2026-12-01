import 'package:agrisense/core/widgets/source_credit.dart';
import 'package:agrisense/data/models/news_item.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  testWidgets('a source with an http link is tappable', (tester) async {
    await tester.pumpWidget(
      _host(
        const SourceCredit(
          source: NewsSource(
            name: 'কৃষি বার্তা ২৪',
            url: 'https://www.krishibarta24.com/cultivation/news/505',
          ),
        ),
      ),
    );

    expect(find.text('কৃষি বার্তা ২৪'), findsOneWidget);
    expect(find.byType(InkWell), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('কৃষি বার্তা ২৪')), findsOneWidget);
  });

  testWidgets('a source without a link stays plain text', (tester) async {
    await tester.pumpWidget(
      _host(const SourceCredit(source: NewsSource(name: 'AgriSense')),
      ),
    );

    expect(find.text('AgriSense'), findsOneWidget);
    expect(find.byType(InkWell), findsNothing);
  });

  testWidgets('a non-web URL is never made tappable', (tester) async {
    await tester.pumpWidget(
      _host(
        const SourceCredit(
          source: NewsSource(name: 'AgriSense', url: 'javascript:alert(1)'),
        ),
      ),
    );

    expect(find.text('AgriSense'), findsOneWidget);
    expect(find.byType(InkWell), findsNothing);
  });
}
