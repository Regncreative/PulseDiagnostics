#include "storage/metric_history_store.hpp"

#include "windows/wevt_helpers.hpp"

#define WIN32_LEAN_AND_MEAN
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <Windows.h>
#include <winsqlite/winsqlite3.h>

#include <algorithm>

namespace pulse {
namespace {

constexpr int kSchemaVersion = 1;
constexpr int kBusyTimeoutMs = 2'000;

// STRICT tables would need SQLite 3.37; the copy in older supported versions
// of Windows 10 is older, so checks name the type instead.
constexpr char kSchema[] = R"sql(
BEGIN IMMEDIATE;
CREATE TABLE minute (
  minute_utc INTEGER PRIMARY KEY,
  cpu INTEGER, cpu_max INTEGER,
  memory INTEGER, memory_max INTEGER,
  disk INTEGER, disk_max INTEGER,
  net INTEGER, net_max INTEGER,
  gpu INTEGER, gpu_max INTEGER
);
CREATE TABLE sign_in (
  id INTEGER PRIMARY KEY,
  owner_sid TEXT
);
CREATE TABLE app (
  id INTEGER PRIMARY KEY,
  executable TEXT NOT NULL,
  sign_in INTEGER NOT NULL CHECK (typeof(sign_in) = 'integer'),
  UNIQUE (executable, sign_in)
);
CREATE TABLE app_minute (
  minute_utc INTEGER NOT NULL,
  app INTEGER NOT NULL,
  cpu INTEGER NOT NULL,
  memory INTEGER NOT NULL,
  disk INTEGER NOT NULL,
  net INTEGER NOT NULL,
  gpu INTEGER NOT NULL,
  PRIMARY KEY (minute_utc, app)
) WITHOUT ROWID;
PRAGMA user_version = 1;
COMMIT;
)sql";

/// The DLL is loaded on first use, so PulseService starts and shows live
/// values even where it is missing (see /DELAYLOAD in CMakeLists.txt).
bool SqliteAvailable() {
  static const bool available =
      LoadLibraryExW(L"winsqlite3.dll", nullptr, LOAD_LIBRARY_SEARCH_SYSTEM32) !=
      nullptr;
  return available;
}

class Statement {
 public:
  Statement(sqlite3* db, const char* sql) {
    code_ = sqlite3_prepare_v2(db, sql, -1, &statement_, nullptr);
  }
  ~Statement() { sqlite3_finalize(statement_); }
  Statement(const Statement&) = delete;
  Statement& operator=(const Statement&) = delete;

  Statement& Bind(int index, std::int64_t value) {
    if (code_ == SQLITE_OK) {
      code_ = sqlite3_bind_int64(statement_, index, value);
    }
    return *this;
  }
  Statement& Bind(int index, const std::optional<std::int64_t>& value) {
    if (value) return Bind(index, *value);
    if (code_ == SQLITE_OK) code_ = sqlite3_bind_null(statement_, index);
    return *this;
  }
  Statement& Bind(int index, const std::string& value) {
    if (code_ == SQLITE_OK) {
      code_ = sqlite3_bind_text(statement_, index, value.c_str(),
                                static_cast<int>(value.size()),
                                SQLITE_TRANSIENT);
    }
    return *this;
  }

  /// True while there is a row to read.
  bool Step() {
    if (code_ != SQLITE_OK && code_ != SQLITE_ROW) return false;
    code_ = sqlite3_step(statement_);
    return code_ == SQLITE_ROW;
  }
  /// Runs a statement without rows.
  int Run() {
    Step();
    return code_;
  }
  [[nodiscard]] bool failed() const {
    return code_ != SQLITE_OK && code_ != SQLITE_ROW && code_ != SQLITE_DONE;
  }
  [[nodiscard]] int code() const { return code_; }

  [[nodiscard]] std::optional<std::int64_t> Number(int column) const {
    if (sqlite3_column_type(statement_, column) == SQLITE_NULL) return {};
    return sqlite3_column_int64(statement_, column);
  }
  [[nodiscard]] std::string Text(int column) const {
    const auto* text = sqlite3_column_text(statement_, column);
    return text == nullptr ? std::string()
                           : reinterpret_cast<const char*>(text);
  }

