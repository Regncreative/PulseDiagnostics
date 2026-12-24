import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:pulse/app/theme/pulse_theme.dart';
import 'package:pulse/application/settings_controller.dart';
import 'package:pulse/logging/app_logger.dart';
import 'package:pulse/presentation/health/health_view_models.dart';
import 'package:pulse/presentation/health/widgets/health_details_panel.dart';
import 'package:pulse_protocol/pulse_wire.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('HealthSample volumes and disks roundtrip on the wire', () {
    final sample = HealthSample(
      unixMs: 1,
      diskUsedBytes: 100,
      diskTotalBytes: 200,
      volumes: [
        HealthVolume(
          id: 'C:',
          mountPoint: r'C:\',
          label: 'System',
          fileSystem: 'NTFS',
          kind: HealthDriveKind.fixed,
          usedBytes: 100,
          totalBytes: 200,
          hasCapacity: true,
          includedInSummary: true,
        ),
        HealthVolume(
          id: 'Z:',
          mountPoint: r'Z:\',
          kind: HealthDriveKind.remote,
          hasCapacity: false,
        ),
      ],
      disks: [
        HealthPhysicalDisk(
          id: '0 C:',
          name: '0 C:',
          hasReadBps: true,
          readBps: 1024,
          hasWriteBps: true,
          writeBps: 512,
        ),
      ],
    );

    final encoded = encodeEnvelope(
      Envelope(requestId: 3, body: HealthUpdate(sample: sample)),
    );
    final decoded = decodeEnvelope(encoded);
    final body = decoded.body! as HealthUpdate;
    expect(body.sample.volumes, hasLength(2));
    expect(body.sample.volumes[0].id, 'C:');
    expect(body.sample.volumes[0].kind, HealthDriveKind.fixed);
    expect(body.sample.volumes[0].hasCapacity, isTrue);
    expect(body.sample.volumes[1].kind, HealthDriveKind.remote);
    expect(body.sample.volumes[1].hasCapacity, isFalse);
    expect(body.sample.disks, hasLength(1));
    expect(body.sample.disks[0].id, '0 C:');
    expect(body.sample.disks[0].readBps, 1024);
  });

  testWidgets('the Disk details list each drive, not only C:', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsController(logger: AppLogger());
    await settings.load();
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final view = HealthViewState()
      ..applySample(
        HealthSample(
          diskUsedBytes: 50,
          diskTotalBytes: 100,
          volumes: [
            HealthVolume(
              id: 'C:',
              kind: HealthDriveKind.fixed,
              usedBytes: 50,
              totalBytes: 100,
              hasCapacity: true,
              includedInSummary: true,
            ),
            HealthVolume(
              id: 'D:',
              label: 'Data',
              kind: HealthDriveKind.fixed,
              usedBytes: 10,
              totalBytes: 500,
              hasCapacity: true,
              includedInSummary: true,
            ),
            HealthVolume(
              id: 'Z:',
              kind: HealthDriveKind.remote,
              hasCapacity: false,
            ),
          ],
        ),
      );
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: settings,
        child: MaterialApp(
          theme: PulseTheme.dark(),
          home: Scaffold(
            body: HealthDetailsPanel(
              kind: HealthPanelKind.disk,
              view: view,
              onClose: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    for (final drive in ['C:', 'D:', 'Z:']) {
      expect(find.textContaining(drive), findsWidgets, reason: drive);
    }
  });
}
