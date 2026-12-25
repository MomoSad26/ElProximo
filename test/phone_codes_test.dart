import 'package:flutter_test/flutter_test.dart';
import 'package:manigest/utils/phone_codes.dart';

void main() {
  test('separa prefijos de distinta longitud', () {
    expect(splitInternationalPhone('+53 5 555 1234'), ('+53', '55551234'));
    expect(splitInternationalPhone('+1 (305) 555-0100'), ('+1', '3055550100'));
    expect(splitInternationalPhone('+593 99 123 4567'), ('+593', '991234567'));
    expect(splitInternationalPhone('+34 600.123.456'), ('+34', '600123456'));
  });

  test('acepta el formato 00 en lugar de +', () {
    expect(splitInternationalPhone('0034 600 123 456'), ('+34', '600123456'));
  });

  test('sin prefijo se asume Cuba (+53)', () {
    expect(splitInternationalPhone('5 555-1234'), ('+53', '55551234'));
  });
}
