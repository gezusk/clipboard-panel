// What a clip is, how its contents are packed, and the fixed limits.
using System;
using System.Collections.Generic;
using System.IO;
using System.Security.Cryptography;

namespace ClipboardPanel
{
    public enum Tab { Text, Media, Files }

    // Image is a picture that was copied. Picture is a picture file that was copied.
    public enum Look { Text, Link, Image, Picture, Audio, Video, File, Folder, Mixed }

    public static class Limits
    {
        public const long ClipBytes = 50L * 1024 * 1024;
        public const int SecretSeconds = 60;
        public const int TitleLength = 300;
    }

    public class Clip
    {
        public string Id;
        public Tab Tab;
        public Look Look;
        public string Title = "";
        public string Detail = "";
        public string Source = "";
        public DateTime LastCopied;    // UTC
        public DateTime? PinnedAt;     // UTC
        public string Hash = "";
        public long Bytes;
        public long ImageBytes;
        public bool HasThumb;
        public string Icon = ".";      // which icon it gets: a file ending, "https", "http", "folder", or "." for a plain file
        public string Font;            // the font it was copied in, when known
        public bool Bold, Italic;
        public bool Several;           // more than one file
        public string Name;            // what the user calls it, or null
        public string Group;           // the group it's pinned in, or null
        public DateTime? SecretUntil;  // UTC. Set only while a clip looks like a password.

        public static string NewId()
        {
            byte[] b = new byte[16];
            using (RandomNumberGenerator r = RandomNumberGenerator.Create()) r.GetBytes(b);
            return BitConverter.ToString(b).Replace("-", "").ToLowerInvariant();
        }

        public Clip Copy() { return (Clip)MemberwiseClone(); }
    }

    // The saved formats of one clip: text and files as UTF-16, html and rtf as copied, png.
    public class Payload
    {
        private const int Mark = 0x31504C43; // "CLP1"
        public readonly Dictionary<string, byte[]> Formats = new Dictionary<string, byte[]>();

        public long Size
        {
            get { long n = 0; foreach (byte[] b in Formats.Values) n += b.Length; return n; }
        }

        public byte[] ToBytes()
        {
            using (MemoryStream s = new MemoryStream())
            using (BinaryWriter w = new BinaryWriter(s))
            {
                w.Write(Mark);
                w.Write(Formats.Count);
                foreach (KeyValuePair<string, byte[]> f in Formats)
                {
                    w.Write(f.Key);
                    w.Write(f.Value.Length);
                    w.Write(f.Value);
                }
                w.Flush();
                return s.ToArray();
            }
        }

        public static Payload FromBytes(byte[] bytes)
        {
            try
            {
                Payload p = new Payload();
                using (MemoryStream s = new MemoryStream(bytes))
                using (BinaryReader r = new BinaryReader(s))
                {
                    if (r.ReadInt32() != Mark) throw new InvalidDataException();
                    for (int left = r.ReadInt32(); left > 0; left--)
                    {
                        string name = r.ReadString();
                        int length = r.ReadInt32();
                        if (length < 0 || length > s.Length - s.Position) throw new InvalidDataException();
                        p.Formats[name] = r.ReadBytes(length);
                    }
                    if (s.Position != s.Length) throw new InvalidDataException();
                }
                return p;
            }
            catch (Exception) { throw new InvalidDataException("This clip can't be read."); }
        }
    }
}
