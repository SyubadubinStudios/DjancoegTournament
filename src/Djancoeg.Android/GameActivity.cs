using System.IO.Compression;
using System.Runtime.InteropServices;
using Android.App;
using Android.Content.PM;
using Android.Net.Wifi;
using Android.OS;
using Android.Text;
using Android.Views;
using Android.Views.InputMethods;
using Android.Widget;
using Djancoeg.Client;
using Djancoeg.Client.Ui;
using Djancoeg.Modding;

namespace Djancoeg.Android;

/// <summary>
/// Hosts the game. Android's <see cref="NativeActivity"/> loads libraylib.so, whose android_main() runs on the
/// native-app-glue thread and calls main() (installer/android/djancoeg_android.c), which forwards to <see cref="GameMain"/>.
/// From there the desktop <see cref="App"/> runs unchanged: same screens, same in-process server, same netcode.
/// Dibuat oleh Ariana Mischa Fadhila dari Syubadubin Studios.
/// </summary>
[Activity(
    Name = "com.syubadubin.djancoegtournament.GameActivity",
    Label = "Djancoeg Tournament",
    MainLauncher = true,
    Exported = true,
    Icon = "@mipmap/ic_launcher",
    RoundIcon = "@mipmap/ic_launcher_round",
    Theme = "@android:style/Theme.Black.NoTitleBar.Fullscreen",
    ScreenOrientation = ScreenOrientation.SensorLandscape,
    LaunchMode = LaunchMode.SingleTask,
    ResizeableActivity = false,
    ConfigurationChanges = ConfigChanges.Orientation | ConfigChanges.ScreenSize | ConfigChanges.ScreenLayout | ConfigChanges.SmallestScreenSize
        | ConfigChanges.Keyboard | ConfigChanges.KeyboardHidden | ConfigChanges.Navigation | ConfigChanges.UiMode | ConfigChanges.Density)]
[MetaData("android.app.lib_name", Value = "raylib")]
public sealed class GameActivity : NativeActivity
{
    private const string Tag = "Djancoeg";

    [DllImport("raylib")]
    private static extern unsafe void djancoeg_set_main(delegate* unmanaged<int> entry);

    private static GameActivity? _current;
    private static string _dataDir = "";
    private static long _dataStamp;
    private static AppOptions _options = new();
    private WifiManager.MulticastLock? _multicast;

    protected override unsafe void OnCreate(Bundle? savedInstanceState)
    {
        _current = this;
        _dataDir = Path.Combine(FilesDir!.AbsolutePath, "game");
        _dataStamp = PackageManager!.GetPackageInfo(PackageName!, 0)!.LastUpdateTime;
        Window!.AddFlags(WindowManagerFlags.KeepScreenOn | WindowManagerFlags.Fullscreen);
        if (Build.VERSION.SdkInt >= BuildVersionCodes.P)
            Window.Attributes!.LayoutInDisplayCutoutMode = LayoutInDisplayCutoutMode.ShortEdges;
        HideSystemBars();

        // LAN discovery: many Wi-Fi drivers drop broadcast packets unless a multicast lock is held.
        if (GetSystemService(WifiService) is WifiManager wifi)
        {
            _multicast = wifi.CreateMulticastLock("djancoeg-lan");
            _multicast.SetReferenceCounted(false);
            _multicast.Acquire();
        }

        _options = OptionsFromIntent(Intent);
        djancoeg_set_main(&GameMain);
        base.OnCreate(savedInstanceState);
    }

    public override void OnWindowFocusChanged(bool hasFocus)
    {
        base.OnWindowFocusChanged(hasFocus);
        if (hasFocus) HideSystemBars();
    }

    protected override void OnDestroy()
    {
        _multicast?.Release();
        base.OnDestroy();
        // The game loop has ended (Quit, or the system finished the activity): don't leave a half-alive runtime behind.
        if (IsFinishing) Process.KillProcess(Process.MyPid());
    }

    private void HideSystemBars()
    {
        if (Build.VERSION.SdkInt >= BuildVersionCodes.R && Window?.InsetsController is { } c)
        {
            c.Hide(WindowInsets.Type.SystemBars());
            c.SystemBarsBehavior = (int)WindowInsetsControllerBehavior.ShowTransientBarsBySwipe;
        }
        else if (Window?.DecorView is { } decor)
        {
#pragma warning disable CA1422, CS0618 // pre-Android 11 immersive mode
            decor.SystemUiVisibility = (StatusBarVisibility)(SystemUiFlags.ImmersiveSticky | SystemUiFlags.Fullscreen | SystemUiFlags.HideNavigation
                | SystemUiFlags.LayoutStable | SystemUiFlags.LayoutHideNavigation | SystemUiFlags.LayoutFullscreen);
#pragma warning restore CA1422, CS0618
        }
    }

