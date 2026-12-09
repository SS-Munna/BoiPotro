import 'package:boipotro/home.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the greeting follows the part of the day', () {
    expect(greetingFor(2), 'শুভ রাত্রি');
    expect(greetingFor(4), 'শুভ রাত্রি');
    expect(greetingFor(5), 'সুপ্রভাত');
    expect(greetingFor(11), 'সুপ্রভাত');
    expect(greetingFor(12), 'শুভ দুপুর');
    expect(greetingFor(14), 'শুভ দুপুর');
    expect(greetingFor(15), 'শুভ বিকেল');
    expect(greetingFor(17), 'শুভ সন্ধ্যা');
    expect(greetingFor(20), 'শুভ সন্ধ্যা');
    expect(greetingFor(21), 'শুভ রাত্রি');
    expect(greetingFor(23), 'শুভ রাত্রি');
  });
}
