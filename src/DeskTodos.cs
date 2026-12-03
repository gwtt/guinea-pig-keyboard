using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;

namespace WheekKeys
{
    internal sealed class DeskTodo
    {
        internal readonly Guid Id;
        internal readonly string Text;
        internal readonly DateTimeOffset Created;
        internal readonly DateTimeOffset? Completed;

        internal DeskTodo(Guid id, string text, DateTimeOffset created, DateTimeOffset? completed)
        { Id = id; Text = text; Created = created; Completed = completed; }

        internal string SignCaption
        {
            get
            {
                const string marker = "☐ ";
                int count = marker.Length, cut = 0;
                var elements = StringInfo.GetTextElementEnumerator(Text);
                while (elements.MoveNext())
                {
                    string element = elements.GetTextElement();
                    count += element.Count(c => !char.IsLowSurrogate(c));
                    if (count > PetText.SignLimit) return marker + Text.Substring(0, cut).TrimEnd('\u200d') + "…";
                    if (count < PetText.SignLimit) cut = elements.ElementIndex + element.Length;
                }
                return marker + Text;
            }
        }
    }

    internal sealed class DeskTodos
    {
        private const string Header = "WheekKeysTodos1";
        private const string Stamp = "yyyy-MM-dd'T'HH:mm:ss.fffzzz";
        private readonly string path;
        private List<DeskTodo> items = new List<DeskTodo>();
        internal string LoadError { get; private set; }
        internal IEnumerable<DeskTodo> Items { get { return items.AsReadOnly(); } }
        internal DeskTodo Current { get { return items.FirstOrDefault(item => !item.Completed.HasValue); } }

        internal DeskTodos(string directory)
        {
            path = Path.Combine(directory, "todos.tsv");
            try { items = Read(); }
            catch (Exception e) { if (!IsStorageError(e)) throw; LoadError = "无法读取待办记录。"; }
        }

        private List<DeskTodo> Read()
        {
            var result = new List<DeskTodo>();
            string[] lines;
            try { lines = File.ReadAllLines(path, new UTF8Encoding(false, true)); }
            catch (FileNotFoundException) { return result; }
            catch (DirectoryNotFoundException) { return result; }
            if (lines.Length == 0 || lines[0] != Header) throw new InvalidDataException();
            var ids = new HashSet<Guid>();
            for (int i = 1; i < lines.Length; i++)
            {
                var fields = lines[i].Split('\t');
                Guid id;
                DateTimeOffset created, completed = default(DateTimeOffset);
                string normalized;
                if (fields.Length != 4 || !Guid.TryParseExact(fields[0], "D", out id) || !ids.Add(id) ||
                    !ParseStamp(fields[1], out created) || (fields[2].Length != 0 && !ParseStamp(fields[2], out completed)) ||
                    !PetText.TryNormalize(fields[3], int.MaxValue, out normalized) || normalized.Length == 0 || normalized != fields[3])
                    throw new InvalidDataException();
                result.Add(new DeskTodo(id, normalized, created, fields[2].Length == 0 ? (DateTimeOffset?)null : completed));
            }
            return result;
        }

        private static bool ParseStamp(string value, out DateTimeOffset parsed)
        { return DateTimeOffset.TryParseExact(value, Stamp, CultureInfo.InvariantCulture, DateTimeStyles.None, out parsed); }

        private static bool IsStorageError(Exception e)
        { return e is IOException || e is InvalidDataException || e is UnauthorizedAccessException || e is DecoderFallbackException; }

        internal bool Add(string text, DateTimeOffset now, out string error)
        {
            string normalized;
            if (!PetText.TryNormalize(text, int.MaxValue, out normalized) || normalized.Length == 0)
            { error = "请输入一行待办。"; return false; }
            return Save(list => list.Add(new DeskTodo(Guid.NewGuid(), normalized, now, null)), out error);
        }

        internal bool Complete(Guid id, DateTimeOffset now, out string error)
        {
            return Save(list => {
                int index = list.FindIndex(t => t.Id == id);
                if (index < 0) throw new InvalidDataException();
                var item = list[index];
                if (!item.Completed.HasValue) list[index] = new DeskTodo(id, item.Text, item.Created, now);
            }, out error);
        }

        private bool Save(Action<List<DeskTodo>> change, out string error)
        {
            error = null;
            string pending = path + "." + Guid.NewGuid().ToString("N") + ".tmp";
            try
            {
                Directory.CreateDirectory(Path.GetDirectoryName(path));
                using (new FileStream(path + ".lock", FileMode.OpenOrCreate, FileAccess.ReadWrite, FileShare.None))
                {
                    var updated = Read();
                    change(updated);
                    using (var writer = new StreamWriter(pending, false, new UTF8Encoding(false)))
                    {
                        writer.NewLine = "\n";
                        writer.WriteLine(Header);
                        foreach (var item in updated)
                            writer.WriteLine(string.Join("\t", item.Id.ToString("D"), item.Created.ToString(Stamp, CultureInfo.InvariantCulture),
                                item.Completed.HasValue ? item.Completed.Value.ToString(Stamp, CultureInfo.InvariantCulture) : "", item.Text));
                    }
                    if (File.Exists(path)) File.Replace(pending, path, null); else File.Move(pending, path);
                    items = updated;
                    LoadError = null;
                }
                return true;
            }
            catch (Exception e) { if (!IsStorageError(e)) throw; error = "未能保存待办，请检查本机记录后重试。"; return false; }
            finally { try { File.Delete(pending); } catch (IOException) { } catch (UnauthorizedAccessException) { } }
        }
    }
}
