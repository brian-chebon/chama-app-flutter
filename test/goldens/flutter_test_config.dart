import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

/// Golden tests in this folder compare with a small tolerance: anti-aliasing can move a few edge pixels between
/// machines with the same Flutter version (the CI runner and a laptop), and that is not a change to the screen.
/// Anything a person would notice (a moved widget, a new colour, other text) changes far more than this.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final previous = goldenFileComparator;
  if (previous is LocalFileComparator) {
    goldenFileComparator = TolerantGoldenComparator(previous.basedir.resolve('screens_golden_test.dart'));
  }
  await testMain();
}

/// A [LocalFileComparator] that passes when at most [tolerance] of the pixels differ.
class TolerantGoldenComparator extends LocalFileComparator {
  new(super.testFile, {this.tolerance = 0.005});

  /// The share of pixels allowed to differ, from 0 to 1.
  final double tolerance;

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final result = await GoldenFileComparator.compareLists(imageBytes, await getGoldenBytes(golden));
    if (result.passed || result.diffPercent <= tolerance) {
      result.dispose();
      return true;
    }
    final error = await generateFailureOutput(result, golden, basedir);
    result.dispose();
    throw FlutterError(error);
  }
}
