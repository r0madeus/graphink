import 'package:flutter_test/flutter_test.dart';
import 'package:locus/core/locus_core.dart';
import 'package:locus/app.dart';
import 'package:locus/state/workspace_controller.dart';
import 'package:locus/ui/graph_canvas.dart';
import 'package:locus/ui/workspace_shell.dart';

void main() {
  setUpAll(() async {
    await LocusCore.ensureInitialized();
  });

  test('ambient graph motion is disabled by default', () {
    const app = LocusApp();
    expect(app.enableAmbientMotion, isFalse);

    final controller = WorkspaceController();
    addTearDown(controller.dispose);
    expect(WorkspaceShell(controller: controller).enableAmbientMotion, isFalse);
    expect(GraphCanvas(controller: controller).enableAmbientMotion, isFalse);
  });
}
