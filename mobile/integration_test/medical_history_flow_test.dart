import 'package:integration_test/integration_test.dart';

import '../test/medical_history_documents_test.dart' as history;
import '../test/medical_history_record_actions_test.dart' as actions;

// Uses synthetic data and PDFs through the actual native viewer. Saved accounts
// and clinical records are not read or changed.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  history.registerCombinedMedicalHistoryFlowTest();
  history.registerMedicalHistoryRefreshPositionTests();
  actions.registerMedicalHistoryRecordActionsTests();
  actions.registerMedicalHistoryDeletionTests();
}
