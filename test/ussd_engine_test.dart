import 'package:flutter_test/flutter_test.dart';
import 'package:gateway/services/ussd_engine.dart';

void main() {
  final engine = UssdEngine();

  test('recognizes case-insensitive gateway start words', () {
    expect(engine.isStartMessage(' BFL '), isTrue);
    expect(engine.isStartMessage('buyfromlango'), isTrue);
    expect(engine.isStartMessage('SGW'), isFalse);
  });

  test('recognizes the BFL ADD one-line format', () {
    expect(
      engine.isPowerCommand('BFL ADD Irish Potatoes 50 KG 1200 BARODUGU'),
      isTrue,
    );
    expect(engine.isPowerCommand('BFL ADD Maize 50 KG'), isFalse);
  });
}
