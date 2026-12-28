// The list of clips in memory. It never touches the disk. The caller handles locking and passes in the time.
using System;
using System.Collections.Generic;
using System.Linq;

namespace ClipboardPanel
{
    public class History
    {
        private static readonly StringComparer AnyCase = StringComparer.OrdinalIgnoreCase;
        private readonly List<Clip> clips; // most recently added or copied first
        private readonly HashSet<string> folded; // groups that are folded closed

        public History(State state)
        {
            clips = state.Clips.OrderByDescending(c => c.LastCopied).ToList();
            folded = new HashSet<string>(state.Folded, AnyCase);
        }

        public int Version { get; private set; }

        public IList<Clip> In(string tab)
        {
            if (tab == "pinned") // those without a group, then the groups from A to Z
                return clips.Where(c => c.PinnedAt != null).OrderBy(c => c.Group != null).ThenBy(c => c.Group, StringComparer.CurrentCultureIgnoreCase).ThenBy(c => c.Group, AnyCase)
                    .ThenByDescending(c => c.PinnedAt).ToList();
            Tab wanted;
            switch (tab)
            {
                case "text": wanted = Tab.Text; break;
                case "media": wanted = Tab.Media; break;
                case "files": wanted = Tab.Files; break;
                default: throw new ArgumentException("Unknown tab.");
            }
            return clips.Where(c => c.PinnedAt == null && c.Tab == wanted).OrderByDescending(c => c.LastCopied).ToList();
        }

        public Clip Find(string id) { return clips.FirstOrDefault(c => c.Id == id); }

        public Clip Same(string hash) { return clips.FirstOrDefault(c => c.Hash == hash); }

        public bool HasSecrets { get { return clips.Any(c => c.SecretUntil != null); } }

        // Returns the clip already in the list when the same thing is copied again.
        public Clip Add(Clip clip, DateTime now)
        {
            Clip same = Same(clip.Hash);
            if (same != null)
            {
                if (same.SecretUntil != null) same.SecretUntil = clip.SecretUntil;
                same.Source = clip.Source;
                same.Icon = clip.Icon;
                if (same.PinnedAt == null) // a pinned clip keeps the formatting it was pinned with
                {
                    same.Font = clip.Font;
                    same.Bold = clip.Bold;
                    same.Italic = clip.Italic;
                }
                Touch(same.Id, now);
                return same;
            }
            clip.LastCopied = now;
            clips.Insert(0, clip);
            Version++;
            return clip;
        }

        public void Touch(string id, DateTime now)
        {
            Clip c = Find(id);
            if (c == null) return;
            c.LastCopied = now;
            clips.Remove(c);
            clips.Insert(0, c);
            Version++;
        }

        public void Pin(string id, bool on, DateTime now)
        {
            Clip c = Find(id);
            if (c == null || on == (c.PinnedAt != null)) return;
            c.PinnedAt = on ? now : (DateTime?)null;
            if (on) c.SecretUntil = null;
            else c.Group = null;
            Version++;
        }

        // ---- Names and groups. A group is there as long as a clip is in it.

        public void Name(string id, string name)
        {
            Find(id).Name = name == "" ? null : name;
            Version++;
        }

        public IList<string> Groups
        {
            get { return clips.Where(c => c.Group != null).Select(c => c.Group).Distinct(AnyCase).OrderBy(g => g, StringComparer.CurrentCultureIgnoreCase).ToList(); }
        }

        // "" takes the clip out of its group. Capitals don't make a different group.
        public void Move(string id, string group)
        {
            Find(id).Group = group == "" ? null : Groups.FirstOrDefault(g => AnyCase.Equals(g, group)) ?? group;
            Version++;
        }

        // Renaming to another group's name puts the clips in that group. "" leaves them without one.
        public void Rename(string group, string to)
        {
            List<Clip> its = clips.Where(c => AnyCase.Equals(c.Group, group)).ToList();
            bool wasFolded = folded.Remove(group);
            foreach (Clip c in its) c.Group = null;
            string name = Groups.FirstOrDefault(g => AnyCase.Equals(g, to));
            if (name == null && to != "")
            {
                name = to;
                if (wasFolded) folded.Add(to);
            }
            foreach (Clip c in its) c.Group = name;
            Version++;
        }

        public bool IsFolded(string group) { return folded.Contains(group); }

        public void Fold(string group)
        {
            if (!folded.Remove(group)) folded.Add(group);
            Version++;
        }

        public void Keep(string id)
        {
            Clip c = Find(id);
            if (c == null || c.SecretUntil == null) return;
            c.SecretUntil = null;
            Version++;
        }

        public IList<string> Remove(string id)
        {
            return Remove(clips.Where(c => c.Id == id));
        }

        // Applies the 60-second rule and the limits. Pinned clips are never touched. When the settings couldn't be read,
        // only the 60-second rule counts.
        public IList<string> Tidy(DateTime now, Settings s, bool trusted)
        {
            List<string> gone = new List<string>();
            gone.AddRange(Remove(clips.Where(c => TimeIsUp(c, now))));
            if (trusted) gone.AddRange(Remove(Extra(now, s)));
            return gone;
        }

        // How many clips these settings would clear now. Clips that go anyway, by the 60-second rule, aren't counted.
        public int WouldClear(DateTime now, Settings s) { return Extra(now, s).Count; }

        // The clips that are too old, and then the oldest ones over each limit.
        private List<Clip> Extra(DateTime now, Settings s)
        {
            List<Clip> left = Loose().Where(c => !TimeIsUp(c, now)).ToList(), all = left;
            if (s.ClearDays != Settings.Never) left = left.Where(c => c.LastCopied >= now.AddDays(-s.ClearDays)).ToList();
            left = left.Take(s.MostClips).ToList();
            long used = 0, room = s.ImageMb * 1024L * 1024;
            HashSet<Clip> over = new HashSet<Clip>(left.Where(c => c.ImageBytes > 0).SkipWhile(c => (used += c.ImageBytes) <= room));
            return all.Except(left.Where(c => !over.Contains(c))).ToList();
        }

        private static bool TimeIsUp(Clip c, DateTime now) { return c.SecretUntil != null && c.SecretUntil <= now; }

        // What may be written to disk: copies of everything except clips that look like passwords.
        public State Snapshot(bool paused)
        {
            return new State { Paused = paused, Folded = Groups.Where(IsFolded).ToList(), Clips = clips.Where(c => c.SecretUntil == null).Select(c => c.Copy()).ToList() };
        }

        private IEnumerable<Clip> Loose()
        {
            return clips.Where(c => c.PinnedAt == null).OrderByDescending(c => c.LastCopied);
        }

        private IList<string> Remove(IEnumerable<Clip> which)
        {
            List<Clip> gone = which.ToList();
            foreach (Clip c in gone) clips.Remove(c);
            if (gone.Count > 0) Version++;
            return gone.Select(c => c.Id).ToList();
        }
    }
}
