import 'package:agrisense/core/theme/app_metrics.dart';
import 'package:agrisense/core/widgets/source_credit.dart';
import 'package:agrisense/data/models/news_item.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:url_launcher/link.dart';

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

    // The tap handler delegates to `Link`, so the destination lives on the Link
    // rather than in this widget. Asserting it here catches a link that opens
    // the wrong page, which the injected-launcher test cannot see.
    final link = tester.widget<Link>(find.byType(Link));
    expect(
      link.uri.toString(),
      'https://www.krishibarta24.com/cultivation/news/505',
    );
  });

  testWidgets('tapping the credit opens the publisher URL', (tester) async {
    // Finding the InkWell proves nothing on its own: a no-op callback, or one
    // that opened the wrong address, would pass just as well.
    Uri? opened;
    await tester.pumpWidget(
      _host(
        SourceCredit(
          source: const NewsSource(
            name: 'কৃষি বার্তা ২৪',
            url: 'https://www.krishibarta24.com/cultivation/news/505',
          ),
          launcher: (uri) async => opened = uri,
        ),
      ),
    );

    await tester.tap(find.byType(InkWell));
    await tester.pump();

    expect(opened?.toString(), 'https://www.krishibarta24.com/cultivation/news/505');
  });

  testWidgets('the tap target meets the minimum size', (tester) async {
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

    final size = tester.getSize(find.byType(InkWell));
    expect(size.height, greaterThanOrEqualTo(Sizes.minTapTarget));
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
