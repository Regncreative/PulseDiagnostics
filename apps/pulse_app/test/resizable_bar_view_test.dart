import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/l10n/l10n.dart';
import 'package:pulse/presentation/health/health_view_models.dart';

void main() {
  test('Resizable BAR that Windows does not report reads as Unknown (#31)', () {
    // "Not supported" read as "this GPU lacks Resizable BAR".
    expect(formatResizableBar(englishTexts, false, false), 'Unknown');
    expect(formatResizableBar(englishTexts, true, true), 'Enabled');
    expect(formatResizableBar(englishTexts, true, false), 'Disabled');
    expect(englishTexts.gpuResizableBarNote, contains('NVIDIA Control Panel'));
  });
}
