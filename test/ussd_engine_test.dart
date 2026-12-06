import 'package:flutter_test/flutter_test.dart';
import 'package:gateway/services/ussd_engine.dart';

void main() {
  final engine = UssdEngine();

  test('recognizes case-insensitive gateway start words', () {
    expect(engine.isStartMessage(' BFL '), isTrue);
    expect(engine.isStartMessage('buyfromlango'), isTrue);
    expect(engine.isStartMessage('SGW'), isFalse);
  });

  test(
    'recognizes registration shortcuts using either gateway keyword',
    () async {
      expect(
        engine.isRegistrationCommand('BFL REGISTER ATIM ANNA 1234'),
        isTrue,
      );
      expect(
        engine.isRegistrationCommand('buyfromlango register ATIM ANNA 1234'),
        isTrue,
      );
      expect(
        engine.isRegistrationCommand('SGW REGISTER ATIM ANNA 1234'),
        isFalse,
      );
      expect(
        engine.isRegistrationCommand('BFL REGISTER ATIM ANNA 123'),
        isFalse,
      );
      expect(
        await engine.process('256700000000', 'BFL REGISTER ATIM ANNA 123'),
        '❌ Use: BFL REGISTER FULL NAME 1234',
      );
      expect(
        UssdEngine.redactShortcutPin('BFL REGISTER ATIM ANNA 1234'),
        'BFL REGISTER ATIM ANNA [REDACTED]',
      );
      expect(
        UssdEngine.redactShortcutPin('BFL ACCOUNT DELETE 1234'),
        'BFL ACCOUNT DELETE [REDACTED]',
      );
      expect(
        UssdEngine.redactShortcutPin('BFL ITEM UPDATE 1 | PRICE | 1000 | 1234'),
        'BFL ITEM UPDATE 1 | PRICE | 1000 | [REDACTED]',
      );
      expect(
        UssdEngine.redactShortcutPin('BFL ITEM UPDATE 1, PRICE, 1000, 1234'),
        'BFL ITEM UPDATE 1, PRICE, 1000, [REDACTED]',
      );
      expect(
        UssdEngine.redactShortcutPin(
          'BFL ITEM ADD Maize,10,KG,1000,Lira,Lira,Lira,Crops,-,NO,Farmgate,-,0123',
        ),
        'BFL ITEM ADD Maize,10,KG,1000,Lira,Lira,Lira,Crops,-,NO,Farmgate,-, [REDACTED]',
      );
      expect(
        UssdEngine.redactShortcutPin('BFL ITEM DELETE 1,0123'),
        'BFL ITEM DELETE 1, [REDACTED]',
      );
      expect(
        UssdEngine.redactShortcutPin('BFL ACCOUNT PIN RESET 1234 5678'),
        'BFL ACCOUNT PIN RESET [REDACTED] [REDACTED]',
      );
      expect(
        UssdEngine.redactShortcutPin('BFL ACCOUNT PIN RESET 1234, 5678'),
        'BFL ACCOUNT PIN RESET [REDACTED], [REDACTED]',
      );
      expect(
        UssdEngine.redactShortcutPin('0123, 0000'),
        '[REDACTED], [REDACTED]',
      );
      expect(UssdEngine.redactShortcutPin('0000'), '[REDACTED]');
    },
  );

  test('recognizes supported BFL shortcuts and rejects other prefixes', () {
    for (final command in [
      'BFL BUY MAIZE',
      'BFL BUY MAIZE | 5',
      'BUYFROMLANGO CONTACT BEANS',
      'BFL OFFER MAIZE | 1200',
      'BFL SELL',
      'BFL COOP LIST',
      'BFL DEMAND POST',
      'BFL ACCOUNT',
      'BFL ACCOUNT PIN RESET',
      'BFL ACCOUNT PIN RESET 1234 5678',
      'BFL ACCOUNT PIN RESET 1234, 5678',
      'BFL LISTINGS',
      'BFL ITEMS',
      'BFL ITEM LIST',
      'BFL ITEM GET 1',
      'BFL ITEM ADD MAIZE',
      'BFL ITEM UPDATE 1 | PRICE | 1000 | 1234',
      'BFL ITEM DELETE 1 | 1234',
      'BFL REPORT ITEM 82a2c9b0-6c77-47a3-90e8-66f5a324a1bb | unsafe',
      'BFL SELECT 2',
      'BFL BACK',
      'BFL HELP',
    ]) {
      expect(engine.isShortcutCommand(command), isTrue, reason: command);
    }
    expect(engine.isShortcutCommand('SGW BUY MAIZE'), isFalse);
  });

  test('recognizes only PIN-protected BFL ADD one-line listings', () {
    expect(
      engine.isPowerCommand('BFL ADD Irish Potatoes 50 KG 1200 BARODUGU 1234'),
      isTrue,
    );
    expect(
      engine.isPowerCommand(
        'BUYFROMLANGO SELL Irish Potatoes 50 KG 1200 BARODUGU 1234',
      ),
      isTrue,
    );
    expect(
      UssdEngine.redactShortcutPin(
        'BFL ADD Irish Potatoes 50 KG 1200 BARODUGU 1234',
      ),
      'BFL ADD Irish Potatoes 50 KG 1200 BARODUGU [REDACTED]',
    );
    expect(
      engine.isPowerCommand('BFL ADD Irish Potatoes 50 KG 1200 BARODUGU'),
      isFalse,
    );
    expect(engine.isPowerCommand('BFL ADD Maize 50 KG'), isFalse);
  });
}
