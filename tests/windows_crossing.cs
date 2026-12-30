// Compile together with tools/windows_crossing.cs using .NET Framework csc.
// A private desktop keeps the helper, game and ferry off the user's desktop.
using System;
using System.ComponentModel;
using System.Diagnostics;
using System.Drawing;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;

internal static class CrossingTest
{
    [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern IntPtr CreateDesktop(string name, IntPtr device, IntPtr mode,
        uint flags, uint access, IntPtr security);
    [DllImport("user32.dll", SetLastError = true)] private static extern bool SetThreadDesktop(IntPtr desktop);
    [DllImport("user32.dll")] private static extern bool CloseDesktop(IntPtr desktop);
    [DllImport("user32.dll")] private static extern IntPtr GetActiveWindow();

    private static void Check(bool value, string reason)
    {
        if (!value) throw new Exception(reason);
    }

    private static void Exercise()
    {
        using (var game = Process.GetCurrentProcess())
        using (var helper = new Form())
        using (var child = new Form())
        using (var page = (Form)Activator.CreateInstance(typeof(RiverCrossing), true))
        using (var timer = new System.Windows.Forms.Timer())
        {
            var follow = typeof(RiverCrossing).GetMethod("Follow", BindingFlags.NonPublic | BindingFlags.Instance);
            Action tick = delegate
            {
                Application.DoEvents();
                follow.Invoke(page, new object[] { game, timer });
                Application.DoEvents();
            };
            // At startup only the untitled helper exists. It stays alive when the game appears.
            helper.Show();
            helper.Activate();
            tick();
            Check(!page.Visible, "The helper requested a loading screen");
            child.Text = "劫余录 · 渡入临川 · 读取行卷";
            child.ClientSize = new Size(640, 360);
            child.Show();
            child.Activate();
            tick();
            Check(page.Visible, "Cached the helper instead of the game");
            Check(page.Bounds == child.RectangleToScreen(child.ClientRectangle), "Wrong client bounds");
            Check(GetActiveWindow() == child.Handle, "The ferry took focus");

            helper.Activate();
            tick();
            Check(!page.Visible && GetActiveWindow() == helper.Handle, "Covered another window");
            child.Activate();
            child.Text = "劫余录 · 渡入临川 · 铺设街巷";
            tick();
            Check(page.Visible, "Did not resume after switching back");
            child.WindowState = FormWindowState.Minimized;
            tick();
            Check(!page.Visible, "Covered the minimized game");
            child.WindowState = FormWindowState.Normal;
            child.Activate();
            child.Text = "劫余录 · 渡入临川 · 绘制首帧";
            tick();
            Check(page.Visible, "Did not resume after restore");
            child.Text = "劫余录";
            tick();
            Check(!page.Visible, "Did not return control at the end of loading");
        }
    }

    private static int Main()
    {
        // Read, create windows and menus, enumerate and write. No desktop switching.
        IntPtr desktop = CreateDesktop("LedgerFixture_" + Guid.NewGuid().ToString("N"),
            IntPtr.Zero, IntPtr.Zero, 0, 0x00c7, IntPtr.Zero);
        if (desktop == IntPtr.Zero) throw new Win32Exception();
        Exception failure = null;
        try
        {
            var worker = new Thread(delegate()
            {
                try
                {
                    if (!SetThreadDesktop(desktop)) throw new Win32Exception();
                    Exercise();
                }
                catch (Exception problem) { failure = problem; }
            });
            // Starting in STA would create an OLE window before SetThreadDesktop.
            worker.Start();
            worker.Join();
        }
        finally { CloseDesktop(desktop); }
        if (failure != null)
        {
            Console.Error.WriteLine(failure);
            return 1;
        }
        Console.WriteLine("Crossing helper, active window, minimize and handoff PASS");
        return 0;
    }
}
