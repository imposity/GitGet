import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gitget/main.dart';
import 'package:gitget/theme/x_theme.dart';
import 'package:gitget/widgets/glass_widgets.dart';
import 'package:gitget/widgets/large_title_bar.dart';

Widget _barHarness() {
  return MaterialApp(
    theme: XTheme.light(),
    home: Scaffold(
      body: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          const LargeTitleBar(title: 'GitGet'),
          SliverToBoxAdapter(
            child: Container(
              key: const ValueKey('sentinel'),
              height: 40,
              color: Colors.red,
            ),
          ),
          SliverList.builder(
            itemCount: 30,
            itemBuilder: (_, i) => SizedBox(height: 100, child: Text('row $i')),
          ),
        ],
      ),
    ),
  );
}

void main() {
  testWidgets('GitGetApp renders Apple-style header, filters and tab bar',
      (tester) async {
    await tester.pumpWidget(const GitGetApp());
    await tester.pump();

    // The large title bar keeps expanded + collapsed title copies for the
    // scroll transition, so the title appears more than once.
    expect(find.text('GitGet'), findsWidgets);
    expect(find.text('为你推荐'), findsOneWidget);
    expect(find.text('发现'), findsOneWidget);
    expect(find.byType(GlassPanel), findsWidgets);
  });

  testWidgets('Large title bar collapses on scroll and expands back on tap',
      (tester) async {
    await tester.pumpWidget(_barHarness());
    final scrollable = tester.state<ScrollableState>(find.byType(Scrollable));
    final sentinel = find.byKey(const ValueKey('sentinel'));

    // Expanded: 78dp bar sits above the first sliver.
    expect(tester.getTopLeft(sentinel).dy, 78);
    expect(scrollable.position.pixels, 0);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);
    expect(scrollable.position.pixels, greaterThan(200));

    // Tapping the pinned (collapsed) bar scrolls back to the top.
    await tester.tapAt(const Offset(400, 22));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(scrollable.position.pixels, 0);
    expect(tester.getTopLeft(sentinel).dy, 78);
  });
}
