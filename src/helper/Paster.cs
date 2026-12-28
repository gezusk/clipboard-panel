// Goes back to the program that was in use and presses Ctrl+V there. It never presses anything unless that program is in front.
using System;
using System.Collections.Generic;
using System.Linq;
using System.Runtime.InteropServices;

namespace ClipboardPanel
{
    public class Paster
    {
        public enum Outcome { Waiting, Pasted, CantPaste }

        private const int FrontMs = 500;  // how long the program gets to come forward
        private const int EnterMs = 1000; // how long to wait for Enter to be let go
        private const int EnterKey = 0x0D, Ctrl = 0x11, V = 0x56;
        private static readonly int[] Shifts = { 0xA0, 0xA1 }, Ctrls = { 0xA2, 0xA3 }, Others = { 0xA4, 0xA5, 0x5B, 0x5C }; // left and right; Alt and Windows

        // The parts that touch Windows. Tests replace them.
        public Func<IntPtr, bool> BringBack = BringBackReally;
        public Func<IntPtr, bool> RunsAsAdministrator = w => { uint id; Native.GetWindowThreadProcessId(w, out id); return IsAbove((int)id); };
        public Func<IntPtr> InFront = Native.GetForegroundWindow;
        public Func<bool> EnterDown = () => ClipboardPanel.Press.IsDown(EnterKey);
        public Action PressCtrlV = PressReally;

        private IntPtr target;
        private DateTime started, asked;
        private bool broughtBack;

        public bool Busy { get; private set; }

        public void Begin(IntPtr window, DateTime now)
        {
            target = window;
            started = now;
            broughtBack = false;
            Busy = true;
        }

        public void Stop() { Busy = false; }

        // Called every few milliseconds. Gives Pasted or CantPaste once, and Waiting before and after that.
        public Outcome Look(DateTime now)
        {
            if (!Busy) return Outcome.Waiting;
            // Enter that's still held down would go on typing new lines in the program.
            if (!broughtBack && EnterDown() && (now - started).TotalMilliseconds < EnterMs) return Outcome.Waiting;
            if (!broughtBack)
            {
                broughtBack = true;
                asked = now;
                if (target == IntPtr.Zero || !BringBack(target)) return End(Outcome.CantPaste);
                if (RunsAsAdministrator(target)) return End(Outcome.CantPaste); // Windows ignores keys sent to it from here
            }
            if (InFront() == target)
            {
                PressCtrlV();
                return End(Outcome.Pasted);
            }
            return (now - asked).TotalMilliseconds < FrontMs ? Outcome.Waiting : End(Outcome.CantPaste);
        }

        private Outcome End(Outcome o)
        {
            Busy = false;
            return o;
        }

        private static bool BringBackReally(IntPtr w)
        {
            return Native.IsWindow(w) && IsWindowVisible(w) && !IsIconic(w) && Native.SetForegroundWindow(w);
        }

        // The keys to send: a key to press, or its negative to let it go. Anything still held would change what Ctrl+V does.
        // Shift goes first, and Alt and Windows after Ctrl is down, because letting those go alone can open a menu.
        public static int[] Keys(Func<int, bool> isDown)
        {
            List<int> keys = new List<int>();
            keys.AddRange(Shifts.Where(isDown).Select(k => -k));
            keys.Add(Ctrl);
            keys.AddRange(Others.Where(isDown).Select(k => -k));
            keys.AddRange(new[] { V, -V, -Ctrl });
            keys.AddRange(Ctrls.Where(isDown).Select(k => -k));
            return keys.ToArray();
        }

        private static void PressReally()
        {
            Input[] all = Keys(ClipboardPanel.Press.IsDown).Select(k =>
            {
                int key = Math.Abs(k);
                bool extended = key == 0xA3 || key == 0xA5 || key == 0x5B || key == 0x5C;
                return new Input { Type = 1, Key = (ushort)key, Scan = (ushort)MapVirtualKey((uint)key, 0), Flags = (k < 0 ? 2u : 0) | (extended ? 1u : 0) };
            }).ToArray();
            SendInput((uint)all.Length, all, Marshal.SizeOf(typeof(Input)));
        }

        // Whether a program has more rights than this one, as when it's run as administrator. If Windows won't say, it has.
        public static bool IsAbove(int process)
        {
            int own, its;
            if (!LevelOf(System.Diagnostics.Process.GetCurrentProcess().Id, out own)) return false;
            return !LevelOf(process, out its) || its > own;
        }

        private static bool LevelOf(int process, out int level)
        {
            level = 0;
            IntPtr handle = OpenProcess(0x1000, false, process), token = IntPtr.Zero, info = IntPtr.Zero; // query limited information
            try
            {
                if (handle == IntPtr.Zero || !OpenProcessToken(handle, 0x8, out token)) return false; // query
                int size;
                GetTokenInformation(token, 25, IntPtr.Zero, 0, out size); // integrity level
                if (size == 0) return false;
                info = Marshal.AllocHGlobal(size);
                if (!GetTokenInformation(token, 25, info, size, out size)) return false;
                IntPtr sid = Marshal.ReadIntPtr(info);
                level = Marshal.ReadInt32(GetSidSubAuthority(sid, Marshal.ReadByte(GetSidSubAuthorityCount(sid)) - 1));
                return true;
            }
            finally
            {
                if (info != IntPtr.Zero) Marshal.FreeHGlobal(info);
                if (token != IntPtr.Zero) CloseHandle(token);
                if (handle != IntPtr.Zero) CloseHandle(handle);
            }
        }

        [StructLayout(LayoutKind.Explicit, Size = 40)] // the 64-bit layout
        private struct Input
        {
            [FieldOffset(0)] public uint Type;
            [FieldOffset(8)] public ushort Key;
            [FieldOffset(10)] public ushort Scan;
            [FieldOffset(12)] public uint Flags;
        }

        [DllImport("user32.dll")] private static extern uint SendInput(uint count, Input[] inputs, int size);
        [DllImport("user32.dll")] private static extern uint MapVirtualKey(uint key, uint kind);
        [DllImport("user32.dll")] private static extern bool IsWindowVisible(IntPtr window);
        [DllImport("user32.dll")] private static extern bool IsIconic(IntPtr window);
        [DllImport("kernel32.dll")] private static extern IntPtr OpenProcess(uint access, bool inherit, int process);
        [DllImport("kernel32.dll")] private static extern bool CloseHandle(IntPtr handle);
        [DllImport("advapi32.dll")] private static extern bool OpenProcessToken(IntPtr process, uint access, out IntPtr token);
        [DllImport("advapi32.dll")] private static extern bool GetTokenInformation(IntPtr token, int kind, IntPtr info, int length, out int needed);
        [DllImport("advapi32.dll")] private static extern IntPtr GetSidSubAuthority(IntPtr sid, int index);
        [DllImport("advapi32.dll")] private static extern IntPtr GetSidSubAuthorityCount(IntPtr sid);
    }
}
