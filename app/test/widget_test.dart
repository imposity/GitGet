import 'package:flutter_test/flutter_test.dart';
import 'package:gitget/main.dart';
import 'package:gitget/widgets/glass_widgets.dart';

void main() {
  testWidgets('GitGetApp renders glassmorphic header and floating pill nav',
      (tester) async {
    await tester.pumpWidget(const GitGetApp());
    await tester.pump();

    expect(find.text('GitGet'), findsOneWidget);
    expect(find.text('为你推荐'), findsOneWidget);
    expect(find.byType(GlassPanel), findsWidgets);
  });
}
