import 'package:flutter/material.dart';

import '../api/cicla_api_client.dart';

extension StudyCategoryStyle on OtherStudyCategory {
  IconData get icon => switch (this) {
    OtherStudyCategory.ultrasound => Icons.waves_outlined,
    OtherStudyCategory.mammography => Icons.female_outlined,
    OtherStudyCategory.papSmear => Icons.biotech_outlined,
    OtherStudyCategory.colposcopy => Icons.zoom_in_outlined,
    OtherStudyCategory.mri => Icons.adjust_outlined,
    OtherStudyCategory.ctScan => Icons.scanner_outlined,
    OtherStudyCategory.xRay => Icons.accessibility_new_outlined,
    OtherStudyCategory.other => Icons.note_add_outlined,
  };
}
