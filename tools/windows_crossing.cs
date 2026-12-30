using System;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Text;
using System.Runtime.InteropServices;
using System.Text;
using System.Windows.Forms;

// The driver can block Godot's first 3D draw. The existing launcher keeps painting
// independently until that draw completes. No files, global hooks or focus changes.
internal sealed class RiverCrossing : Form
{
    private const string GameTitle = "劫余录";
    private const string Prefix = GameTitle + " · ";
    private static readonly string[] Stages = { "读取行卷", "铺设街巷", "绘制首帧" };
    private readonly Stopwatch clock = new Stopwatch();
    private readonly StringBuilder title = new StringBuilder(96);
    private int stage = -1;
    private string destination = "";
    private Bitmap landscape;
    private bool longWait;
    private IntPtr window;

    [StructLayout(LayoutKind.Sequential)]
    private struct Rect { public int left, top, right, bottom; }

    [StructLayout(LayoutKind.Sequential)]
    private struct GuiState
    {
        public int size, flags;
        public IntPtr active, focus, capture, menu, move, caret;
        public Rect area;
    }

    [DllImport("user32.dll")] private static extern bool GetGUIThreadInfo(int thread, ref GuiState info);
    [DllImport("user32.dll")] private static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] private static extern bool IsWindowVisible(IntPtr hwnd);
    [DllImport("user32.dll")] private static extern bool IsIconic(IntPtr hwnd);
    [DllImport("user32.dll")] private static extern bool GetClientRect(IntPtr hwnd, out Rect rect);
    [DllImport("user32.dll")] private static extern bool ClientToScreen(IntPtr hwnd, ref Point point);
    [DllImport("user32.dll")] private static extern int GetWindowThreadProcessId(IntPtr hwnd, out int id);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern int GetWindowText(IntPtr hwnd, StringBuilder text, int count);

    private delegate bool WindowVisitor(IntPtr handle, IntPtr data);
    [DllImport("user32.dll")] private static extern bool EnumWindows(WindowVisitor visit, IntPtr data);

    // A graphics helper can be the first visible window of the child. It can
    // remain alive without a title for the entire session. Check ownership
    // before reading a caption and never remember that window as the game.
    private bool ReadGameTitle(IntPtr handle, int gameId)
    {
        int owner;
        if (handle == IntPtr.Zero || GetWindowThreadProcessId(handle, out owner) == 0 ||
            owner != gameId || !IsWindowVisible(handle) || !ActiveGame(handle)) return false;
        if (GetWindowText(handle, title, title.Capacity) == 0) return false;
        string value = title.ToString();
        if (value != GameTitle && !value.StartsWith(Prefix, StringComparison.Ordinal)) return false;
        window = handle;
        return true;
    }

    // GetWindowText across processes reads the OS caption even if the game is busy.
    private bool ReadPage(Process game, out string place, out int step)
    {
        place = "";
        step = -1;
        IntPtr front = GetForegroundWindow();
        if (front != IntPtr.Zero)
        {
            if (!ReadGameTitle(front, game.Id)) return false;
        }
        else if (!ReadGameTitle(window, game.Id))
        {
            // A private desktop can lack a foreground window. Only accept the
            // child's active window, including when its main handle changes.
            window = IntPtr.Zero;
            EnumWindows(delegate(IntPtr candidate, IntPtr data)
            {
                return !ReadGameTitle(candidate, game.Id);
            }, IntPtr.Zero);
            if (window == IntPtr.Zero) return false;
        }
        string value = title.ToString();
        if (!value.StartsWith(Prefix, StringComparison.Ordinal)) return false;
        int offset = value.LastIndexOf(" · ", StringComparison.Ordinal);
        if (offset <= Prefix.Length || offset > Prefix.Length + 8) return false;
        string phase = value.Substring(offset + 3);
        step = phase == "布置场景" ? 1 : Array.IndexOf(Stages, phase);
        if (step < 0) return false;
        place = value.Substring(Prefix.Length, offset - Prefix.Length);
        return true;
    }

    private RiverCrossing()
    {
        Text = "劫余录 · 渡口";
        FormBorderStyle = FormBorderStyle.None;
        StartPosition = FormStartPosition.Manual;
        AutoScaleMode = AutoScaleMode.None;
        ShowInTaskbar = false;
        DoubleBuffered = true;
        BackColor = Color.FromArgb(16, 36, 47);
    }

    protected override bool ShowWithoutActivation { get { return true; } }
    protected override CreateParams CreateParams
    {
        get
        {
            CreateParams p = base.CreateParams;
            p.ExStyle |= 0x08000080; // WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW
            return p;
        }
    }

    protected override void WndProc(ref Message m)
    {
        if (m.Msg == 0x21) { m.Result = (IntPtr)4; return; } // WM_MOUSEACTIVATE: ignore repeat clicks
        base.WndProc(ref m);
    }

    private void DropImage()
    {
        if (landscape != null) landscape.Dispose();
        landscape = null;
    }

    protected override void Dispose(bool disposing)
    {
        if (disposing) DropImage();
        base.Dispose(disposing);
    }

    private static bool ActiveGame(IntPtr window)
    {
        var front = GetForegroundWindow();
        if (front != IntPtr.Zero) return front == window;
        // A noninteractive desktop can have an active window but no foreground
        // window. Require the child's own active handle even there.
        int pid;
        int thread = GetWindowThreadProcessId(window, out pid);
        var info = new GuiState { size = Marshal.SizeOf(typeof(GuiState)) };
        return thread != 0 && GetGUIThreadInfo(thread, ref info) && info.active == window;
    }

    private void Follow(Process game, Timer timer)
    {
        string place;
        int step;
        if (!ReadPage(game, out place, out step))
        {
            if (stage >= 0)
            {
                Hide();
                DropImage();
                stage = -1;
                timer.Interval = 85;
            }
            return;
        }
        if (stage < 0)
        {
            clock.Restart();
            timer.Interval = 33;
        }
        bool waiting = step == 2 && clock.Elapsed.TotalSeconds > 4;
        bool change = step != stage || destination != place || waiting != longWait;
        longWait = waiting;
        stage = step;
        destination = place;
        var origin = Point.Empty;
        Rect area;
        if (!ActiveGame(window) || IsIconic(window) || !IsWindowVisible(window) ||
            !GetClientRect(window, out area) || !ClientToScreen(window, ref origin) ||
            area.right < 160 || area.bottom < 90)
        {
            if (Visible) Hide();
            return;
        }
        var target = new Rectangle(origin, new Size(area.right, area.bottom));
        if (Bounds != target)
        {
            if (Size != target.Size) DropImage();
            Bounds = target;
        }
        if (!Visible)
        {
            if (!ActiveGame(window)) return;
            Show();
            change = true;
        }
        if (change) Invalidate();
        else
        {
            // Limit idle repaints to the moving river, birds and active waypoint.
            float scale = Math.Min(ClientSize.Width / 1280f, ClientSize.Height / 720f);
            var center = new PointF(ClientSize.Width / 2f, ClientSize.Height / 2f);
            Invalidate(Rectangle.Ceiling(new RectangleF(center.X - 320 * scale, center.Y - 96 * scale,
                595 * scale, 236 * scale)));
            Invalidate(Rectangle.Ceiling(new RectangleF(center.X + ((step - 1) * 186 - 28) * scale,
                center.Y + 168 * scale, 56 * scale, 56 * scale)));
        }
    }

    internal static void WhileRunning(Process game)
    {
        Application.SetUnhandledExceptionMode(UnhandledExceptionMode.ThrowException);
        using (var page = new RiverCrossing())
        using (var timer = new Timer { Interval = 85 })
        using (var loop = new ApplicationContext())
        {
            timer.Tick += delegate
            {
                try
                {
                    if (game.HasExited) loop.ExitThread();
                    else page.Follow(game, timer);
                }
                catch (Exception) { loop.ExitThread(); } // The caller still waits with every lock held.
            };
            timer.Start();
            Application.Run(loop);
        }
    }

    // Paint distant hills and the ferry landing once per window size. All moving
    // details are timed from a monotonic clock, independent of game frames.
    private static Color Ink(int rgb) { return Color.FromArgb(unchecked((int)0xff000000) | rgb); }

    private static void Space(Graphics g, Size size)
    {
        float scale = Math.Min(size.Width / 1280f, size.Height / 720f);
        g.TranslateTransform(size.Width / 2f, size.Height / 2f);
        g.ScaleTransform(scale, scale);
        g.SmoothingMode = SmoothingMode.AntiAlias;
        g.TextRenderingHint = TextRenderingHint.AntiAliasGridFit;
    }

    private static void Halo(Graphics g, float x, float y, float radius, Color color)
    {
        using (var path = new GraphicsPath())
        {
            path.AddEllipse(x - radius, y - radius, radius * 2, radius * 2);
            using (var fill = new PathGradientBrush(path))
            {
                fill.CenterColor = color;
                fill.SurroundColors = new Color[] { Color.FromArgb(0, color) };
                g.FillPath(fill, path);
            }
        }
    }

    private static void Hills(Graphics g, Random rand, float reach, int layer, Color tint)
    {
        var points = new PointF[(int)Math.Ceiling(reach / 2f) + 3];
        double grain = 0;
        for (int i = 0; i < points.Length - 2; i++)
        {
            float x = 4 * i - reach;
            double side = Math.Min(1, Math.Abs(x + 75 - 46 * layer) / 520);
            grain = grain * .76 + (rand.NextDouble() - .5) * 6;
            double height = 156 + 58 * Math.Sin(x * .011 + layer) + 24 * Math.Cos(x * .026 - layer)
                + 12 * Math.Cos(x * .064 + layer) + grain;
            points[i] = new PointF(x, 33 + 10 * layer - (float)(height * side * (1 - .22 * layer)));
        }
        points[points.Length - 2] = new PointF(reach + 4, 61);
        points[points.Length - 1] = new PointF(-reach, 61);
        using (var wash = new LinearGradientBrush(new Point(0, -215), new Point(0, 63),
            tint, Ink(layer == 0 ? 0x738284 : layer == 1 ? 0x4f686e : 0x203b45)))
            g.FillPolygon(wash, points);
    }

    private static void Pagoda(Graphics g, float x, float y)
    {
        using (var wood = new SolidBrush(Ink(0x203b42)))
        using (var lamp = new SolidBrush(Ink(0xffc280)))
        {
            g.FillRectangle(wood, x - 1, y - 134, 2, 32);
            for (int i = 0; i < 5; i++)
            {
                float top = y - 100 + i * 21, w = 18 + 3.5f * i;
                g.FillRectangle(wood, x - w * .48f, top, w * .96f, 22);
                g.FillPolygon(wood, new PointF[] {
                    new PointF(x - w, top - 2), new PointF(x - w * .57f, top), new PointF(x, top - (i == 0 ? 19 : 11)),
                    new PointF(x + w * .57f, top), new PointF(x + w, top - 2),
                    new PointF(x + w * .72f, top + 4), new PointF(x - w * .72f, top + 4) });
                for (int j = -1; j <= 1; j++) g.FillRectangle(lamp, x + j * w * .29f - 1, top + 6, 2, 5);
            }
        }
    }

    private void PaintShore()
    {
        landscape = new Bitmap(ClientSize.Width, ClientSize.Height);
        using (var g = Graphics.FromImage(landscape))
        {
            Space(g, ClientSize);
            float reach = Math.Max(645, g.VisibleClipBounds.Right + 4);
            g.Clear(Ink(0x0a1e29));
            using (var sky = new LinearGradientBrush(new Point(0, -360), new Point(0, 61), Ink(0x0a1e29), Ink(0xd4ae83)))
            {
                sky.InterpolationColors = new ColorBlend {
                    Colors = new Color[] { Ink(0x0a1e29), Ink(0x244956), Ink(0x718888), Ink(0xd4ae83) },
                    Positions = new float[] { 0, .51f, .8f, 1 } };
                g.FillRectangle(sky, -reach, -360, reach * 2, 421);
            }
            var rand = new Random(5000);
            using (var dust = new SolidBrush(Color.FromArgb(85, 254, 234, 182)))
                for (int i = 0; i < 182; i++) g.FillEllipse(dust, rand.Next(-641, 641), rand.Next(-348, -120), 1.6f, 1.6f);
            Halo(g, 181, -64, 172, Color.FromArgb(112, 255, 204, 131));
            using (var sun = new SolidBrush(Ink(0xffdfa0))) g.FillEllipse(sun, 139, -106, 84, 84);
            Hills(g, rand, reach, 0, Ink(0x426370));
            Hills(g, rand, reach, 1, Ink(0x264956));
            Pagoda(g, 417, -10);
            Hills(g, rand, reach, 2, Ink(0x142f39));
            using (var water = new LinearGradientBrush(new Point(0, 60), new Point(0, 342), Ink(0x507477), Ink(0x0a1e29)))
            {
                water.InterpolationColors = new ColorBlend {
                    Colors = new Color[] { Ink(0x658080), Ink(0x204753), Ink(0x0a1e29) },
                    Positions = new float[] { 0, .29f, 1 } };
                g.FillRectangle(water, -reach, 60, reach * 2, 282);
            }
            using (var mist = new Pen(Color.FromArgb(47, 247, 221, 174), .9f))
                for (int i = 0; i < 330; i++)
                {
                    float x = rand.Next(-720, 641), y = 60 + (float)Math.Pow(rand.NextDouble(), 2) * 91;
                    g.DrawLine(mist, x, y, x + rand.Next(4, 100), y);
                }
        }
    }

    private static void Boat(Graphics g, float t)
    {
        // The ferry drifts upriver. A slow rocking hull and a trembling lantern
        // reflection stay readable even when loading lasts several seconds.
        float x = -113 + 93 * (float)Math.Sin(t * .21 - .85);
        float y = 105 + 1.35f * (float)Math.Sin(t * 2.5);
        var saved = g.Save();
        g.TranslateTransform(x, y);
        using (var shine = new Pen(Color.FromArgb(146, 255, 190, 93), 1.5f))
        using (var line = new Pen(Ink(0x132d36), 2.2f))
        using (var dark = new SolidBrush(Ink(0x112932)))
        using (var red = new SolidBrush(Ink(0xd65a33)))
        using (var flame = new SolidBrush(Ink(0xffd980)))
        {
            for (int i = 0; i < 11; i++)
            {
                float a = 24 + 4 * (float)Math.Sin(t * 4 + i * 2.47);
                g.DrawLine(shine, a, 6 + i * 2.6f, a + 9 - i * .48f, 6 + i * 2.6f);
            }
            g.RotateTransform(1.4f * (float)Math.Sin(t * 2.5 + .7));
            g.FillPolygon(dark, new Point[] { new Point(-66, -13), new Point(-26, -7), new Point(33, -8),
                new Point(72, -18), new Point(51, -1), new Point(-44, 1) });
            g.FillPie(dark, -33, -32, 54, 53, 180, 180);
            g.DrawArc(shine, -11, -30, 29, 49, 192, 155);
            g.DrawLine(line, 27, -9, 27, -45);
            g.DrawLine(line, 19, -44, 36, -44);
            g.DrawLine(line, 34, -43, 34, -35);
            g.FillEllipse(red, 29, -38, 11, 14);
            Halo(g, 34, -31, 26, Color.FromArgb(149, 255, 157, 47));
            g.FillEllipse(flame, 31, -36, 6, 10);
            g.FillEllipse(dark, -47, -38, 8, 10);
            g.FillPolygon(dark, new Point[] { new Point(-53, -34), new Point(-43, -41), new Point(-33, -34) });
            g.FillPolygon(dark, new Point[] { new Point(-46, -30), new Point(-40, -30), new Point(-32, -8), new Point(-51, -8) });
            g.DrawLine(line, -40, -26, -55, -20);
            g.DrawLine(line, -37, -39, -80, 10 + 4 * (float)Math.Sin(t * 2.5));
        }
        g.Restore(saved);
    }

    private static void Lettering(Graphics g, string value, float y, int size, int rgb)
    {
        using (var font = new Font(size > 26 ? "KaiTi" : "Microsoft YaHei", size, FontStyle.Regular, GraphicsUnit.Pixel))
        using (var brush = new SolidBrush(Ink(rgb)))
        using (var format = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center })
            g.DrawString(value, font, brush, new PointF(0, y), format);
    }

    protected override void OnPaint(PaintEventArgs e)
    {
        if (stage < 0 || ClientSize.Width < 1 || ClientSize.Height < 1) return;
        if (landscape == null) PaintShore();
        Graphics g = e.Graphics;
        g.DrawImageUnscaled(landscape, 0, 0);
        Space(g, ClientSize);
        float t = (float)clock.Elapsed.TotalSeconds;
        using (var gold = new Pen(Color.FromArgb(167, 255, 212, 144), 1.5f))
        {
            for (int i = 0; i < 36; i++)
            {
                float x = 181 + 25 * (float)Math.Sin(i * 13.31) + 6 * (float)Math.Cos(i * 2.87 + t * 2.7);
                float y = 61 + i * 1.86f;
                float w = 18 + 15 * (float)Math.Sin(i * 1.49 + t);
                g.DrawLine(gold, x - w, y, x + w, y);
            }
            g.DrawLine(gold, -134, -275, -79, -275);
            g.DrawLine(gold, 79, -275, 134, -275);
        }
        Boat(g, t);
        using (var wing = new Pen(Ink(0x273e46), 1.7f))
            for (int i = 0; i < 3; i++)
            {
                float x = -82 + 70 * (float)Math.Sin(t * .16) - i * 21;
                float y = -62 + (i == 1 ? -11 : i * 3) + 3 * (float)Math.Sin(t * .71);
                float rise = 4 + 3 * (float)Math.Sin(t * 5 + i);
                g.DrawBezier(wing, x - 9, y - rise, x - 4, y - rise, x - 1, y - 2, x, y);
                g.DrawBezier(wing, x, y, x + 2, y - 3, x + 5, y - rise, x + 9, y - rise);
            }
        Lettering(g, "劫  余  录", -275, 21, 0xeac58e);
        Lettering(g, destination, -196, 62, 0xffebc5);
        var state = g.Save();
        for (int i = 0; i < Stages.Length; i++)
        {
            g.TranslateTransform((i - 1) * 186, 0);
            bool current = i == stage;
            using (var dot = new SolidBrush(Ink(i <= stage ? 0xf7ba6b : 0x839599)))
                g.FillPolygon(dot, new Point[] { new Point(-5, 196), new Point(0, 191), new Point(5, 196), new Point(0, 201) });
            if (current) Halo(g, 0, 196, 18 + 5 * (float)Math.Cos(t * 4), Color.FromArgb(153, 255, 166, 77));
            string label = i == 1 && destination != "渡入临川" ? "布置场景" : Stages[i];
            Lettering(g, label, 229, 20, current ? 0xffdfa2 : i < stage ? 0xccd3c8 : 0x9eafb1);
            if (i < Stages.Length - 1)
                using (var route = new Pen(Ink(i < stage ? 0xe5b878 : 0x526970)))
                    g.DrawLine(route, 15, 196, 171, 196);
            g.TranslateTransform((1 - i) * 186, 0);
        }
        g.Restore(state);
        string hint = destination == "渡入临川" ? "从眼下的落脚处算起，去各家铺子的时辰不同。" :
            "在宅院里按空格，可以暂停或继续时辰。";
        if (longWait) hint = "正在为这台电脑准备画面，首次进入会稍久一些。";
        Lettering(g, hint, 296, 17, 0xc1c9c3);
    }
}
