using System;
using System.ComponentModel;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;

// Build-time only. Copy the exporter's actual Windows artwork, version and manifest
// into the .res input understood by the Windows Framework C# compiler.
public static class LedgerLauncherResources
{
    private delegate bool NameCallback(IntPtr module, IntPtr type, IntPtr name, IntPtr param);
    private delegate bool LanguageCallback(IntPtr module, IntPtr type, IntPtr name, ushort language, IntPtr param);

    [DllImport("kernel32", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern IntPtr LoadLibraryEx(string file, IntPtr reserved, uint flags);
    [DllImport("kernel32")] private static extern bool FreeLibrary(IntPtr module);
    [DllImport("kernel32", EntryPoint = "EnumResourceNamesW", SetLastError = true)]
    private static extern bool EnumNames(IntPtr module, IntPtr type, NameCallback callback, IntPtr param);
    [DllImport("kernel32", EntryPoint = "EnumResourceLanguagesW", SetLastError = true)]
    private static extern bool EnumLanguages(IntPtr module, IntPtr type, IntPtr name, LanguageCallback callback, IntPtr param);
    [DllImport("kernel32", EntryPoint = "FindResourceExW", SetLastError = true)]
    private static extern IntPtr FindResource(IntPtr module, IntPtr type, IntPtr name, ushort language);
    [DllImport("kernel32", SetLastError = true)] private static extern uint SizeofResource(IntPtr module, IntPtr info);
    [DllImport("kernel32", SetLastError = true)] private static extern IntPtr LoadResource(IntPtr module, IntPtr info);
    [DllImport("kernel32")] private static extern IntPtr LockResource(IntPtr resource);

    private static void WriteId(BinaryWriter writer, IntPtr id)
    {
        if ((ulong)id.ToInt64() <= UInt16.MaxValue)
        {
            writer.Write(UInt16.MaxValue);
            writer.Write((ushort)id.ToInt64());
        }
        else
        {
            writer.Write(Encoding.Unicode.GetBytes(Marshal.PtrToStringUni(id) + "\0"));
        }
    }

    private static void Align(BinaryWriter writer)
    {
        while (writer.BaseStream.Position % 4 != 0) writer.Write((byte)0);
    }

    private static void WriteEntry(BinaryWriter writer, IntPtr type, IntPtr name, ushort language, byte[] data)
    {
        long start = writer.BaseStream.Position;
        writer.Write(data.Length);
        writer.Write(0); // Header length includes the variable-length name.
        WriteId(writer, type);
        WriteId(writer, name);
        Align(writer);
        writer.Write(0);
        writer.Write((ushort)0);
        writer.Write(language);
        writer.Write(0);
        writer.Write(0);
        long end = writer.BaseStream.Position;
        writer.BaseStream.Position = start + 4;
        writer.Write((int)(end - start));
        writer.BaseStream.Position = end;
        writer.Write(data);
        Align(writer);
    }

    public static void Export(string executable, string output)
    {
        IntPtr module = LoadLibraryEx(executable, IntPtr.Zero, 2); // LOAD_LIBRARY_AS_DATAFILE
        if (module == IntPtr.Zero) throw new Win32Exception();
        try
        {
            using (var writer = new BinaryWriter(File.Create(output)))
            {
                WriteEntry(writer, IntPtr.Zero, IntPtr.Zero, 0, new byte[0]);
                foreach (int id in new int[] { 3, 14, 16, 24 }) // RT_ICON, GROUP_ICON, VERSION, MANIFEST
                {
                    Exception failure = null;
                    bool found = EnumNames(module, new IntPtr(id), delegate(IntPtr handle, IntPtr type, IntPtr name, IntPtr unused)
                    {
                        bool ok = EnumLanguages(handle, type, name, delegate(IntPtr m, IntPtr t, IntPtr n, ushort lang, IntPtr p)
                        {
                            try
                            {
                                IntPtr info = FindResource(m, t, n, lang);
                                IntPtr bytes = LockResource(LoadResource(m, info));
                                if (info == IntPtr.Zero || bytes == IntPtr.Zero) throw new Win32Exception();
                                var data = new byte[SizeofResource(m, info)];
                                Marshal.Copy(bytes, data, 0, data.Length);
                                WriteEntry(writer, t, n, lang, data);
                                return true;
                            }
                            catch (Exception error) { failure = error; return false; }
                        }, IntPtr.Zero);
                        if (!ok && failure == null) failure = new Win32Exception();
                        return ok;
                    }, IntPtr.Zero);
                    if (failure != null) throw failure;
                    // Some exporters have no application manifest or icon.
                    if (!found && (id == 16 || Marshal.GetLastWin32Error() != 1813))
                        throw new Win32Exception();
                }
            }
        }
        finally { FreeLibrary(module); }
    }
}
