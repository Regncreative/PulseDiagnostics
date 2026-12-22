/// Whether masking [name] everywhere would damage ordinary text.
///
/// Accounts are often called "test", "user" or "backup", and some first names
/// are words too ("Will"). Such a name is masked only where an account name
/// stands, see `PersonalDataRedactor`.
bool isOrdinaryWord(String name) =>
    name.length < _minDistinctLength ||
    _digits.hasMatch(name) ||
    _ordinaryWords.contains(name.toLowerCase());

const _minDistinctLength = 3;

/// "1000" is an Event ID more often than an account.
final _digits = RegExp(r'^\d+$');

/// Words that are plausible account names and appear in the messages of many
/// Windows event providers, or in the names of the columns Pulse exports.
const _ordinaryWords = {
  'access', 'account', 'active', 'admin', 'agent', 'all', 'and', 'any', //
  'app', 'application', 'are', 'audit', 'backup', 'been', 'block', 'build',
  'can', 'category', 'change', 'channel', 'child', 'client', 'close', 'code',
  'company', 'computer', 'connection', 'control', 'create', 'critical',
  'data', 'database', 'default', 'delete', 'desktop', 'dev', 'developer',
  'device', 'disk', 'domain', 'driver', 'error', 'event', 'failed',
  'failure', 'false', 'family', 'field', 'file', 'first', 'folder', 'for',
  'from', 'group', 'guest', 'has', 'have', 'home', 'host', 'importance',
  'info', 'information', 'install', 'internet', 'key', 'kiosk', 'laptop',
  'last', 'level', 'local', 'lock', 'log', 'login', 'logon', 'mail', 'main',
  'manager', 'may', 'media', 'message', 'microsoft', 'monitor', 'name',
  'network', 'new', 'not', 'null', 'off', 'office', 'old', 'one', 'online',
  'open', 'operator', 'owner', 'password', 'path', 'personal', 'policy',
  'power', 'primary', 'print', 'printer', 'private', 'process', 'program',
  'public', 'pulse', 'read', 'recommendation', 'remote', 'restart', 'root',
  'run', 'scan', 'scanner', 'security', 'server', 'service', 'session',
  'set', 'setup', 'severity', 'share', 'source', 'start', 'state', 'status',
  'stop', 'storage', 'store', 'success', 'summary', 'support', 'system',
  'target', 'task', 'temp', 'temporary', 'test', 'that', 'the', 'this',
  'time', 'title', 'true', 'type', 'unknown', 'update', 'user', 'username',
  'users', 'value', 'verbose', 'version', 'warning', 'was', 'web', 'will',
  'windows', 'with', 'work', 'write', 'yes', 'you',
};
