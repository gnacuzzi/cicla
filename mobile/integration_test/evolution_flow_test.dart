import 'package:integration_test/integration_test.dart';

import '../test/biomarker_evolution_test.dart' as evolution;

// Runs the same combined scenario with the actual native PDF viewer.
// Uses an in-memory API and synthetic PDFs; does not read or change saved accounts.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  evolution.registerCombinedEvolutionFlowTest(nativePdf: true);
}
