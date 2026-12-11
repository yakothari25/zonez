import 'package:flutter_test/flutter_test.dart';
import 'package:zonez/data/constants.dart';

void main() {
  test('radius labels', () {
    expect(radiusLabel(200), '200 m');
    expect(radiusLabel(1000), '1 km');
    expect(radiusLabel(1500), '1.5 km');
  });

  test('interest and intent lists match the prototype', () {
    expect(allInterests.length, 19);
    expect(intents, contains('Coffee'));
  });
}
