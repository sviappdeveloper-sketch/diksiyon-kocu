import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

/// Layout sweep: run the whole suite as a small phone with a large font, e.g.
/// `SWEEP_SCALE=1.3 SWEEP_WIDTH=360 SWEEP_TALL=5 flutter test`, then grep the
/// output for "overflowed by". Without these variables nothing changes.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final scale = double.tryParse(Platform.environment['SWEEP_SCALE'] ?? '');
  final width = double.tryParse(Platform.environment['SWEEP_WIDTH'] ?? '');
  if (scale != null || width != null) {
    setUp(() {
      final b = TestWidgetsFlutterBinding.ensureInitialized();
      if (scale != null) b.platformDispatcher.textScaleFactorTestValue = scale;
      if (width != null) {
        final v = b.platformDispatcher.views.first;
        v.devicePixelRatio = 3;
        v.physicalSize = Size(
          width * 3,
          width * double.parse(Platform.environment["SWEEP_TALL"] ?? "2.1") * 3,
        );
      }
    });
  }
  await testMain();
}