 private:
  sqlite3_stmt* statement_ = nullptr;
  int code_ = SQLITE_OK;
};

/// Rolls back unless committed.
class Transaction {
 public:
  explicit Transaction(sqlite3* db) : db_(db) {
    code_ = sqlite3_exec(db_, "BEGIN IMMEDIATE", nullptr, nullptr, nullptr);
    open_ = code_ == SQLITE_OK;
  }
  ~Transaction() {
    if (open_) sqlite3_exec(db_, "ROLLBACK", nullptr, nullptr, nullptr);
  }
  Transaction(const Transaction&) = delete;
  Transaction& operator=(const Transaction&) = delete;

  int Commit() {
    code_ = sqlite3_exec(db_, "COMMIT", nullptr, nullptr, nullptr);
    if (code_ == SQLITE_OK) open_ = false;
    return code_;
  }
  [[nodiscard]] int code() const { return code_; }

 private:
  sqlite3* db_;
  bool open_ = false;
  int code_ = SQLITE_OK;
};

}  // namespace

MetricHistoryStore::~MetricHistoryStore() { Close(); }

StoreStatus MetricHistoryStore::Fail(int code) {
  last_error_ = db_ != nullptr ? sqlite3_errmsg(db_) : sqlite3_errstr(code);
  const int primary = code & 0xFF;  // without the extended part
  return primary == SQLITE_CORRUPT || primary == SQLITE_NOTADB
             ? StoreStatus::Damaged
             : StoreStatus::Failed;
}

StoreStatus MetricHistoryStore::Execute(const char* sql) {
  const int code = sqlite3_exec(db_, sql, nullptr, nullptr, nullptr);
  return code == SQLITE_OK ? StoreStatus::Ok : Fail(code);
}

StoreStatus MetricHistoryStore::Open(const std::wstring& path) {
  Close();
  last_error_.clear();
  if (!SqliteAvailable()) {
    last_error_ = "winsqlite3.dll could not be loaded";
    return StoreStatus::Unavailable;
  }

  int code = sqlite3_open_v2(
      wevt::WideToUtf8(path).c_str(), &db_,
      SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_NOMUTEX,
      nullptr);
  if (code != SQLITE_OK) {
    const StoreStatus status = Fail(code);
    Close();
    return status;
  }
  sqlite3_busy_timeout(db_, kBusyTimeoutMs);

  const auto give_up = [this](StoreStatus status) {
    Close();
    return status;
  };

  // The first statement that reads the file, so damage shows here.
  int version = 0;
  {
    Statement read(db_, "PRAGMA user_version");
    if (!read.Step()) return give_up(Fail(read.code()));
    version = static_cast<int>(read.Number(0).value_or(0));
  }
  if (version > kSchemaVersion) {
    last_error_ = "The file was written by a newer version of Pulse";
    return give_up(StoreStatus::Failed);
  }

  std::int64_t page_size = 0;
  {
    Statement read(db_, "PRAGMA page_size");
    if (!read.Step()) return give_up(Fail(read.code()));
    page_size = (std::max)(read.Number(0).value_or(0), std::int64_t{1});
  }
  const std::string settings =
      "PRAGMA journal_mode = WAL;"
      "PRAGMA synchronous = FULL;"  // the last minute before a blue screen
      "PRAGMA secure_delete = ON;"
      "PRAGMA temp_store = MEMORY;"
      "PRAGMA max_page_count = " +
      std::to_string(kMaxFileBytes / page_size) + ";";
  if (const StoreStatus status = Execute(settings.c_str());
      status != StoreStatus::Ok) {
    return give_up(status);
  }

  if (version == 0) {
    if (const StoreStatus status = Execute(kSchema);
        status != StoreStatus::Ok) {
      sqlite3_exec(db_, "ROLLBACK", nullptr, nullptr, nullptr);
      return give_up(status);
    }
    return StoreStatus::Ok;
  }

  Statement check(db_, "PRAGMA quick_check(1)");
  if (!check.Step()) return give_up(Fail(check.code()));
  if (check.Text(0) != "ok") {
    last_error_ = check.Text(0);
    return give_up(StoreStatus::Damaged);
  }
  return StoreStatus::Ok;
}

