import 'package:diksiyon_kocu/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ownFrames keeps only app frames without the frame number', () {
    final stack = StackTrace.fromString(
      '#0      Foo.bar (package:flutter/src/widgets/x.dart:1:1)\n'
      '#1      buildPage (package:diksiyon_kocu/app/router.dart:118:31)\n'
      '#2      main (package:diksiyon_kocu/main.dart:9:3)\n',
    );
    expect(AppErrorView.ownFrames(stack), [
      'buildPage (package:diksiyon_kocu/app/router.dart:118:31)',
      'main (package:diksiyon_kocu/main.dart:9:3)',
    ]);
    expect(AppErrorView.ownFrames(null), isEmpty);
  });
}
