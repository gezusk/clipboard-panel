// Finds out whether copied files are still there. A network drive can take many seconds to answer, so this has its own
// thread, and only looks at the clips being shown.
using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading;

namespace ClipboardPanel
{
    internal class FileCheck
    {
        private const int EverySeconds = 30;

        private class Known { public string[] Paths; public bool Gone; public DateTime Next; }

        private readonly Func<string, string[]> pathsOf;
        private readonly Func<string, bool> there;
        private readonly Func<DateTime> now;
        private readonly Action changed;
        private readonly object gate = new object();
        private readonly Dictionary<string, Known> known = new Dictionary<string, Known>();
        private List<string> shown = new List<string>();
        private bool stopped;

        public FileCheck(Func<string, string[]> pathsOf, Func<string, bool> there, Func<DateTime> now, Action changed)
        {
            this.pathsOf = pathsOf;
            this.there = there;
            this.now = now;
            this.changed = changed;
            new Thread(Work) { IsBackground = true, Name = "Clipboard Panel files" }.Start();
        }

        public void Show(IEnumerable<string> ids)
        {
            lock (gate)
            {
                shown = ids.ToList();
                Monitor.PulseAll(gate);
            }
        }

        public bool IsGone(string id)
        {
            Known k;
            lock (gate) return known.TryGetValue(id, out k) && k.Gone;
        }

        // Look again the next time it's shown.
        public void Forget(string id) { lock (gate) known.Remove(id); }

        // Doesn't wait: the thread may be stuck on a drive that isn't answering.
        public void Stop()
        {
            lock (gate)
            {
                stopped = true;
                Monitor.PulseAll(gate);
            }
        }

        private void Work()
        {
            for (; ; )
            {
                string id;
                Known k;
                lock (gate)
                {
                    while (!stopped && (id = NextDue()) == null) Monitor.Wait(gate, shown.Count == 0 ? Timeout.Infinite : 1000);
                    if (stopped) return;
                    id = NextDue();
                    if (!known.TryGetValue(id, out k)) known[id] = k = new Known();
                    k.Next = now().AddSeconds(EverySeconds);
                }
                try
                {
                    if (k.Paths == null) k.Paths = pathsOf(id);
                    bool gone = k.Paths.Length > 0 && !k.Paths.Any(there), different;
                    lock (gate)
                    {
                        different = k.Gone != gone && !stopped;
                        k.Gone = gone;
                    }
                    if (different) changed();
                }
                catch (Exception) { } // a clip that can't be read says so when it's used
            }
        }

        private string NextDue()
        {
            DateTime at = now();
            Known k;
            return shown.FirstOrDefault(id => !known.TryGetValue(id, out k) || at >= k.Next);
        }
    }
}
