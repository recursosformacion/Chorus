import 'package:flutter_test/flutter_test.dart';
import 'package:chorus_mobile/app.dart';

void main() {
  test('ChorusApp is the mobile application root', () {
    expect(const ChorusApp(), isA<ChorusApp>());
  });
}
