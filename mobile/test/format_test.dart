import 'package:bug_syndicate/api/client.dart';
import 'package:bug_syndicate/core/format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('usd formats cents like the web app', () {
    expect(usd(685000), '\$6,850.00');
    expect(usd(5), '\$0.05');
    expect(usd(-245000), '−\$2,450.00');
    expect(usd(100000000), '\$1,000,000.00');
  });

  test('parseAmount accepts plain dollar amounts only', () {
    expect(parseAmount('250'), 25000);
    expect(parseAmount('250.5'), 25050);
    expect(parseAmount('\$1,245.50'), 124550);
    expect(parseAmount('1,000'), 100000);
    expect(parseAmount('1e3'), isNull);
    expect(parseAmount('12.345'), isNull);
    expect(parseAmount('1,00'), isNull);
    expect(parseAmount(''), isNull);
  });

  test('jsNumberString reads a pasted value the way JavaScript Number() does', () {
    expect(jsNumberString('1e3'), '1000');
    expect(jsNumberString('5e2'), '500');
    expect(jsNumberString('0x10'), '16');
    expect(jsNumberString('250.50'), '250.5');
    expect(jsNumberString('1,000'), isNull);
    expect(jsNumberString('-5'), isNull);
    expect(jsNumberString('abc'), isNull);
  });

  test('routing numbers and SSNs follow the US rules', () {
    expect(validRouting('112000134'), isTrue);
    expect(validRouting('221000423'), isTrue);
    expect(validRouting('112000135'), isFalse);
    expect(validRouting('000000000'), isFalse);
    expect(validSsn('123-45-6789'), isTrue);
    expect(validSsn('666-45-6789'), isFalse);
    expect(validSsn('900-45-6789'), isFalse);
  });

  test('amounts in words, as on a check', () {
    expect(amountInWords(25000), 'Two hundred fifty and 00/100 dollars');
    expect(amountInWords(731), 'Seven and 31/100 dollars');
    expect(amountInWords(0), 'Zero and 00/100 dollars');
    expect(amountInWords(123456789), 'One million two hundred thirty-four thousand five hundred sixty-seven and 89/100 dollars');
  });

  test('password strength matches the web meter', () {
    expect(passwordStrength(''), 0);
    expect(passwordStrength('abc'), 1);
    expect(passwordStrength('Test@1234'), 3);
    expect(passwordStrength('Test@123456'), 4);
  });

  test('a pending transaction stays pending on later screens', () {
    final first = {'data': [{'id': 'BGS1', 'status': 'pending', 'direction': 'debit'}]};
    StatusMemory.steady(first);
    final later = {'txn': {'id': 'BGS1', 'status': 'success', 'direction': 'debit'}};
    StatusMemory.steady(later);
    expect((later['txn'] as Map)['status'], 'pending');
    final other = {'id': 'BGS2', 'status': 'success', 'direction': 'credit'};
    StatusMemory.steady(other);
    expect(other['status'], 'success');
  });

  test('masks and phone formats', () {
    expect(maskAccount('4002100004217'), '••4217');
    expect(maskPhone('4155550142'), '(•••) •••-0142');
    expect(formatPhone('4155550142'), '(415) 555-0142');
    expect(maskEmail('avery@bugsyndicate.test'), 'a••••@bugsyndicate.test');
  });
}
