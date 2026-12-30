using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Security.Cryptography;
using System.Text;
using System.Windows.Forms;

internal static class LedgerLauncher
{
    // Release-player options from the pinned Godot template. Account for option
    // operands so a bare project, scene, script or UID cannot become the entry point.
    private static readonly HashSet<string> Switches = new HashSet<string> {
        "-h", "--help", "--version", "-v", "--verbose", "--quiet", "--no-header", "--quit",
        "--headless", "-f", "--fullscreen", "-m", "--maximized", "-w", "--windowed",
        "-t", "--always-on-top", "--single-window", "--single-threaded-scene", "--print-fps",
        "--gpu-profile", "--gpu-validation", "--extra-gpu-memory-tracking", "--accurate-breadcrumbs",
        "--disable-vsync", "--disable-render-loop", "--disable-crash-handler"
    };
    private static readonly HashSet<string> ValueOptions = new HashSet<string> {
        "--quit-after", "-l", "--language", "--render-thread", "--audio-driver", "--display-driver",
        "--audio-output-latency", "--rendering-method", "--rendering-driver", "--gpu-index",
        "--text-driver", "--tablet-driver", "--log-file", "--write-movie", "--resolution", "--position",
        "--screen", "--xr-mode", "--wid", "--accessibility", "--accessibility-driver", "--max-fps",
        "--frame-delay", "--time-scale", "--fixed-fps", "--delta-smoothing"
    };

    private static void CheckArguments(string[] args)
    {
        for (int i = 0; i < args.Length; i++)
        {
            string arg = args[i];
            if (arg == "--" || arg == "++") return; // Remaining arguments belong to the game.
            if (Switches.Contains(arg)) continue;
            if (ValueOptions.Contains(arg) && i + 1 < args.Length)
            {
                string value = args[++i];
                if (value.Length > 0 && value != "++" &&
                    (value[0] != '-' || (value.Length > 1 && Char.IsDigit(value[1])))) continue;
            }
            throw new ArgumentException("此启动参数不适用于发行包。请移除额外参数后再启动游戏。");
        }
    }

    // Windows CreateProcess takes one string. Escape embedded quotes and trailing
    // backslashes so the game's argv matches the player's original arguments.
    private static string Quote(string arg)
    {
        var result = new StringBuilder("\"");
        int slashes = 0;
        foreach (char c in arg)
        {
            if (c == '\\') { slashes++; continue; }
            if (c == '"') result.Append('\\', slashes + 1);
            result.Append('\\', slashes).Append(c);
            slashes = 0;
        }
        return result.Append('\\', slashes * 2).Append('"').ToString();
    }

