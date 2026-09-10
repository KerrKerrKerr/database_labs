using FileSync.Models;
using FileSync.Services;
using Npgsql;

const string ConnectionString =
    "Host=127.0.0.1;Port=5432;Database=files_db;Username=postgres;Password=hospital2026";
const string CatalogPath = "/home/ker/bd_project/work5_csharp/test_catalog";

PrintHeader();

while (true)
{
    Console.WriteLine("Меню:");
    Console.WriteLine("  1) Файлы из базы данных");
    Console.WriteLine("  2) Файлы из каталога");
    Console.WriteLine("  3) Синхронизация (каталог -> БД)");
    Console.WriteLine("  4) Выход");
    Console.Write("Ваш выбор: ");
    var choice = Console.ReadLine()?.Trim();

    switch (choice)
    {
        case "1":
            ShowFromDb();
            break;
        case "2":
            ShowFromCatalog();
            break;
        case "3":
            Sync();
            break;
        case "4":
            Console.WriteLine("До свидания!");
            return;
        default:
            Console.WriteLine($"Неизвестный пункт «{choice}».");
            break;
    }
    Console.WriteLine();
}

void PrintHeader()
{
    Console.WriteLine("=== Синхронизация файлового каталога и БД (C# / Npgsql) ===");
    Console.WriteLine($"Каталог: {CatalogPath}");
    Console.WriteLine("БД:      files_db (таблица files: id, name_file, ext_file, date_file)");
    Console.WriteLine();
}

void ShowFromDb()
{
    try
    {
        using var db = new DbService(ConnectionString);
        var files = db.LoadAll();
        Console.WriteLine($"Файлов в БД: {files.Count}");
        PrintTable(files);
    }
    catch (NpgsqlException ex)
    {
        Console.WriteLine($"Ошибка БД: {ex.Message}");
    }
}

void ShowFromCatalog()
{
    try
    {
        var files = CatalogService.ReadCatalog(CatalogPath);
        Console.WriteLine($"Файлов в каталоге: {files.Count}");
        PrintTable(files);
    }
    catch (DirectoryNotFoundException ex)
    {
        Console.WriteLine($"Ошибка каталога: {ex.Message}");
    }
    catch (UnauthorizedAccessException ex)
    {
        Console.WriteLine($"Ошибка доступа к каталогу: {ex.Message}");
    }
}

void Sync()
{
    List<FileRecord> catalog;
    try
    {
        catalog = CatalogService.ReadCatalog(CatalogPath);
    }
    catch (Exception ex) when (ex is DirectoryNotFoundException or UnauthorizedAccessException)
    {
        Console.WriteLine($"Ошибка каталога, синхронизация не запущена: {ex.Message}");
        return;
    }

    try
    {
        using var db = new DbService(ConnectionString);
        Console.WriteLine($"Файлов в каталоге: {catalog.Count}. Запускаю синхронизацию...");
        var (added, deleted, changed) = db.Sync(catalog);
        Console.WriteLine("Транзакция зафиксирована (COMMIT).");
        Console.WriteLine($"  Добавлено: {added}");
        Console.WriteLine($"  Удалено:   {deleted}");
        Console.WriteLine($"  Изменено:  {changed}");
    }
    catch (NpgsqlException ex)
    {
        Console.WriteLine($"Ошибка БД, транзакция отменена (ROLLBACK): {ex.Message}");
    }
}

void PrintTable(List<FileRecord> files)
{
    if (files.Count == 0)
    {
        Console.WriteLine("(пусто)");
        return;
    }
    Console.WriteLine("  " + "id".PadLeft(4) + "  " + "имя".PadRight(26) + "расш".PadLeft(9) + "  дата изменения");
    Console.WriteLine(new string('-', 72));
    foreach (var f in files)
    {
        var id = f.Id == 0 ? "-" : f.Id.ToString();
        Console.WriteLine(id.PadLeft(4) + "  " +
                          f.Name.PadRight(26) +
                          (f.Ext is "" ? "-" : f.Ext).PadLeft(9) +
                          "  " + f.Date.ToString("yyyy-MM-dd HH:mm:ss"));
    }
}
