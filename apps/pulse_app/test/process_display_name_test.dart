import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/l10n/l10n.dart';
import 'package:pulse/presentation/health/health_view_models.dart';
import 'package:pulse/presentation/health/widgets/process_inventory/process_display_name.dart';

void main() {
  test('formatTransferRate never shows raw counters', () {
    expect(formatTransferRate(englishTexts, 0), '0 B/s');
    expect(formatTransferRate(englishTexts, 512), '512 B/s');
    expect(formatTransferRate(englishTexts, 2048), '2.0 KB/s');
    expect(formatTransferRate(englishTexts, 1.5 * 1024 * 1024), '1.5 MB/s');
    expect(
      formatTransferRate(englishTexts, 2 * 1024 * 1024 * 1024),
      '2.0 GB/s',
    );
  });

  test('friendly heuristics for shell / system processes', () {
    expect(
      ProcessDisplayNames.friendlySync(englishTexts, 'explorer.exe'),
      'Windows Explorer',
    );
    expect(
      ProcessDisplayNames.friendlySync(englishTexts, 'svchost.exe'),
      'Service Host',
    );
    final chrome = ProcessDisplayNames.splitLabels(
      englishTexts,
      imageName: 'chrome.exe',
      productName: 'Google Chrome',
    );
    expect(chrome.primary, 'Google Chrome');
    expect(chrome.secondary, 'chrome.exe');
  });
}
