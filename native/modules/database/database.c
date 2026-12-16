#include <scheme.h>
#include <sqlite3.h>
#include <stdio.h>
#include <string.h>

// Failed connections have no handle to carry their error message.
#ifdef _MSC_VER
static __declspec(thread) char open_error[512];
#else
static _Thread_local char open_error[512];
#endif

static sqlite3 *moi_db_open(const char *path) {
    sqlite3 *db = NULL;
    int rc = sqlite3_open_v2(path, &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, NULL);
    if (rc != SQLITE_OK) {
        snprintf(open_error, sizeof(open_error), "%s", db ? sqlite3_errmsg(db) : sqlite3_errstr(rc));
        sqlite3_close(db);
        return NULL;
    }
    sqlite3_extended_result_codes(db, 1);
    sqlite3_busy_timeout(db, 250);
    return db;
}

static const char *moi_db_message(sqlite3 *db) {
    return db ? sqlite3_errmsg(db) : open_error;
}

static sqlite3_stmt *moi_db_prepare(sqlite3 *db, const char *sql) {
    sqlite3_stmt *stmt = NULL;
    const char *tail = NULL;
    if (sqlite3_prepare_v2(db, sql, -1, &stmt, &tail) != SQLITE_OK) return NULL;
    if (tail && tail[strspn(tail, " \t\r\n")]) {
        sqlite3_finalize(stmt);
        return NULL;
    }
    return stmt;
}

// Never retain a pointer into Chez's moving heap. SQLite needs its own
// copy for bound parameters, including strings with embedded NUL bytes.
static int moi_db_bind_bytes(sqlite3_stmt *stmt, int index, int text,
                             const void *bytes, int size) {
    if (!size) bytes = "";
    return text ? sqlite3_bind_text(stmt, index, bytes, size, SQLITE_TRANSIENT)
                : sqlite3_bind_blob(stmt, index, bytes, size, SQLITE_TRANSIENT);
}

static int moi_db_read(sqlite3_stmt *stmt, int column, int text, void *bytes, int size) {
    const void *p = text ? (const void *)sqlite3_column_text(stmt, column)
                         : sqlite3_column_blob(stmt, column);
    if ((!p && size) || sqlite3_column_bytes(stmt, column) != size) return 0;
    if (size) memcpy(bytes, p, (size_t)size);
    return 1;
}

void moi_database_register(void) {
#define BIND(name) Sforeign_symbol(#name, (void *)name)
    BIND(moi_db_open); BIND(moi_db_message); BIND(moi_db_prepare);
    BIND(moi_db_bind_bytes); BIND(moi_db_read);
    BIND(sqlite3_extended_errcode);
    BIND(sqlite3_close); BIND(sqlite3_finalize); BIND(sqlite3_step);
    BIND(sqlite3_bind_parameter_count); BIND(sqlite3_bind_int64);
    BIND(sqlite3_bind_double); BIND(sqlite3_bind_null);
    BIND(sqlite3_column_count); BIND(sqlite3_column_type); BIND(sqlite3_column_bytes);
    BIND(sqlite3_column_int64); BIND(sqlite3_column_double);
    BIND(sqlite3_changes64); BIND(sqlite3_last_insert_rowid);
#undef BIND
}
