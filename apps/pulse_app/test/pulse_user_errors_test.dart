import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/l10n/l10n.dart';
import 'package:pulse/platform/pulse_service_launcher.dart';
import 'package:pulse/presentation/utils/pulse_user_errors.dart';

void main() {
  test('maps offline and timeout errors to friendly copy', () {
    expect(
      PulseUserErrors.fromMessage('CreateFile failed: 2')(englishTexts),
      contains('offline'),
    );
    expect(
      PulseUserErrors.fromMessage('TimeoutException after 0:00:05.000000')(
        englishTexts,
      ),
      contains('too long'),
    );
  });

  test('a failure that explains itself does so in the language on screen', () {
    final refused = PulseServiceLaunchException(
      (texts) => texts.errorApprovalCancelled,
    );
    final turkish = lookupPulseLocalizations(const Locale('tr'));
    expect(
      PulseUserErrors.fromObject(refused)(turkish),
      turkish.errorApprovalCancelled,
    );
    expect(
      '$refused',
      englishTexts.errorApprovalCancelled,
      reason: 'the log stays English',
    );
  });

  test('an unknown failure keeps its own words, without the wrapper', () {
    expect(
      PulseUserErrors.fromObject(StateError('Pipe-free trouble'))(englishTexts),
      'Pipe-free trouble',
    );
  });
}
