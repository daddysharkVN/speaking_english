import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ted_speaking_app/main.dart';

void main() {
  testWidgets('App boots to the TED Speaking home screen', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const ProviderScope(child: TedSpeakingApp()));
    await tester.pump();

    expect(find.text('TED Speaking Coach'), findsOneWidget);
    expect(find.text('TED Talks Speaking Practice'), findsOneWidget);
  });
}
