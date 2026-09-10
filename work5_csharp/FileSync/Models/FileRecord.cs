namespace FileSync.Models;

public sealed record FileRecord(int Id, string Name, string Ext, DateTime Date)
{
    public string FileName => string.IsNullOrEmpty(Ext) ? Name : $"{Name}.{Ext}";
    public static string Key(string name, string ext) => $"{name}.{ext}";
    public FileRecord(string name, string ext, DateTime date) : this(0, name, ext, date) { }
}
