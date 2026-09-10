using FileSync.Models;
using Npgsql;

namespace FileSync.Services;

public sealed class DbService : IDisposable
{
    private readonly NpgsqlConnection _conn;

    public DbService(string connectionString)
    {
        _conn = new NpgsqlConnection(connectionString);
        _conn.Open(); // бросит NpgsqlException, если БД недоступна
    }

    public List<FileRecord> LoadAll()
    {
        using var cmd = new NpgsqlCommand(
            "SELECT id, name_file, ext_file, date_file FROM files ORDER BY name_file, ext_file", _conn);
        using var rd = cmd.ExecuteReader();
        var list = new List<FileRecord>();
        while (rd.Read())
            list.Add(new FileRecord(rd.GetInt32(0), rd.GetString(1), rd.GetString(2), rd.GetDateTime(3)));
        return list;
    }

    // Синхронизация «каталог -> БД» в ОДНОЙ транзакции:
    //   добавлено  — файл есть в каталоге, нет в БД        -> INSERT
    //   удалено    — файл есть в БД, нет в каталоге        -> DELETE
    //   изменено   — имя совпало, но дата отличается       -> UPDATE
    public (int Added, int Deleted, int Changed) Sync(IReadOnlyList<FileRecord> catalogFiles)
    {
        const double DateToleranceSeconds = 2.0;

        using var tx = _conn.BeginTransaction();
        try
        {
            var dbFiles = new Dictionary<string, (string Name, string Ext, DateTime Date)>();
            using (var cmd = new NpgsqlCommand(
                       "SELECT name_file, ext_file, date_file FROM files FOR UPDATE", _conn, tx))
            using (var rd = cmd.ExecuteReader())
            {
                while (rd.Read())
                    dbFiles[FileRecord.Key(rd.GetString(0), rd.GetString(1))] =
                        (rd.GetString(0), rd.GetString(1), rd.GetDateTime(2));
            }

            var catFiles = catalogFiles
                .ToDictionary(f => FileRecord.Key(f.Name, f.Ext), f => f);

            int added = 0, deleted = 0, changed = 0;

            foreach (var f in catalogFiles)
            {
                var key = FileRecord.Key(f.Name, f.Ext);
                if (dbFiles.TryGetValue(key, out var d))
                {
                    if (Math.Abs((d.Date - f.Date).TotalSeconds) > DateToleranceSeconds)
                    {
                        using var upd = new NpgsqlCommand(
                            "UPDATE files SET date_file = @date WHERE name_file = @name AND ext_file = @ext",
                            _conn, tx);
                        upd.Parameters.AddWithValue("@date", f.Date);
                        upd.Parameters.AddWithValue("@name", f.Name);
                        upd.Parameters.AddWithValue("@ext", f.Ext);
                        upd.ExecuteNonQuery();
                        changed++;
                    }
                }
                else
                {
                    using var ins = new NpgsqlCommand(
                        "INSERT INTO files (name_file, ext_file, date_file) VALUES (@name, @ext, @date)",
                        _conn, tx);
                    ins.Parameters.AddWithValue("@name", f.Name);
                    ins.Parameters.AddWithValue("@ext", f.Ext);
                    ins.Parameters.AddWithValue("@date", f.Date);
                    ins.ExecuteNonQuery();
                    added++;
                }
            }

            foreach (var (key, d) in dbFiles)
            {
                if (!catFiles.ContainsKey(key))
                {
                    using var del = new NpgsqlCommand(
                        "DELETE FROM files WHERE name_file = @name AND ext_file = @ext", _conn, tx);
                    del.Parameters.AddWithValue("@name", d.Name);
                    del.Parameters.AddWithValue("@ext", d.Ext);
                    del.ExecuteNonQuery();
                    deleted++;
                }
            }

            tx.Commit();
            return (added, deleted, changed);
        }
        catch
        {
            tx.Rollback();
            throw;
        }
    }

    public void Dispose() => _conn.Dispose();
}
