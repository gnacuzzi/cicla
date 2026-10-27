import 'package:flutter/material.dart';

/// Icon for each contraceptive method code from the backend catalog.
IconData contraceptiveIcon(String code) => switch (code) {
  'PILL' => Icons.medication_outlined,
  'VAGINAL_RING' => Icons.radio_button_unchecked_rounded,
  'IUD' => Icons.anchor_rounded,
  'CONDOM' => Icons.shield_outlined,
  'IMPLANT' => Icons.horizontal_rule_rounded,
  'INJECTION' => Icons.vaccines_outlined,
  'PATCH' => Icons.healing_outlined,
  'NONE' => Icons.block_rounded,
  'OTHER' => Icons.more_horiz_rounded,
  _ => Icons.medication_outlined,
};

/// "Pastillas · Marca A", or just the method when it has no name.
String contraceptiveLabel(String method, String? name) =>
    name == null ? method : '$method · $name';