    /// <summary>Runs on raylib's glue thread; returning ends the activity.</summary>
    [UnmanagedCallersOnly]
    private static int GameMain()
    {
        try
        {
            EnsureGameData();
            ModLoader.BaseDirectory = _dataDir;
            Gui.TextPrompt = PromptText;
            using var app = new App(_options);
            app.Run();
        }
        catch (Exception e)
        {
            global::Android.Util.Log.Error(Tag, e.ToString());
        }
        return 0;
    }

    /// <summary>
    /// Same switches as the desktop command line, as intent extras (used by installer/android/capture-screens.ps1 for
    /// store screenshots): adb shell am start -n com.syubadubin.djancoegtournament/.GameActivity --es shot game --es out /sdcard/...png
    /// </summary>
    private static AppOptions OptionsFromIntent(global::Android.Content.Intent? intent)
    {
        var o = new AppOptions();
        if (intent?.Extras is not { } x) return o;
        string? Get(string k) => x.GetString(k) is { Length: > 0 } v ? v : null;
        o = o with { Shot = Get("shot"), ShotOut = Get("out"), Arena = Get("arena"), Language = Get("lang"), Mode = Get("mode"), Connect = Get("connect") };
        if (Get("delay") is { } d && float.TryParse(d, System.Globalization.NumberStyles.Float, System.Globalization.CultureInfo.InvariantCulture, out float s)) o = o with { ShotDelay = s };
        return o;
    }

    /// <summary>Unpacks gamedata.zip (assets + bundled mods) once per installed version.</summary>
    private static void EnsureGameData()
    {
        var stampFile = Path.Combine(_dataDir, ".stamp");
        string stamp = _dataStamp.ToString(System.Globalization.CultureInfo.InvariantCulture);
        if (File.Exists(stampFile) && File.ReadAllText(stampFile) == stamp) return;

        var started = DateTime.UtcNow;
        if (Directory.Exists(_dataDir)) Directory.Delete(_dataDir, recursive: true);
        Directory.CreateDirectory(_dataDir);
        var tmp = Path.Combine(_dataDir, "gamedata.zip");
        using (var src = global::Android.App.Application.Context.Assets!.Open("gamedata.zip"))
        using (var dst = File.Create(tmp))
            src.CopyTo(dst, 1 << 20);
        ZipFile.ExtractToDirectory(tmp, _dataDir, overwriteFiles: true);
        File.Delete(tmp);
        // Marks the data as an installed build: player mods live in app data, seeded from the bundled ones.
        File.WriteAllText(Path.Combine(_dataDir, "installed.marker"), "android");
        File.WriteAllText(stampFile, stamp);
        global::Android.Util.Log.Info(Tag, $"Game data unpacked in {(DateTime.UtcNow - started).TotalSeconds:0.0}s");
    }

    /// <summary>Text fields on a touch screen: a native dialog with the system keyboard.</summary>
    private static void PromptText(string label, string value, int maxLength, Action<string> done)
    {
        var activity = _current;
        if (activity is null) return;
        activity.RunOnUiThread(() =>
        {
            var input = new EditText(activity) { Text = value };
            input.SetSingleLine(true);
            input.InputType = InputTypes.ClassText | InputTypes.TextFlagNoSuggestions;
            input.SetFilters([new InputFilterLengthFilter(maxLength)]);
            input.ImeOptions = ImeAction.Done;
            input.SetSelection(input.Text?.Length ?? 0);
            var dialog = new AlertDialog.Builder(activity)
                .SetTitle(label)!
                .SetView(input)!
                .SetPositiveButton(S.T("text.ok"), (_, _) => done(input.Text ?? ""))!
                .SetNegativeButton(S.T("text.cancel"), (_, _) => { })!
                .Create()!;
            // Enter / "Done" on the keyboard submits, like pressing OK.
            input.EditorAction += (_, e) =>
            {
                if (e.ActionId is ImeAction.Done or ImeAction.Unspecified)
                {
                    done(input.Text ?? "");
                    dialog.Dismiss();
                    e.Handled = true;
                }
            };
            dialog.Window?.SetSoftInputMode(SoftInput.StateAlwaysVisible | SoftInput.AdjustResize);
            dialog.Show();
            // Focus the field so StateAlwaysVisible opens the keyboard straight away.
            input.RequestFocus();
        });
    }
}
