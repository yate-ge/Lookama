using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;
using System.Runtime.InteropServices;
using System.Text.Json;
using System.Diagnostics;

static class Program
{
    [STAThread]
    static void Main(string[] args)
    {
        ApplicationConfiguration.Initialize();
        var parts = string.Join(' ', args).ToLowerInvariant().Split([':', ' '], StringSplitOptions.RemoveEmptyEntries);
        var mode = parts.FirstOrDefault() ?? (Application.ExecutablePath.EndsWith(".scr", StringComparison.OrdinalIgnoreCase) ? "/s" : "");
        if (mode == "/p" && (parts.Length < 2 || !long.TryParse(parts[1], out _))) return;
        if (mode == "/s")
        {
            var windows = Screen.AllScreens.Select(s => new Stage("saver", s)).ToArray();
            foreach (var w in windows) w.Show();
            Application.Run();
            return;
        }
        if (mode == "/p")
        {
            var parent = (nint)long.Parse(parts[1]);
            if (!Native.IsWindow(parent)) return;
            using var child = new Stage("mini", Screen.FromHandle(parent), parent);
            child.FormClosed += (_, _) => Application.ExitThread();
            child.Show();
            Application.Run();
            return;
        }
        using var instance = new Mutex(true, @"Local\Lookama.Main", out bool first);
        using var show = new EventWaitHandle(false, EventResetMode.AutoReset, @"Local\Lookama.Show");
        if (!first) { show.Set(); return; }
        using var main = new Stage("main", Screen.PrimaryScreen!);
        if (mode == "/background") main.Shown += (_, _) => main.Hide();
        var registration = ThreadPool.RegisterWaitForSingleObject(show, (_, _) =>
        {
            if (main.IsHandleCreated) main.BeginInvoke(main.Restore);
        }, null, Timeout.Infinite, false);
        Application.Run(main);
        registration.Unregister(null);
    }
}

