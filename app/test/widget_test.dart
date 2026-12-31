import 'package:flutter_test/flutter_test.dart';
import 'package:gitget/main.dart';
import 'package:gitget/widgets/glass_widgets.dart';

void main() {
  testWidgets('GitGetApp renders Apple-style header, filters and tab bar',
      (tester) async {
    await tester.pumpWidget(const GitGetApp());
    await tester.pump();

    // SliverAppBar.large keeps collapsed + expanded title copies for the
    // scroll transition, so the title appears more than once.
    expect(find.text('GitGet'), findsWidgets);
    expect(find.text('为你推荐'), findsOneWidget);
    expect(find.text('发现'), findsOneWidget);
    expect(find.byType(GlassPanel), findsWidgets);
  });
}
