using FileSync.Models;

namespace FileSync.Services;

public static class CatalogService
{
    // Читает все файлы каталога (без подкаталогов): имя без расширения, расширение, дата изменения.
    public static List<FileRecord> ReadCatalog(string path)
    {
        if (!Directory.Exists(path))
            throw new DirectoryNotFoundException($"Каталог не найден: {path}");

        var result = new List<FileRecord>();
        foreach (var file in Directory.EnumerateFiles(path))
        {
            var name = Path.GetFileNameWithoutExtension(file);
            var ext = Path.GetExtension(file).TrimStart('.').ToLowerInvariant();
            var date = File.GetLastWriteTime(file);
            result.Add(new FileRecord(name, ext, date));
        }
        return result.OrderBy(f => f.FileName, StringComparer.OrdinalIgnoreCase).ToList();
    }

    // Удаление файла из каталога (для демо "удалено")
    public static void DeleteFile(string path, string fileName)
    {
        var full = Path.Combine(path, fileName);
        if (!File.Exists(full))
            throw new FileNotFoundException($"Файл не найден: {full}");
        File.Delete(full);
    }
}