void MetricHistoryStore::Close() {
  if (db_ == nullptr) return;
  // Open gives up while its last statement still exists; this form closes the
  // file as soon as that is gone, where sqlite3_close would refuse.
  sqlite3_close_v2(db_);
  db_ = nullptr;
}

std::int64_t MetricHistoryStore::AppId(const MinuteApp& app, int* code) {
  Statement find(db_,
                 "SELECT id FROM app WHERE executable = ?1 AND sign_in = ?2");
  find.Bind(1, app.executable).Bind(2, app.sign_in);
  if (find.Step()) return find.Number(0).value_or(0);
  if (find.failed()) {
    *code = find.code();
    return 0;
  }
  Statement add(db_, "INSERT INTO app (executable, sign_in) VALUES (?1, ?2)");
  *code = add.Bind(1, app.executable).Bind(2, app.sign_in).Run();
  return *code == SQLITE_DONE ? sqlite3_last_insert_rowid(db_) : 0;
}

StoreStatus MetricHistoryStore::Write(const MinuteRecord& record) {
  if (db_ == nullptr) return StoreStatus::Failed;
  Transaction transaction(db_);
  if (transaction.code() != SQLITE_OK) return Fail(transaction.code());
  {
    Statement insert(
        db_,
        "INSERT OR IGNORE INTO minute (minute_utc, cpu, cpu_max, memory, "
        "memory_max, disk, disk_max, net, net_max, gpu, gpu_max) "
        "VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11)");
    insert.Bind(1, record.minute_utc);
    int column = 2;
    for (const MinuteTotal& total : record.totals) {
      insert.Bind(column++, total.average).Bind(column++, total.maximum);
    }
    if (insert.Run() != SQLITE_DONE) return Fail(insert.code());
  }
  // The clock was set back: this minute is known already, with its apps.
  if (sqlite3_changes(db_) == 0) return StoreStatus::Ok;

  for (const MinuteApp& app : record.apps) {
    if (app.sign_in != kNoSignIn) {
      Statement sign_in(db_, "INSERT OR IGNORE INTO sign_in (id) VALUES (?1)");
      if (sign_in.Bind(1, app.sign_in).Run() != SQLITE_DONE) {
        return Fail(sign_in.code());
      }
    }
    int code = SQLITE_OK;
    const std::int64_t id = AppId(app, &code);
    if (id == 0) return Fail(code);
    Statement insert(db_,
                     "INSERT OR REPLACE INTO app_minute (minute_utc, app, cpu, "
                     "memory, disk, net, gpu) VALUES (?1, ?2, ?3, ?4, ?5, ?6, "
                     "?7)");
    insert.Bind(1, record.minute_utc).Bind(2, id);
    int column = 3;
    for (const std::int64_t value : app.average) insert.Bind(column++, value);
    if (insert.Run() != SQLITE_DONE) return Fail(insert.code());
  }
  const int code = transaction.Commit();
  return code == SQLITE_OK ? StoreStatus::Ok : Fail(code);
}

StoreStatus MetricHistoryStore::SetOwner(std::int64_t sign_in,
                                         const std::string& owner_sid) {
  if (db_ == nullptr) return StoreStatus::Failed;
  // An owner that is known never changes.
  Statement update(db_,
                   "INSERT INTO sign_in (id, owner_sid) VALUES (?1, ?2) "
                   "ON CONFLICT (id) DO UPDATE SET owner_sid = ?2 "
                   "WHERE owner_sid IS NULL");
  const int code = update.Bind(1, sign_in).Bind(2, owner_sid).Run();
  return code == SQLITE_DONE ? StoreStatus::Ok : Fail(code);
}

