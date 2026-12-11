using System.Numerics;
using Djancoeg.Client.Ui;
using Raylib_cs;
using static Raylib_cs.Raylib;

namespace Djancoeg.Client;

/// <summary>
/// On-screen touch controls for phones and tablets: a floating move stick on the left half, drag-to-look on the
/// right half, and round buttons for the gameplay actions. Fingers are tracked by pointer id, so moving, looking
/// and firing work at the same time. Feeds <see cref="Controls"/> (buttons, pause) and <see cref="Game.Session"/>
/// (move stick, look delta); the menus keep using raylib's touch-as-mouse mapping.
/// </summary>
public static class Touch
{
    private enum Role { None, Stick, Look, Button }

    private struct Finger
    {
        public int Id;
        public Role Role;
        public int Button;
        public Vector2 Start, Last;
        public bool Seen;
    }

    /// <summary>Buttons in draw order. Fire also turns the camera while held (thumb-on-trigger aiming).</summary>
    private static readonly GameAction[] Actions = [GameAction.Fire, GameAction.Jump, GameAction.Crouch, GameAction.Ability, GameAction.NextWeapon, GameAction.Camera, GameAction.Scores, GameAction.Taunt];
    private const int PauseButton = 8;
    private const int ButtonCount = 9;
    private static readonly string[] Labels = ["action.Fire", "action.Jump", "touch.crouch", "action.Ability", "touch.weapon", "touch.camera", "touch.scores", "action.Taunt", "touch.pause"];

    private static readonly Finger[] Fingers = new Finger[10];
    private static readonly bool[] Down = new bool[ButtonCount], WasDown = new bool[ButtonCount];
    private static Vector2 _look;
    private static Vector2 _stickBase, _stickKnob;
    private static bool _stickActive;
    private static bool _crouchToggled;

    /// <summary>True while a match is being played with touch controls (set every frame by the play screen).</summary>
    public static bool Active { get; private set; }

    /// <summary>Touch controls exist on Android unless the player turned them off or a gamepad is connected.</summary>
    public static bool Available(ClientSettings s) => OperatingSystem.IsAndroid() && s.TouchControls && !Controls.PadAvailable;

    /// <summary>Move stick, x = right, y = forward, length 0..1.</summary>
    public static Vector2 Move { get; private set; }

    public static bool PausePressed => Active && Down[PauseButton] && !WasDown[PauseButton];

    public static bool IsDown(GameAction a)
    {
        if (!Active) return false;
        if (a == GameAction.Crouch) return _crouchToggled;
        int i = Array.IndexOf(Actions, a);
        return i >= 0 && Down[i];
    }

    public static bool IsPressed(GameAction a)
    {
        if (!Active) return false;
        int i = Array.IndexOf(Actions, a);
        return i >= 0 && Down[i] && !WasDown[i];
    }

    /// <summary>Look movement in pixels since the last call (x = right, y = down).</summary>
    public static Vector2 ConsumeLook()
    {
        var v = _look;
        _look = Vector2.Zero;
        return v;
    }

    /// <summary>Same unit as the HUD (screen height / 900), times the player's button size.</summary>
    private static float Scale(ClientSettings s) => GetScreenHeight() / 900f * Math.Clamp(s.TouchButtonSize, 0.6f, 1.6f);

    /// <summary>
    /// Centre and radius of each button. The right-hand cluster sits above the ammo plate and weapon strip, the small
    /// buttons go top-left (the kill feed owns the top-right), and the stick hint stays above the health plates.
    /// </summary>
    private static (Vector2 Center, float Radius) ButtonShape(int i, float k, int sw, int sh) => i switch
    {
        0 => (new Vector2(sw - 185 * k, sh - 335 * k), 88 * k),   // fire
        1 => (new Vector2(sw - 450 * k, sh - 165 * k), 62 * k),   // jump
        2 => (new Vector2(sw - 590 * k, sh - 310 * k), 50 * k),   // crouch (toggle)
        3 => (new Vector2(sw - 400 * k, sh - 430 * k), 56 * k),   // ability
        4 => (new Vector2(sw - 115 * k, sh - 520 * k), 50 * k),   // next weapon
        5 => (new Vector2(255 * k, 95 * k), 36 * k),              // camera
        6 => (new Vector2(165 * k, 95 * k), 36 * k),              // scores
        7 => (new Vector2(345 * k, 95 * k), 36 * k),              // taunt
        _ => (new Vector2(75 * k, 95 * k), 36 * k),               // pause
    };

