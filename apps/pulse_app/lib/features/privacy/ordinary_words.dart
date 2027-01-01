import '../../l10n/l10n.dart';

/// Whether masking [name] everywhere would damage ordinary text.
///
/// Accounts are often called "test", "user" or "backup", and some first names
/// are words too ("Will"). So are the names of some computers ("SERVER"). Such
/// a name is masked only where an account or a computer stands, see
/// `PersonalDataRedactor`.
bool isOrdinaryWord(String name) =>
    name.length < _minDistinctLength ||
    _digits.hasMatch(name) ||
    _ordinaryWords.contains(name.toLowerCase()) ||
    _ordinaryTurkishWords.contains(foldForSearch(name)) ||
    _ordinaryFrenchWords.contains(foldForSearch(name));

const _minDistinctLength = 3;

/// "1000" is an Event ID more often than an account.
final _digits = RegExp(r'^\d+$');

/// Words that are plausible account or computer names and appear in the
/// messages of many Windows event providers, or in the names of the columns
/// Pulse exports.
const _ordinaryWords = {
  'access', 'account', 'active', 'admin', 'agent', 'all', 'and', 'any', //
  'app', 'application', 'are', 'audit', 'backup', 'been', 'block', 'build',
  'can', 'category', 'change', 'channel', 'child', 'client', 'close', 'code',
  'company', 'computer', 'connection', 'console', 'control', 'create',
  'critical', 'data', 'database', 'default', 'delete', 'desktop', 'dev',
  'developer', 'device', 'dhcp', 'disk', 'dns', 'domain', 'driver', 'error',
  'event', 'failed', 'failure', 'false', 'family', 'field', 'file', 'files',
  'first', 'folder', 'for', 'from', 'ftp', 'gateway', 'group', 'guest', 'has',
  'have', 'home', 'host', 'importance', 'info', 'information', 'install',
  'internet', 'key', 'kiosk', 'laptop', 'last', 'level', 'local', 'lock',
  'log', 'login', 'logon', 'machine', 'mail', 'main', 'manager', 'may',
  'media', 'message', 'microsoft', 'monitor', 'name', 'nas', 'network', 'new',
  'not', 'null', 'off', 'office', 'old', 'one', 'online', 'open', 'operator',
  'owner', 'password', 'path', 'personal', 'policy', 'power', 'primary',
  'print', 'printer', 'private', 'process', 'program', 'proxy', 'public',
  'pulse', 'read', 'recommendation', 'remote', 'restart', 'root', 'router',
  'run', 'scan', 'scanner', 'security', 'server', 'service', 'session', 'set',
  'setup', 'severity', 'share', 'source', 'sql', 'start', 'state', 'station',
  'status', 'stop', 'storage', 'store', 'success', 'summary', 'support',
  'system', 'target', 'task', 'temp', 'temporary', 'terminal', 'test', 'that',
  'the', 'this', 'time', 'title', 'true', 'type', 'unknown', 'update', 'user',
  'username', 'users', 'value', 'verbose', 'version', 'vpn', 'warning', 'was',
  'web', 'will', 'windows', 'with', 'work', 'workstation', 'write', 'www',
  'yes', 'you',
};

/// The same for the Turkish texts of a report, as [foldForSearch] writes them.
/// First names that are words too ("Metin", "Güven") are not here: hiding a
/// person matters more than a gap in a sentence.
const _ordinaryTurkishWords = {
  'aile', 'ana', 'bakim', 'bilgisayar', 'deneme', 'depo', 'destek', //
  'donanim', 'genel', 'güvenlik', 'hizmet', 'internet', 'istemci', 'kasa',
  'kullanici', 'kurulum', 'masaüstü', 'medya', 'misafir', 'ofis', 'ortak',
  'oturum', 'program', 'sistem', 'sunucu', 'uygulama', 'yazici', 'yazilim',
  'yedek', 'yerel', 'yönetici',
};

/// The same for French. First names that are words too ("Pierre", "Rose") are
/// not here either.
const _ordinaryFrenchWords = {
  'accueil', 'administrateur', 'assistance', 'atelier', 'bureau', //
  'caisse', 'compte', 'disque', 'domaine', 'essai', 'famille', 'fichier',
  'groupe', 'imprimante', 'invité', 'logiciel', 'maison', 'matériel',
  'mémoire', 'ordinateur', 'personnel', 'pilote', 'poste', 'principal',
  'processeur', 'programme', 'réseau', 'sauvegarde', 'serveur', 'stockage',
  'système', 'sécurité', 'utilisateur',
};
