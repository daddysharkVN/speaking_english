import 'package:flutter_test/flutter_test.dart';
import 'package:ted_speaking_app/repositories/ted_talks_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('bundled seed asset loads 60 talks grouped 10 per month', () async {
    final seed = await loadBundledSeed();

    expect(seed.talks, hasLength(60));
    expect(seed.talks.map((t) => t.id).toSet(), hasLength(60));
    expect(seed.talks.every((t) => t.summary.isNotEmpty), isTrue);
    final counts = <String, int>{};
    for (final talk in seed.talks) {
      counts[talk.monthKey] = (counts[talk.monthKey] ?? 0) + 1;
    }
    expect(counts.values.every((c) => c == 10), isTrue);
  });
}