StoreStatus MetricHistoryStore::PurgeBefore(std::int64_t minute_utc) {
  if (db_ == nullptr) return StoreStatus::Failed;
  Transaction transaction(db_);
  if (transaction.code() != SQLITE_OK) return Fail(transaction.code());
  for (const char* sql :
       {"DELETE FROM minute WHERE minute_utc < ?1",
        "DELETE FROM app_minute WHERE minute_utc < ?1"}) {
    Statement remove(db_, sql);
    if (remove.Bind(1, minute_utc).Run() != SQLITE_DONE) {
      return Fail(remove.code());
    }
  }
  if (const StoreStatus status = Execute(
          "DELETE FROM app WHERE id NOT IN (SELECT app FROM app_minute);"
          "DELETE FROM sign_in WHERE id NOT IN (SELECT sign_in FROM app) "
          "AND id < (SELECT max(id) FROM sign_in);");
      status != StoreStatus::Ok) {
    return status;
  }
  const int code = transaction.Commit();
  return code == SQLITE_OK ? StoreStatus::Ok : Fail(code);
}

std::int64_t MetricHistoryStore::NextSignIn() {
  if (db_ == nullptr) return kNoSignIn + 1;
  Statement read(db_, "SELECT max(id) FROM sign_in");
  return (read.Step() ? read.Number(0).value_or(kNoSignIn) : kNoSignIn) + 1;
}

HistoryExtent MetricHistoryStore::Extent() {
  HistoryExtent extent;
  if (db_ == nullptr) return extent;
  Statement read(db_, "SELECT min(minute_utc), max(disk), max(net) FROM minute");
  if (read.Step()) {
    extent.oldest_minute_utc = read.Number(0);
    extent.highest_disk = read.Number(1).value_or(0);
    extent.highest_network = read.Number(2).value_or(0);
  }
  return extent;
}

HistoryRange MetricHistoryStore::Read(std::int64_t from, std::int64_t to,
                                      std::uint32_t max_points) {
  HistoryRange range;
  if (db_ == nullptr || to < from || max_points == 0) return range;
  const std::int64_t minutes = to - from + 1;
  const std::int64_t step = (minutes + max_points - 1) / max_points;
  range.minutes_per_point = static_cast<std::uint32_t>(step);

  Statement read(
      db_,
      "SELECT ?1 + (minute_utc - ?1) / ?3 * ?3 AS point, "
      "avg(cpu), max(cpu_max), avg(memory), max(memory_max), "
      "avg(disk), max(disk_max), avg(net), max(net_max), "
      "avg(gpu), max(gpu_max) "
      "FROM minute WHERE minute_utc BETWEEN ?1 AND ?2 "
      "GROUP BY point ORDER BY point");
  read.Bind(1, from).Bind(2, to).Bind(3, step);
  while (read.Step()) {
    HistoryPoint point;
    point.minute_utc = read.Number(0).value_or(0);
    int column = 1;
    for (MinuteTotal& total : point.totals) {
      total.average = read.Number(column++);
      total.maximum = read.Number(column++);
    }
    range.points.push_back(point);
  }
  return range;
}

AppsOfMinute MetricHistoryStore::ReadApps(std::int64_t minute_utc,
                                          const std::string& viewer_sid) {
  AppsOfMinute result;
  if (db_ == nullptr) return result;
  {
    Statement exists(db_, "SELECT 1 FROM minute WHERE minute_utc = ?1");
    result.recorded = exists.Bind(1, minute_utc).Step();
  }
  if (!result.recorded) return result;

  Statement read(
      db_,
      "SELECT app.executable, app.sign_in, sign_in.owner_sid, use.cpu, "
      "use.memory, use.disk, use.net, use.gpu "
      "FROM app_minute AS use JOIN app ON app.id = use.app "
      "LEFT JOIN sign_in ON sign_in.id = app.sign_in "
      "WHERE use.minute_utc = ?1");
  read.Bind(1, minute_utc);
  while (read.Step()) {
    MinuteApp app;
    app.executable = read.Text(0);
    app.sign_in = read.Number(1).value_or(kNoSignIn);
    int column = 3;
    for (std::int64_t& value : app.average) {
      value = read.Number(column++).value_or(0);
    }
    const std::string owner = read.Text(2);
    if (app.sign_in == kNoSignIn || (!owner.empty() && owner == viewer_sid)) {
      result.apps.push_back(std::move(app));
      continue;
    }
    result.has_other_users = true;
    for (std::size_t r = 0; r < kResourceCount; ++r) {
      result.other_users[r] += app.average[r];
    }
  }
  return result;
}

}  // namespace pulse
