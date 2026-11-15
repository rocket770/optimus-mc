using System;
using System.Collections.Generic;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using Microsoft.Win32.SafeHandles;

namespace OptimusTerminal
{
    public sealed class LogRecord
    {
        public string Kind { get; private set; }
        public string Text { get; private set; }

        public LogRecord(string kind, string text)
        {
            Kind = kind;
            Text = text;
        }
    }

    // A bounded UTF-8 file follower. It never holds a Minecraft tick or a control connection.
    public sealed class LogTail : IDisposable
    {
        private static readonly Regex Formatting = new Regex("\u00a7[0-9a-fk-or]", RegexOptions.IgnoreCase);
        private static readonly Regex Ansi = new Regex(@"\x1b\[[0-?]*[ -/]*[@-~]|\x1b\][^\x07\x1b]*(?:\x07|\x1b\\)");
        private static readonly Regex Controls = new Regex(@"[\x00-\x1f\x7f-\x9f]");
        private static readonly Regex Header = new Regex(@"^\[\d{2}:\d{2}:\d{2}\] \[[^\]]+/(?:TRACE|DEBUG|INFO|WARN|ERROR|FATAL)\]: ?");
        private readonly string path;
        private readonly byte[] bytes = new byte[8192];
        private readonly char[] characters = new char[Encoding.UTF8.GetMaxCharCount(8192)];
        private readonly StringBuilder partial = new StringBuilder();
        private FileStream stream;
        private Decoder decoder;
        private string identity;
        private bool opened, skipPartial;
        private string previousKind = "debug";

        public LogTail(string path)
        {
            this.path = path;
        }

        public IList<LogRecord> Read()
        {
            var result = new Queue<LogRecord>();
            if (!File.Exists(path)) return new List<LogRecord>();
            bool initial = !opened;
            FileStream candidate = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete);
            string currentIdentity;
            try { currentIdentity = Identify(candidate); }
            catch { candidate.Dispose(); throw; }
            bool replaced = stream == null || identity != currentIdentity || stream.Length < stream.Position;
            if (replaced)
            {
                Dispose();
                stream = candidate;
                identity = currentIdentity;
                decoder = new UTF8Encoding(false, true).GetDecoder();
                partial.Clear();
                previousKind = "debug";
                opened = true;
                long start = initial ? Math.Max(0, stream.Length - 65536) : 0;
                stream.Position = start;
                skipPartial = start > 0;
            }
            else candidate.Dispose();
            int budget = 65536, dropped = 0;
            while (budget > 0)
            {
                int count = stream.Read(bytes, 0, Math.Min(bytes.Length, budget));
                if (count == 0) break;
                budget -= count;
                int length;
                try { length = decoder.GetChars(bytes, 0, count, characters, 0, false); }
                catch (DecoderFallbackException)
                {
                    // Older Windows/Forge layouts use the system code page without a BOM.
                    decoder = Encoding.Default.GetDecoder();
                    length = decoder.GetChars(bytes, 0, count, characters, 0, false);
                }
                for (int i = 0; i < length; i++)
                {
                    char value = characters[i];
                    if (value == '\n')
                    {
                        if (!skipPartial && partial.Length > 0)
                        {
                            string text = Clean(partial.ToString());
                            Match header = Header.Match(text);
                            if (header.Success)
                                previousKind = text.Substring(header.Length).StartsWith("[CHAT] ", StringComparison.Ordinal) ? "chat" : "debug";
                            if (!String.IsNullOrWhiteSpace(text))
                            {
                                result.Enqueue(new LogRecord(previousKind, text));
                                if (result.Count > (initial ? 30 : 128)) { result.Dequeue(); dropped++; }
                            }
                        }
                        partial.Clear();
                        skipPartial = false;
                    }
                    else if (value != '\r' && !skipPartial && partial.Length < 8192)
                        partial.Append(value);
                }
            }
            var records = new List<LogRecord>();
            if (dropped > 0 && !initial)
                records.Add(new LogRecord("debug", "Skipped " + dropped + " log lines during a burst; the full log remains on disk."));
            records.AddRange(result);
            return records;
        }

        public static string Clean(string value)
        {
            return Controls.Replace(Ansi.Replace(Formatting.Replace(value, ""), ""), "");
        }

        private static string Identify(FileStream file)
        {
            // Windows file tunneling can preserve creation times after a log is replaced.
            if (Environment.OSVersion.Platform != PlatformID.Win32NT)
                return File.GetCreationTimeUtc(file.Name).Ticks.ToString();
            FileInformation info;
            if (!GetFileInformationByHandle(file.SafeFileHandle, out info))
                throw new IOException("Cannot identify log file.", new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error()));
            return info.VolumeSerial + ":" + info.IndexHigh + ":" + info.IndexLow;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct FileInformation
        {
            public uint Attributes;
            public System.Runtime.InteropServices.ComTypes.FILETIME Created, Accessed, Written;
            public uint VolumeSerial, SizeHigh, SizeLow, Links, IndexHigh, IndexLow;
        }

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern bool GetFileInformationByHandle(SafeFileHandle handle, out FileInformation information);

        public void Dispose()
        {
            if (stream != null) stream.Dispose();
            stream = null;
        }
    }
}