sealed class Stage : Form
{
    readonly WebView2 view = new() { Dock = DockStyle.Fill, DefaultBackgroundColor = Color.Black, AllowExternalDrop = false };
    readonly string mode;
    readonly Screen display;
    readonly nint parent;
    readonly Point origin = Cursor.Position;
    readonly System.Windows.Forms.Timer poll = new() { Interval = 60 };
    readonly Camera camera = new();
    NotifyIcon? tray;
    bool quitting, hideOnClose = true, wantsCamera;
    Stage? preview;
    string language = "en";
    const string Host = "lookama.invalid";
    static readonly string Data = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Lookama", "WebView");
    public Stage(string mode, Screen display, nint parent = 0)
    {
        this.mode = mode;
        this.display = display;
        this.parent = parent;
        Text = "Lookama";
        Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath);
        AutoScaleMode = AutoScaleMode.None;
        BackColor = Color.Black;
        Controls.Add(view);
        if (mode == "main")
        {
            StartPosition = FormStartPosition.CenterScreen;
            tray = new NotifyIcon { Icon = Icon, Text = Text, Visible = true };
            tray.MouseClick += (_, e) => { if (e.Button == MouseButtons.Left) Restore(); };
            MenuForLanguage();
        }
        else
        {
            FormBorderStyle = FormBorderStyle.None;
            StartPosition = FormStartPosition.Manual;
            ShowInTaskbar = false;
            if (parent != 0)
            {
                TopLevel = false;
                Native.SetParent(Handle, parent);
                FitParent();
            }
            else
            {
                Bounds = display.Bounds;
                TopMost = true;
            }
        }
        poll.Tick += (_, _) =>
        {
            if (parent != 0)
            {
                if (!Native.IsWindow(parent)) Application.ExitThread();
                else FitParent();
            }
            if (mode == "saver" && Cursor.Position != origin) Application.Exit();
        };
        if (parent != 0 || mode == "saver") poll.Start();
        Deactivate += (_, _) =>
        {
            if (mode == "main" && preview == null && !quitting) Send(new { inactive = true });
            if (mode == "full" && IsHandleCreated && !IsDisposed && !Disposing) BeginInvoke(Close);
        };
        VisibleChanged += (_, _) => RefreshCamera();
        Resize += (_, _) => RefreshCamera();
        Shown += async (_, _) => await LoadStage();
    }
    protected override void OnHandleCreated(EventArgs e)
    {
        base.OnHandleCreated(e);
        if (mode != "main") return;
        Size Dips(int w, int h) => new(w * DeviceDpi / 96, h * DeviceDpi / 96);
        MinimumSize = SizeFromClientSize(Dips(820, 560));
        ClientSize = Dips(1040, 700);
    }
    protected override void OnKeyDown(KeyEventArgs e)
    {
        if (mode == "saver") Application.Exit();
        else if (mode == "full" && e.KeyCode == Keys.Escape) Close();
        else base.OnKeyDown(e);
    }
    void FitParent()
    {
        if (Native.GetClientRect(parent, out var rect)) Bounds = rect;
    }
    static bool StartsAtLogin()
    {
        using var key = Microsoft.Win32.Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Run");
        return key?.GetValue("Lookama") is string;
    }
    void MenuForLanguage()
    {
        if (tray == null) return;
        bool zh = language == "zh-Hans";
        tray.ContextMenuStrip?.Dispose();
        var menu = new ContextMenuStrip();
        menu.Items.Add("Lookama", null, (_, _) => Restore());
        menu.Items.Add(zh ? "全屏预览" : "Full Screen Preview", null, (_, _) => Preview(Screen.FromControl(this)));
        menu.Items.Add(zh ? "设置…" : "Settings…", null, (_, _) => { Restore(); Send(new { settings = true }); });
        menu.Items.Add(new ToolStripSeparator());
        menu.Items.Add(zh ? "退出 Lookama" : "Quit Lookama", null, (_, _) => { quitting = true; Close(); });
        tray.ContextMenuStrip = menu;
    }
    public void Restore()
    {
        if (IsDisposed) return;
        Show();
        if (WindowState == FormWindowState.Minimized) WindowState = FormWindowState.Normal;
        Activate();
    }
    void Preview(Screen screen)
    {
        if (preview != null) { preview.Activate(); return; }
        preview = new Stage("full", screen);
        RefreshCamera();
        preview.FormClosed += (_, _) => { preview = null; RefreshCamera(); };
        preview.Show();
    }
    void RefreshCamera() => camera.Enable(wantsCamera && Visible && WindowState != FormWindowState.Minimized && preview == null && !IsDisposed, Send);
    void Send(object data)
    {
        if (!IsDisposed && view.CoreWebView2 != null) view.CoreWebView2.PostWebMessageAsJson(JsonSerializer.Serialize(data));
    }
    async Task LoadStage()
    {
        try
        {
            var env = await CoreWebView2Environment.CreateAsync(null, Data);
            if (IsDisposed) return;
            await view.EnsureCoreWebView2Async(env);
            if (IsDisposed) return;
            var core = view.CoreWebView2;
            core.SetVirtualHostNameToFolderMapping(Host, Path.Combine(AppContext.BaseDirectory, "dist"), CoreWebView2HostResourceAccessKind.Deny);
            core.Settings.AreDefaultContextMenusEnabled = false;
            core.Settings.AreDevToolsEnabled = false;
            core.Settings.IsZoomControlEnabled = false;
            core.Settings.AreBrowserAcceleratorKeysEnabled = false;
            core.Settings.IsStatusBarEnabled = false;
            core.Settings.IsPinchZoomEnabled = false;
            core.NewWindowRequested += (_, e) => e.Handled = true;
            core.PermissionRequested += (_, e) => e.State = CoreWebView2PermissionState.Deny;
            core.NavigationStarting += (_, e) => e.Cancel = !e.Uri.StartsWith($"https://{Host}/", StringComparison.Ordinal);
            core.WebMessageReceived += (_, e) =>
            {
                if (!e.Source.StartsWith($"https://{Host}/", StringComparison.Ordinal)) return;
                var msg = e.TryGetWebMessageAsString();
                if (msg == "exit" && mode == "saver") BeginInvoke(() => Application.Exit());
                if (msg == "exit" && mode == "full") BeginInvoke(Close);
                if (msg.StartsWith("camera:") && mode != "mini") { wantsCamera = msg == "camera:on"; RefreshCamera(); }
                if (mode != "main") return;
                if (msg.StartsWith("preview:")) Preview(Screen.AllScreens.FirstOrDefault(s => s.DeviceName == msg[8..]) ?? Screen.FromControl(this));
                if (msg.StartsWith("language:") && language != msg[9..]) { language = msg[9..]; MenuForLanguage(); }
                if (msg.StartsWith("hide:")) hideOnClose = msg == "hide:true";
                if (msg == "startup:on" || msg == "startup:off")
                {
                    try
                    {
                        using var key = Microsoft.Win32.Registry.CurrentUser.CreateSubKey(@"Software\Microsoft\Windows\CurrentVersion\Run");
                        if (msg == "startup:on") key.SetValue("Lookama", $"\"{Path.Combine(AppContext.BaseDirectory, "Lookama.exe")}\" /background");
                        else key.DeleteValue("Lookama", false);
                    }
                    catch (Exception ex) { MessageBox.Show(ex.Message, Text); }
                    Send(new { startup = StartsAtLogin() });
                }
                if (msg == "install")
                {
                    var file = Path.Combine(AppContext.BaseDirectory, "Lookama.scr");
                    if (File.Exists(file)) Process.Start(new ProcessStartInfo(Path.Combine(Environment.SystemDirectory, "rundll32.exe"))
                    { ArgumentList = { "desk.cpl,InstallScreenSaver", file } });
                }
                if (msg == "saver") Process.Start(new ProcessStartInfo(Path.Combine(Environment.SystemDirectory, "control.exe"), "desk.cpl,,1") { UseShellExecute = true });
                if (msg == "quit") { quitting = true; BeginInvoke(Close); }
            };
            view.KeyDown += (_, e) =>
            {
                if (mode == "saver" || mode == "full" && e.KeyCode == Keys.Escape)
                {
                    e.Handled = true;
                    BeginInvoke(() => { if (mode == "saver") Application.Exit(); else Close(); });
                }
            };
            var config = new { mode, version = Application.ProductVersion.Split('+')[0], startup = StartsAtLogin(), display = display.DeviceName, screens = Screen.AllScreens.Select(s => new { id = s.DeviceName, w = s.Bounds.Width, h = s.Bounds.Height }) };
            core.Navigate($"https://{Host}/index.html?config={Uri.EscapeDataString(JsonSerializer.Serialize(config))}");
        }
        catch (Exception ex)
        {
            if (IsDisposed) return;
            if (mode == "main") MessageBox.Show(ex.Message, Text);
            quitting = true;
            Close();
        }
    }
    protected override void OnFormClosing(FormClosingEventArgs e)
    {
        if (mode == "main" && !quitting && hideOnClose && e.CloseReason == CloseReason.UserClosing)
        {
            e.Cancel = true;
            Hide();
            return;
        }
        base.OnFormClosing(e);
    }
    protected override void OnFormClosed(FormClosedEventArgs e)
    {
        poll.Dispose();
        wantsCamera = false;
        RefreshCamera();
        preview?.Close();
        tray?.ContextMenuStrip?.Dispose();
        tray?.Dispose();
        base.OnFormClosed(e);
        if (mode == "saver" && Application.OpenForms.Count == 0) Application.ExitThread();
    }
}
static class Native
{
    [DllImport("user32.dll")] public static extern nint SetParent(nint child, nint parent);
    [DllImport("user32.dll")] public static extern bool IsWindow(nint hwnd);
    [DllImport("user32.dll")] public static extern bool GetClientRect(nint hwnd, out Rectangle rect);
}
