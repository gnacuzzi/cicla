import 'dart:math';

import 'package:cicla_mobile/src/analysis/idempotency_key.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('generates version 4 UUIDs accepted by the backend', () {
    final uuid = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    );
    for (var i = 0; i < 50; i++) {
      expect(newIdempotencyKey(), matches(uuid));
    }
  });

  test('each upload gets a different key', () {
    final keys = {for (var i = 0; i < 200; i++) newIdempotencyKey()};
    expect(keys, hasLength(200));
  });

  test('uses the provided random source', () {
    expect(newIdempotencyKey(Random(1)), newIdempotencyKey(Random(1)));
  });
}
