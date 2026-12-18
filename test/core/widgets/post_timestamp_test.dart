import 'package:flutter_test/flutter_test.dart';
import 'package:learntz/core/widgets/post_timestamp.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('formatPostElapsedTime handles all thresholds and edge cases', () {
    final now = DateTime.utc(2026, 12, 18, 12, 0, 0);

    expect(formatPostElapsedTime(null, now: now), 'Just now');
    expect(
      formatPostElapsedTime(now.add(const Duration(minutes: 5)), now: now),
      'Just now',
    );
    expect(
      formatPostElapsedTime(now.subtract(const Duration(seconds: 45)), now: now),
      'Just now',
    );
    expect(
      formatPostElapsedTime(now.subtract(const Duration(minutes: 12)), now: now),
      '12m',
    );
    expect(
      formatPostElapsedTime(now.subtract(const Duration(hours: 5)), now: now),
      '5h',
    );
    expect(
      formatPostElapsedTime(now.subtract(const Duration(days: 3)), now: now),
      '3d',
    );
    expect(
      formatPostElapsedTime(now.subtract(const Duration(days: 14)), now: now),
      '2w',
    );
    expect(
      formatPostElapsedTime(now.subtract(const Duration(days: 90)), now: now),
      '3mo',
    );
    expect(
      formatPostElapsedTime(now.subtract(const Duration(days: 400)), now: now),
      '1y',
    );
  });

  testWidgets('PostTimestamp renders elapsed label and shows full timestamp on tap', (
    tester,
  ) async {
    final created = DateTime.now().toUtc().subtract(const Duration(hours: 2));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(child: PostTimestamp(createdAt: created)),
        ),
      ),
    );

    expect(find.text('2h'), findsOneWidget);
    await tester.tap(find.byType(PostTimestamp));
    await tester.pump();
    expect(
      find.text('Published ${formatPostFullDateTime(created)}'),
      findsOneWidget,
    );
  });
}