    private static void CheckDirectory(string directory, Dictionary<string, string> expected,
                                       HashSet<string> folders, List<FileStream> locks)
    {
        if ((File.GetAttributes(directory) & FileAttributes.ReparsePoint) != 0)
            throw new InvalidDataException("运行目录已更改。");
        foreach (string path in Directory.EnumerateFileSystemEntries(directory))
        {
            FileAttributes attributes = File.GetAttributes(path);
            if ((attributes & FileAttributes.ReparsePoint) != 0)
                throw new InvalidDataException("运行文件已被重定向。");
            if ((attributes & FileAttributes.Directory) != 0)
            {
                if (!folders.Contains(path)) throw new InvalidDataException("运行目录中有未识别的文件夹。");
                CheckDirectory(path, expected, folders, locks);
                continue;
            }
            string digest;
            if (!expected.TryGetValue(path, out digest))
                throw new InvalidDataException("运行目录中有未识别的文件。");
            var stream = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.Read,
                                        65536, FileOptions.SequentialScan);
            locks.Add(stream); // Keep write/delete sharing disabled until the game exits.
            using (var sha = SHA256.Create())
            {
                string actual = BitConverter.ToString(sha.ComputeHash(stream)).Replace("-", "");
                if (!String.Equals(actual, digest, StringComparison.OrdinalIgnoreCase))
                    throw new InvalidDataException("运行文件校验失败。");
            }
            expected.Remove(path);
        }
    }

    // Some GPU drivers resolve a missing ProgramData as a path relative to
    // the engine binary. Keep their fallback in this player's local cache.
    private static void SetMissingDriverPaths(ProcessStartInfo start)
    {
        string common = start.EnvironmentVariables["ProgramData"];
        string allUsers = start.EnvironmentVariables["ALLUSERSPROFILE"];
        if (!String.IsNullOrWhiteSpace(common) && !String.IsNullOrWhiteSpace(allUsers)) return;
        string fallback = !String.IsNullOrWhiteSpace(common) ? common : allUsers;
        if (String.IsNullOrWhiteSpace(fallback))
        {
            string local = Environment.GetEnvironmentVariable("LOCALAPPDATA");
            if (String.IsNullOrEmpty(local) || !Path.IsPathRooted(local))
                local = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
            if (String.IsNullOrEmpty(local)) throw new IOException("无法找到玩家本地缓存目录。");
            fallback = Directory.CreateDirectory(Path.Combine(local, "劫余录", "驱动缓存")).FullName;
        }
        if (String.IsNullOrWhiteSpace(common)) start.EnvironmentVariables["ProgramData"] = fallback;
        if (String.IsNullOrWhiteSpace(allUsers)) start.EnvironmentVariables["ALLUSERSPROFILE"] = fallback;
    }

    private static int Run(string[] args)
    {
        CheckArguments(args);
        var assembly = Assembly.GetExecutingAssembly();
        string root = Path.GetDirectoryName(assembly.Location);
        string runtime = Path.Combine(root, "runtime");
        if (File.Exists(Path.Combine(root, "override.cfg")))
            throw new InvalidDataException("发现外部游戏配置。");
        var expected = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        var folders = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        string executable;
        // This inventory is a compiler resource in the launcher, never a sidecar.
        using (var inventory = new StreamReader(assembly.GetManifestResourceStream("ledger.runtime"), Encoding.UTF8))
        {
            executable = Path.Combine(runtime, inventory.ReadLine());
            string entry;
            while ((entry = inventory.ReadLine()) != null)
            {
                string path = Path.Combine(runtime, entry.Substring(65).Replace('/', '\\'));
                expected.Add(path, entry.Substring(0, 64));
                for (string folder = Path.GetDirectoryName(path); folder != runtime; folder = Path.GetDirectoryName(folder))
                    folders.Add(folder);
            }
        }
        var locks = new List<FileStream>();
        try
        {
            CheckDirectory(runtime, expected, folders, locks);
            if (expected.Count != 0) throw new InvalidDataException("缺少运行文件。");
            var start = new ProcessStartInfo(executable, String.Join(" ", args.Select(Quote)));
            start.UseShellExecute = false;
            start.WorkingDirectory = runtime;
            SetMissingDriverPaths(start);
            using (Process game = Process.Start(start))
            {
                if (!args.Contains("--headless") && Environment.UserInteractive)
                {
                    // A deferred paint or a missing desktop must not interrupt the game,
                    // change its exit code or release the integrity locks early.
                    try { RiverCrossing.WhileRunning(game); }
                    catch (Exception ex) { Console.Error.WriteLine("加载画面不可用：" + ex.Message); }
                }
                game.WaitForExit();
                return game.ExitCode;
            }
        }
        finally { foreach (var stream in locks) stream.Dispose(); }
    }

    [STAThread]
    private static int Main(string[] args)
    {
        try { return Run(args); }
        catch (Exception error)
        {
            string message = error is ArgumentException ? error.Message :
                "游戏文件校验或启动失败。请从原下载渠道重新解压完整游戏包。\n" + error.Message;
            Console.Error.WriteLine(message);
            if (Environment.UserInteractive && !args.Contains("--headless"))
                MessageBox.Show(message, "劫余录", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 65;
        }
    }
}