    /// <summary>Samples the touch points; call once per frame before the session reads input.</summary>
    public static void Update(bool active, ClientSettings s)
    {
        Array.Copy(Down, WasDown, ButtonCount);
        Active = active;
        if (!active)
        {
            Array.Clear(Down);
            for (int i = 0; i < Fingers.Length; i++) Fingers[i].Role = Role.None;
            Move = Vector2.Zero;
            _look = Vector2.Zero;
            _stickActive = false;
            return;
        }

        int sw = GetScreenWidth(), sh = GetScreenHeight();
        float k = Scale(s);
        for (int i = 0; i < Fingers.Length; i++) Fingers[i].Seen = false;
        Array.Clear(Down);

        int count = Math.Min(GetTouchPointCount(), Fingers.Length);
        for (int t = 0; t < count; t++)
        {
            int id = GetTouchPointId(t);
            var pos = GetTouchPosition(t);
            int slot = -1, free = -1;
            for (int i = 0; i < Fingers.Length; i++)
            {
                if (Fingers[i].Role != Role.None && Fingers[i].Id == id) { slot = i; break; }
                if (free < 0 && Fingers[i].Role == Role.None) free = i;
            }
            if (slot < 0)
            {
                if (free < 0) continue;
                slot = free;
                Fingers[slot] = new Finger { Id = id, Start = pos, Last = pos, Role = Classify(pos, k, sw, sh, out int button), Button = button };
                if (Fingers[slot].Role == Role.Button && button == 2) _crouchToggled = !_crouchToggled;
                if (Fingers[slot].Role == Role.Stick) { _stickBase = pos; _stickActive = true; }
            }
            ref var f = ref Fingers[slot];
            f.Seen = true;
            var delta = pos - f.Last;
            f.Last = pos;
            switch (f.Role)
            {
                case Role.Look:
                    _look += delta;
                    break;
                case Role.Button:
                    Down[f.Button] = true;
                    if (f.Button == 0) _look += delta;
                    break;
                case Role.Stick:
                    float radius = 100 * k;
                    var off = pos - _stickBase;
                    // Drag past the rim pulls the base along, so the stick never "runs out".
                    if (off.Length() > radius) { _stickBase = pos - Vector2.Normalize(off) * radius; off = pos - _stickBase; }
                    _stickKnob = pos;
                    var v = off / radius;
                    Move = new Vector2(v.X, -v.Y);
                    break;
            }
        }

        bool stickSeen = false;
        for (int i = 0; i < Fingers.Length; i++)
        {
            if (Fingers[i].Role == Role.None) continue;
            if (!Fingers[i].Seen) { Fingers[i].Role = Role.None; continue; }
            if (Fingers[i].Role == Role.Stick) stickSeen = true;
        }
        if (!stickSeen) { Move = Vector2.Zero; _stickActive = false; }
        // Jumping stands back up, so a forgotten crouch toggle never feels like being stuck.
        if (_crouchToggled && Down[1] && !WasDown[1]) _crouchToggled = false;
    }

    private static Role Classify(Vector2 p, float k, int sw, int sh, out int button)
    {
        for (int i = 0; i < ButtonCount; i++)
        {
            var (c, r) = ButtonShape(i, k, sw, sh);
            if (Vector2.Distance(p, c) <= r * 1.18f) { button = i; return Role.Button; }
        }
        button = -1;
        return p.X < sw * 0.4f && p.Y > sh * 0.3f ? Role.Stick : Role.Look;
    }

    /// <summary>Draws the stick and buttons over the HUD.</summary>
    public static void Draw(ClientSettings s, bool down = false)
    {
        if (!Active) return;
        int sw = GetScreenWidth(), sh = GetScreenHeight();
        float k = Scale(s);
        float alpha = Math.Clamp(s.TouchOpacity, 0.15f, 1f);

        // While knocked down only fire (= get back up), scores and pause matter; keep the death banner readable.
        if (!down) DrawStick(k, sh, alpha);
        for (int i = 0; i < ButtonCount; i++)
        {
            if (down && i != 0 && i != 6 && i != 8) continue;
            DrawButton(i, k, sw, sh, alpha);
        }
    }

    private static void DrawStick(float k, int sh, float alpha)
    {
        // Move stick: a faint hint where it usually sits, the real one under the thumb.
        var stickBase = _stickActive ? _stickBase : new Vector2(260 * k, sh - 330 * k);
        var knob = _stickActive ? _stickKnob : stickBase;
        DrawCircleV(stickBase, 100 * k, Theme.Fade(Theme.Aspal, 0.35f * alpha));
        DrawRing(stickBase, 94 * k, 100 * k, 0, 360, 48, Theme.Fade(Theme.Kapur, 0.6f * alpha));
        DrawCircleV(knob, 42 * k, Theme.Fade(Theme.Kuning, (_stickActive ? 0.85f : 0.45f) * alpha));
    }

    private static void DrawButton(int i, float k, int sw, int sh, float alpha)
    {
        var (c, r) = ButtonShape(i, k, sw, sh);
        bool on = Down[i] || (i == 2 && _crouchToggled);
        var fill = i == 0 ? Theme.Cabe : on ? Theme.Kuning : Theme.Aspal;
        DrawCircleV(c + new Vector2(4 * k, 5 * k), r, Theme.Fade(Color.Black, 0.25f * alpha));
        DrawCircleV(c, r, Theme.Fade(fill, (on ? 0.95f : 0.55f) * alpha));
        DrawRing(c, r - 4 * k, r, 0, 360, 40, Theme.Fade(Theme.Kapur, 0.8f * alpha));
        string label = S.T(Labels[i]).ToUpperInvariant();
        float size = (i == 0 ? 24 : r > 45 * k ? 17 : 12) * k;
        var m = Theme.Measure(Theme.BodyBold, label, size);
        if (m.X > r * 1.8f) { size *= r * 1.8f / m.X; m = Theme.Measure(Theme.BodyBold, label, size); }
        Theme.Text(Theme.BodyBold, label, c - m / 2, size, Theme.Fade(on && i != 0 ? Theme.Aspal : Theme.Kapur, alpha));
    }
}
