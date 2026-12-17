using Microsoft.Win32;
using System.Diagnostics;
using System.Runtime.InteropServices;
using Windows.Devices.Display;

sealed partial class Stage
{
    const int WM_NCCALCSIZE = 0x83, WM_NCLBUTTONDOWN = 0xA1, WM_SYSCOMMAND = 0x112, WM_HOTKEY = 0x312;
    const int WM_DISPLAYCHANGE = 0x7E, SC_SCREENSAVE = 0xF140;
    int shortcutId;
    string shortcut = "";
    bool maximized;
    Stage? popup;
    Point anchor;
    long dismissed;
    static readonly string Module = Path.Combine(AppContext.BaseDirectory, "Lookama.scr");
    static readonly string StartupPath = Path.Combine(AppContext.BaseDirectory, "Lookama.exe");
    readonly double textScale = new Windows.UI.ViewManagement.UISettings().TextScaleFactor;
    int Pixels(int points) => (int)Math.Round(points * (DeviceDpi / 96.0) * textScale);

    protected override void WndProc(ref Message m)
    {
        if (m.Msg == WM_DISPLAYCHANGE && mode is "main" or "tray")
            BeginInvoke(DisplaysChanged);
        if (mode == "main")
        {
            if (m.Msg == WM_NCCALCSIZE)
            {
                if (Native.IsZoomed(m.HWnd) && m.LParam != 0)
                {
                    var r = Marshal.PtrToStructure<Native.Rect>(m.LParam);
                    var work = Screen.FromRectangle(Rectangle.FromLTRB(r.Left, r.Top, r.Right, r.Bottom)).WorkingArea;
                    Marshal.StructureToPtr(new Native.Rect(work.Left, work.Top, work.Right, work.Bottom), m.LParam, false);
                }
                m.Result = 0;
                return;
            }
            if (m.Msg == WM_HOTKEY && m.WParam == shortcutId)
            {
                LaunchSaver();
                return;
            }
        }
        base.WndProc(ref m);
    }

    async void DisplaysChanged()
    {
        if (IsDisposed || Disposing || view.CoreWebView2 == null) return;
        var screens = await Task.WhenAll(Screen.AllScreens.Select(Describe));
        if (IsDisposed || Disposing) return;
        if (mode == "main") FitWindow(false);
        else FitTray();
        Send(new { screens });
    }

    protected override void OnHandleCreated(EventArgs e)
    {
        base.OnHandleCreated(e);
        if (mode is not ("main" or "tray")) return;
        var preference = 2;
        Native.DwmSetWindowAttribute(Handle, 33, ref preference, sizeof(int));
        if (mode == "main") FitWindow(true);
    }

    void FitWindow(bool initial)
    {
        var area = Screen.FromHandle(Handle).WorkingArea;
        Size Fit(int w, int h) => new(Math.Min(Pixels(w), area.Width), Math.Min(Pixels(h), area.Height));
        MinimumSize = Fit(820, 560);
        if (initial) Size = Fit(1040, 700);
    }

    void WindowCommand(string msg)
    {
        if (msg == "window:minimize") WindowState = FormWindowState.Minimized;
        if (msg == "window:close") Close();
        if (msg == "window:zoom") WindowState = WindowState == FormWindowState.Maximized ? FormWindowState.Normal : FormWindowState.Maximized;
        if (!msg.StartsWith("resize:") || WindowState != FormWindowState.Normal) return;
        var hit = msg[7..] switch
        {
            "w" => 10, "e" => 11, "n" => 12, "nw" => 13,
            "ne" => 14, "s" => 15, "sw" => 16, "se" => 17, _ => 0
        };
        if (hit == 0 || (MouseButtons & MouseButtons.Left) == 0) return;
        Native.ReleaseCapture();
        Point p = Cursor.Position;
        Native.PostMessage(Handle, WM_NCLBUTTONDOWN, hit, (p.Y << 16) | (p.X & 0xffff));
    }

