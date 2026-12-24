import 'dart:io';

import 'shell_open.dart';

/// Pages Pulse may open in the browser: its own GitHub project only.
const String kPulseGitHubPrefix =
    'https://github.com/Regncreative/PulseDiagnostics/';

/// Opens [url] in the default browser. Refuses anything outside
/// [kPulseGitHubPrefix], so data from the network can never make Pulse open
/// another site. Returns false when it was refused or Windows failed.
bool openPulseGitHubPage(Uri url) {
  final text = url.toString();
  return Platform.isWindows &&
      text.startsWith(kPulseGitHubPrefix) &&
      shellOpen(text);
}