    void TogglePanel()
    {
        if (popup?.Visible == true) { popup.Hide(); return; }
        if (Environment.TickCount64 - dismissed < 220) return;
        if (popup == null || popup.IsDisposed)
        {
            popup = new Stage("tray", Screen.FromPoint(Cursor.Position)) { controller = this };
            popup.Deactivate += (_, _) => { dismissed = Environment.TickCount64; popup?.Hide(); };
        }
        popup.anchor = Cursor.Position;
        popup.FitTray();
        popup.Show();
        popup.Activate();
        popup.SystemStatus();
    }

    int panelHeight = 400;
    void FitTray()
    {
        var area = Screen.FromPoint(anchor).WorkingArea;
        int w = Math.Min(area.Width, Pixels(292)), h = Math.Min(area.Height, Pixels(panelHeight));
        var x = Math.Clamp(anchor.X - w / 2, area.Left, area.Right - w);
        var y = Math.Clamp(anchor.Y < area.Top + h ? anchor.Y + 10 : anchor.Y - h - 10, area.Top, area.Bottom - h);
        Bounds = new Rectangle(x, y, w, h);
    }

    void FromTray(string msg)
    {
        if (msg.StartsWith("height:") && int.TryParse(msg[7..], out int h))
        {
            panelHeight = Math.Clamp(h, 140, 600);
            FitTray();
            return;
        }
        if (controller == null || msg is not ("restore" or "settings" or "setup" or "launch" or "confirm")) return;
        Hide();
        if (msg == "launch") { controller.LaunchSaver(); return; }
        controller.Restore();
        if (msg == "confirm") controller.Send(new { confirm = true });
        if (msg is "settings" or "setup") controller.Send(new { settings = true, setup = msg == "setup" });
    }

    static bool TryRegister(nint window, int id, string value)
    {
        var parts = value.Split('+');
        if (parts.Length > 4 || !Enum.TryParse<Keys>(parts[^1], out var key)) return false;
        if (key is not (>= Keys.A and <= Keys.Z or >= Keys.D0 and <= Keys.D9 or >= Keys.F1 and <= Keys.F24))
        {
            if (parts[^1].Length != 1 || !char.IsAsciiDigit(parts[^1][0])) return false;
            key = Keys.D0 + (parts[^1][0] - '0');
        }
        uint mods = 0;
        foreach (var mod in parts[..^1]) mods |= mod switch { "Ctrl" => 2u, "Alt" => 1u, "Shift" => 4u, _ => 0u };
        if (mods == 0 && key is not (>= Keys.F1 and <= Keys.F24)) return false;
        return Native.RegisterHotKey(window, id, mods | 0x4000, (uint)key);
    }

    void SetShortcut(string value)
    {
        if (value == shortcut) return;
        int next = shortcutId == 1 ? 2 : 1;
        if (value.Length > 0 && !TryRegister(Handle, next, value))
        {
            Send(new { shortcut, error = true });
            return;
        }
        if (shortcutId != 0) Native.UnregisterHotKey(Handle, shortcutId);
        shortcut = value;
        shortcutId = value.Length > 0 ? next : 0;
        Send(new { shortcut, error = false });
    }

    static string SaverSelection()
    {
        using var key = Registry.CurrentUser.OpenSubKey(@"Control Panel\Desktop");
        return (key?.GetValue("SCRNSAVE.EXE") as string ?? "").Trim('"');
    }

    static bool Selected() => string.Equals(SaverSelection(), Module, StringComparison.OrdinalIgnoreCase);
    static int SystemSetting(uint action)
    {
        return Native.SystemParametersInfo(action, 0, out int value, 0) ? value : -1;
    }

    static int DisplayTimeout()
    {
        if (Native.PowerGetActiveScheme(0, out var ptr) != 0) return -1;
        try
        {
            var video = new Guid("7516b95f-f776-4464-8c53-06167f40cc99");
            var timeout = new Guid("3c0bc021-c8a8-4e07-a973-6b14cbcb2b7e");
            int seconds;
            var result = SystemInformation.PowerStatus.PowerLineStatus == PowerLineStatus.Offline
                ? Native.PowerReadDCValueIndex(0, ptr, ref video, ref timeout, out seconds)
                : Native.PowerReadACValueIndex(0, ptr, ref video, ref timeout, out seconds);
            return result == 0 ? seconds : -1;
        }
        finally { Native.LocalFree(ptr); }
    }

    static object DesktopStatus()
    {
        bool available = File.Exists(Module), chosen = available && Selected();
        return new
        {
            startup = StartsAtLogin(), available, chosen,
            secure = SystemSetting(0x0076) == 1,
            idle = SystemSetting(0x0010) == 0 ? 0 : SystemSetting(0x000E),
            off = DisplayTimeout()
        };
    }

    void SystemStatus()
    {
        if (mode is "main" or "tray" && view.CoreWebView2 != null) Send(new { system = DesktopStatus() });
    }

    void LaunchSaver()
    {
        if (File.Exists(Module) && Selected()) Native.PostMessage(Handle, WM_SYSCOMMAND, SC_SCREENSAVE, 0);
        else { Restore(); SystemStatus(); Send(new { settings = true, setup = true }); }
    }

    void DesktopCommand(string msg)
    {
        if (msg.StartsWith("window:") || msg.StartsWith("resize:")) { WindowCommand(msg); return; }
        if (msg.StartsWith("shortcut:")) { SetShortcut(msg[9..]); return; }
        if (msg == "launch") { LaunchSaver(); return; }
        if (msg is "startup:on" or "startup:off")
        {
            using var key = Registry.CurrentUser.CreateSubKey(@"Software\Microsoft\Windows\CurrentVersion\Run");
            if (msg == "startup:on") key.SetValue("Lookama", $"\"{StartupPath}\" /background");
            else key.DeleteValue("Lookama", false);
            SystemStatus();
        }
        if (msg == "install" && File.Exists(Module))
            Process.Start(new ProcessStartInfo(Module) { UseShellExecute = true, Verb = "install" });
        if (msg == "saver") Process.Start(new ProcessStartInfo(Path.Combine(Environment.SystemDirectory, "control.exe"), "desk.cpl,,1") { UseShellExecute = true });
        var destination = msg switch
        {
            "power" => "ms-settings:powersleep",
            "privacy" => "ms-settings:privacy-webcam",
            "releases" => "https://github.com/yate-ge/Lookama/releases",
            _ => null
        };
        if (destination != null) Process.Start(new ProcessStartInfo(destination) { UseShellExecute = true });
    }

    static async Task<object> Describe(Screen s)
    {
        string name = "";
        try
        {
            var data = new Native.Device { size = Marshal.SizeOf<Native.Device>() };
            if (Native.EnumDisplayDevices(s.DeviceName, 0, ref data, 1) && !string.IsNullOrEmpty(data.id))
            {
                var monitor = await DisplayMonitor.FromInterfaceIdAsync(data.id);
                name = monitor?.DisplayName ?? "";
            }
        }
        catch (Exception) { }
        return new { id = s.DeviceName, name, w = s.Bounds.Width, h = s.Bounds.Height };
    }
}

static partial class Native
{
    [StructLayout(LayoutKind.Sequential)]
    public readonly record struct Rect(int Left, int Top, int Right, int Bottom);
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public struct Device
    {
        public int size;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string name;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string description;
        public int flags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string id;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string key;
    }
    [DllImport("user32.dll")] public static extern bool IsZoomed(nint hwnd);
    [DllImport("user32.dll")] public static extern bool ReleaseCapture();
    [DllImport("user32.dll")] public static extern bool PostMessage(nint hwnd, int msg, nint w, nint l);
    [DllImport("user32.dll")] public static extern bool RegisterHotKey(nint hwnd, int id, uint modifiers, uint key);
    [DllImport("user32.dll")] public static extern bool UnregisterHotKey(nint hwnd, int id);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern bool SystemParametersInfo(uint action, uint ui, out int value, uint flags);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern bool EnumDisplayDevices(string device, uint index, ref Device data, uint flags);
    [DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(nint hwnd, int attr, ref int value, int size);
    [DllImport("powrprof.dll")] public static extern uint PowerGetActiveScheme(nint key, out nint ptr);
    [DllImport("powrprof.dll")] public static extern uint PowerReadACValueIndex(nint key, nint ptr, ref Guid group, ref Guid setting, out int value);
    [DllImport("powrprof.dll")] public static extern uint PowerReadDCValueIndex(nint key, nint ptr, ref Guid group, ref Guid setting, out int value);
    [DllImport("kernel32.dll")] public static extern nint LocalFree(nint ptr);
}
