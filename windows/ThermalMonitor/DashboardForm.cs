using System.ComponentModel;
using System.Drawing.Drawing2D;
using System.Globalization;
using System.Runtime.InteropServices;
using Microsoft.Win32;

namespace ThermalMonitor;

internal sealed class DashboardForm : Form
{
    private const int DashboardWidth = 386;
    private const int DashboardHeight = 662;
    private const float DialRadius = 102;
    private const float DialStart = 8;
    private const float DialSweep = -196;

    private static readonly Rectangle HeatCard = new(16, 65, 354, 321);
    private static readonly Rectangle MemoryCard = new(16, 398, 354, 112);
    private static readonly Rectangle ActivityCard = new(16, 522, 354, 92);
    private static readonly Rectangle AdviceCard = new(32, 311, 322, 59);
    private static readonly Rectangle MemoryTrack = new(32, 488, 322, 7);
    private static readonly PointF DialCenter = new(193, 239);

    private static readonly ThermalLevel[] Levels =
        [ThermalLevel.Nominal, ThermalLevel.Fair, ThermalLevel.Serious, ThermalLevel.Critical];
    private static readonly float[] Boundaries =
        [10, (float)MetricsRules.FairBoundary, (float)MetricsRules.SeriousBoundary, (float)MetricsRules.CriticalBoundary, 130];
    private static readonly string[] BandNames = ["ירוק", "צהוב", "כתום", "אדום"];

    private readonly List<(Control Control, Rectangle Bounds, float FontSize, FontStyle Weight)> elements = [];
    private readonly List<Font> fonts = [];
    private readonly ToolTip hints = new();
    private readonly System.Windows.Forms.Timer animation = new() { Interval = 16 };
    private readonly bool? darkOverride;
    private readonly bool dismissOnDeactivate;
    private readonly Label heatHeading;
    private readonly Label medianTemperature;
    private readonly Label medianUnit;
    private readonly Label currentTemperature;
    private readonly ChipButton thermalBadge;
    private readonly Label nextBand;
    private readonly Label adviceTitle;
    private readonly Label adviceBody;
    private readonly Label memoryPercent;
    private readonly Label memoryCapacity;
    private readonly Label[] activityText;
    private readonly Label[] activityIcons;
    private readonly ChipButton[] levelButtons;

    private DashboardPalette palette = new(false);
    private MetricsSnapshot? snapshot;
    private ThermalLevel? previewLevel;
    private float scale = 1;
    private Point? anchor;
    private long animationStart;
    private float? fromTemperature;
    private float? temperaturePosition;
    private float? fromMemory;
    private float? memoryPosition;
    private int? nextBandIndex;
    private bool recentlyCooled;

    public DashboardForm(Action openSettings, Action quit, bool? darkOverride = null, bool dismissOnDeactivate = true)
    {
        this.darkOverride = darkOverride;
        this.dismissOnDeactivate = dismissOnDeactivate && darkOverride is null;
        Name = "thermalDashboard";
        AccessibleName = "מצב המחשב";
        Text = "מצב המחשב";
        FormBorderStyle = FormBorderStyle.None;
        StartPosition = FormStartPosition.Manual;
        AutoScaleMode = AutoScaleMode.None;
        TopMost = true;
        ShowInTaskbar = false;
        DoubleBuffered = true;

        LabelAt("dashboardHeading", "מצב המחשב", new(83, 17, 282, 35), 25, FontStyle.Bold);
        var settings = ButtonAt("openSettings", "⚙", "הגדרות", new(19, 17, 36, 34), 19);
        settings.Click += (_, _) => openSettings();
        hints.SetToolTip(settings, "הגדרות (Ctrl+,)");
        heatHeading = LabelAt("heatHeading", "חום המחשב", new(42, 79, 292, 22), 14, FontStyle.Bold, muted: true);

        medianTemperature = LabelAt("cpuTemperature", "—", new(172, 160, 80, 42), 37, FontStyle.Bold, ContentAlignment.MiddleCenter);
        medianTemperature.AccessibleName = "חציון טמפרטורה";
        medianUnit = LabelAt("medianUnit", "°C", new(252, 178, 23, 24), 14, FontStyle.Bold, ContentAlignment.MiddleLeft, muted: true);
        medianUnit.Visible = false;
        LabelAt("medianCaption", "חציון", new(179, 202, 78, 17), 11, align: ContentAlignment.MiddleCenter, muted: true);
        currentTemperature = LabelAt("currentCPUTemperature", "—", new(111, 171, 61, 27), 18, FontStyle.Bold, ContentAlignment.MiddleCenter);
        currentTemperature.AccessibleName = "טמפרטורה עכשיו";
        LabelAt("currentCaption", "עכשיו", new(116, 198, 57, 17), 11, align: ContentAlignment.MiddleCenter, muted: true);
        thermalBadge = ButtonAt("thermalState", "לא זמין", "הערכת מצב החום", new(127, 220, 132, 20), 11);
        thermalBadge.TabStop = false;
        thermalBadge.HitTarget = false;
        thermalBadge.Cursor = Cursors.Default;
        thermalBadge.AccessibleRole = AccessibleRole.StaticText;
        hints.SetToolTip(thermalBadge, "הערכה לפי חיישן המעבד או דיווח על האטה עקב חום");
        nextBand = LabelAt("temperatureColorDistance", "", new(85, 241, 208, 18), 11, FontStyle.Bold, ContentAlignment.MiddleCenter, muted: true);

        levelButtons = Levels.Select((level, index) =>
        {
            var button = ButtonAt($"thermalAdvice.{level}", LevelTitle(level), $"המלצה למצב {LevelTitle(level)}",
                new(32 + (Levels.Length - 1 - index) * 82, 270, 76, 33), 11);
            button.HasIndicator = true;
            button.Click += (_, _) =>
            {
                previewLevel = previewLevel == level || snapshot?.ThermalLevel == level ? null : level;
                UpdateAdvice();
            };
            hints.SetToolTip(button, $"המלצה למצב {LevelTitle(level)}");
            return button;
        }).ToArray();

        adviceTitle = LabelAt("adviceHeading", "", new(52, 316, 272, 18), 11, FontStyle.Bold);
        adviceBody = LabelAt("currentThermalAdvice", "", new(42, 332, 282, 29), 12,
            align: ContentAlignment.TopRight);
        adviceBody.AutoEllipsis = false;

        LabelAt("memoryHeading", "שימוש בזיכרון", new(42, 410, 292, 20), 14, FontStyle.Bold, muted: true);
        memoryPercent = LabelAt("memoryUsedPercent", "לא זמין", new(214, 432, 140, 45), 30, FontStyle.Bold);
        memoryPercent.AccessibleName = "אחוז זיכרון בשימוש";
        memoryCapacity = LabelAt("memoryUsedCapacity", "", new(32, 447, 183, 26), 12,
            align: ContentAlignment.MiddleLeft, muted: true);
        memoryCapacity.AccessibleName = "זיכרון בשימוש מתוך הקיבולת";

        LabelAt("activityHeading", "מה קורה עכשיו", new(42, 535, 292, 19), 13, FontStyle.Bold, muted: true);
        activityText =
        [
            LabelAt("liveActivity", "", new(37, 554, 293, 23), 13),
            LabelAt("liveActivity2", "", new(37, 577, 293, 23), 13),
        ];
        activityIcons =
        [
            LabelAt("activityIcon", "", new(335, 554, 20, 23), 13, FontStyle.Bold, ContentAlignment.MiddleCenter),
            LabelAt("activityIcon2", "", new(335, 577, 20, 23), 13, FontStyle.Bold, ContentAlignment.MiddleCenter),
        ];

        var exit = ButtonAt("quitMonitor", "יציאה", "יציאה", new(17, 626, 54, 21), 11);
        exit.Plain = true;
        exit.Click += (_, _) => quit();
        settings.TabIndex = 0;
        for (int index = 0; index < levelButtons.Length; index++)
            levelButtons[index].TabIndex = index + 1;
        exit.TabIndex = levelButtons.Length + 1;

        animation.Tick += (_, _) => Animate();
        ApplyScale(DeviceDpi / 96f);
        ApplyPalette();
    }

    public void ShowAt(Point position)
    {
        anchor = position;
        var screen = Screen.FromPoint(position).WorkingArea;
        // Moving first lets WinForms establish the destination monitor's DPI.
        Location = position;
        ApplyScale(DeviceDpi / 96f);
        PlaceNearAnchor(screen, position);
        ApplyPalette();
        Show();
        PlaceNearAnchor(screen, position);
        Activate();
    }

    private void PlaceNearAnchor(Rectangle workArea, Point position)
    {
        var horizontal = position.X - Width + 20;
        var vertical = position.Y >= workArea.Top + workArea.Height / 2
            ? Math.Min(position.Y - Height - 8, workArea.Bottom - Height - 8)
            : Math.Max(position.Y + 8, workArea.Top + 8);
        Location = new Point(
            Math.Clamp(horizontal, workArea.Left, Math.Max(workArea.Left, workArea.Right - Width)),
            Math.Clamp(vertical, workArea.Top, Math.Max(workArea.Top, workArea.Bottom - Height)));
    }

    protected override void OnDpiChanged(DpiChangedEventArgs e)
    {
        e.Cancel = true;
        base.OnDpiChanged(e);
        ApplyScale(e.DeviceDpiNew / 96f);
        if (anchor is { } position) PlaceNearAnchor(Screen.FromPoint(position).WorkingArea, position);
    }

    protected override void OnVisibleChanged(EventArgs e)
    {
        base.OnVisibleChanged(e);
        if (Visible) return;
        animation.Stop();
        previewLevel = null;
        snapshot = null;
        temperaturePosition = memoryPosition = null;
        recentlyCooled = false;
        if (!Disposing && !IsDisposed && medianTemperature is not null) RefreshReadingLabels();
    }

    protected override void OnDeactivate(EventArgs e)
    {
        base.OnDeactivate(e);
        if (Visible && dismissOnDeactivate) Hide();
    }

    protected override bool ProcessCmdKey(ref Message msg, Keys keyData)
    {
        if (keyData == Keys.Escape)
        {
            Hide();
            return true;
        }

        if (keyData == (Keys.Control | Keys.Oemcomma))
        {
            ((Button)Controls["openSettings"]!).PerformClick();
            return true;
        }

        return base.ProcessCmdKey(ref msg, keyData);
    }

    public void UpdateReading(MetricsSnapshot reading, bool recentlyCooled = false)
    {
        if (snapshot?.ThermalLevel != reading.ThermalLevel) previewLevel = null;
        snapshot = reading;
        this.recentlyCooled = recentlyCooled;
        RefreshReadingLabels();

        var targetTemperature = TargetTemperature;
        var targetMemory = TargetMemory;
        if (!Visible || !AnimationsEnabled() ||
            (targetTemperature == temperaturePosition && targetMemory == memoryPosition))
        {
            animation.Stop();
            temperaturePosition = targetTemperature;
            memoryPosition = targetMemory;
            Invalidate();
            return;
        }

        fromTemperature = temperaturePosition ?? targetTemperature;
        fromMemory = memoryPosition ?? targetMemory;
        animationStart = Environment.TickCount64;
        animation.Start();
    }

    private float? TargetTemperature => snapshot?.MedianCpuCelsius is { } median
        ? TemperatureFraction(median)
        : null;

    private float? TargetMemory => snapshot?.Memory is { } memory
        ? (float)Math.Clamp(memory.Fraction, 0, 1)
        : null;

    private void Animate()
    {
        var progress = Math.Min(1, (Environment.TickCount64 - animationStart) / 420f);
        var blend = progress * progress * (3 - 2 * progress);
        temperaturePosition = Transition(fromTemperature, TargetTemperature, blend);
        memoryPosition = Transition(fromMemory, TargetMemory, blend);
        Invalidate(new Rectangle(0, 0, Width, Px(510)));
        if (progress == 1) animation.Stop();
    }

    private static float? Transition(float? from, float? to, float progress) =>
        from is { } start && to is { } end ? start + (end - start) * progress : to;

    private static bool AnimationsEnabled()
    {
        const uint getClientAreaAnimation = 0x1042;
        return SystemParametersInfo(getClientAreaAnimation, 0, out bool enabled, 0) && enabled;
    }

    [DllImport("user32.dll", EntryPoint = "SystemParametersInfoW", ExactSpelling = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool SystemParametersInfo(uint action, uint parameter,
        [MarshalAs(UnmanagedType.Bool)] out bool value, uint flags);

    private void RefreshReadingLabels()
    {
        var level = snapshot?.ThermalLevel ?? ThermalLevel.Unknown;
        var median = snapshot?.MedianCpuCelsius;
        var instant = snapshot?.CpuCelsius;
        heatHeading.Text = snapshot?.TemperatureSource is { } source ? $"חום המחשב · {source}" : "חום המחשב";
        medianTemperature.Text = median is { } value ? Celsius(value) : "—";
        medianTemperature.Font = FontFor(medianTemperature.Text.Length switch { >= 5 => 26, 4 => 31, _ => 37 }, FontStyle.Bold);
        medianUnit.Visible = median is not null;
        currentTemperature.Text = instant is { } current ? $"{Celsius(current)}°C" : "—";
        currentTemperature.Font = FontFor(currentTemperature.Text.Length >= 6 ? 15 : 18, FontStyle.Bold);
        medianTemperature.AccessibleDescription = median is null ? "לא זמין" : $"{medianTemperature.Text} מעלות צלזיוס";
        currentTemperature.AccessibleDescription = instant is null ? "לא זמין" : $"{Celsius(instant.Value)} מעלות צלזיוס";
        hints.SetToolTip(medianTemperature, snapshot?.TemperatureSource ?? "חציון חמש הדגימות האחרונות");
        hints.SetToolTip(currentTemperature, snapshot?.TemperatureSource ?? "הדגימה האחרונה");

        thermalBadge.Text = level == ThermalLevel.Unknown ? LevelTitle(level) : $"{LevelTitle(level)} · הערכה";
        thermalBadge.AccessibleDescription = thermalBadge.Text;
        thermalBadge.Accent = palette.Thermal(level);
        thermalBadge.IsSelected = true;
        thermalBadge.Invalidate();

        nextBandIndex = null;
        nextBand.Text = string.Empty;
        if (median is { } temperature)
        {
            int next = Array.FindIndex(Boundaries, 1, 3, bound => temperature < bound);
            if (next >= 1)
            {
                nextBandIndex = next;
                var difference = Boundaries[next] - TruncatedCelsius(temperature);
                nextBand.Text = $"עוד {Number(difference)}° ל{BandNames[next]} בסולם";
            }
            else
            {
                nextBand.Text = "אזור אדום בסולם";
            }
        }

        if (snapshot?.Memory is { } memory)
        {
            const double bytesPerGiB = 1_073_741_824;
            memoryPercent.Font = FontFor(32, FontStyle.Bold);
            memoryPercent.Text = $"{memory.Fraction:P0}";
            memoryCapacity.Text = $"\u200E{Number(memory.UsedBytes / bytesPerGiB, "0.0")}\u200E מתוך \u200E{Number(memory.TotalBytes / bytesPerGiB)} GB\u200E";
        }
        else
        {
            memoryPercent.Font = FontFor(23, FontStyle.Bold);
            memoryPercent.Text = "לא זמין";
            memoryCapacity.Text = string.Empty;
        }

        UpdateAdvice();
        UpdateActivity();
    }

    private void UpdateAdvice()
    {
        var actual = snapshot?.ThermalLevel ?? ThermalLevel.Unknown;
        var level = previewLevel ?? actual;
        adviceTitle.Text = previewLevel.HasValue ? $"המלצה · {LevelTitle(level)}" : "המלצה לפי מצב החום";
        adviceTitle.ForeColor = palette.Thermal(level);
        adviceBody.Text = level switch
        {
            ThermalLevel.Nominal => "אפשר להמשיך לעבוד כרגיל.",
            ThermalLevel.Fair => "אם אפשר, הפחיתו עומס מעבד כדי למנוע התחממות נוספת.",
            ThermalLevel.Serious => "דחו משימות כבדות והפחיתו עומס על המעבד והגרפיקה.",
            ThermalLevel.Critical => "עצרו עכשיו משימות לא חיוניות ותנו למחשב להתקרר.",
            _ => "מצב החום אינו זמין כרגע.",
        };

        for (int index = 0; index < Levels.Length; index++)
        {
            var button = levelButtons[index];
            button.Accent = palette.Thermal(Levels[index]);
            button.IsSelected = Levels[index] == level;
            button.IsCurrent = Levels[index] == actual;
            button.Invalidate();
        }

        Invalidate(RectAt(AdviceCard));
    }

    private void UpdateActivity()
    {
        var actual = snapshot?.ThermalLevel ?? ThermalLevel.Unknown;
        var pressure = snapshot?.MemoryPressure ?? MemoryPressureLevel.Unknown;
        var items = new List<(string Text, string Icon, Color Color)>(4);

        if (snapshot?.ThermalChange > 0)
            items.Add(($"מצב החום עלה לדרגה ״{LevelTitle(actual)}״", "↗", palette.Thermal(ThermalLevel.Fair)));
        else if (snapshot?.ThermalChange < 0 || recentlyCooled)
            items.Add(($"מצב החום ירד לדרגה ״{LevelTitle(actual)}״", "↘", palette.Thermal(ThermalLevel.Nominal)));

        if (pressure == MemoryPressureLevel.Critical)
            items.Add(("לחץ זיכרון קריטי · כדאי לסגור יישומים כבדים", "!", palette.Thermal(ThermalLevel.Critical)));
        else if (pressure == MemoryPressureLevel.Warning)
            items.Add(("לחץ זיכרון מוגבר", "!", palette.Thermal(ThermalLevel.Fair)));

        if (snapshot?.HighProcessorLoad is { } load)
            items.Add(($"עומס מעבד גבוה · \u200E{load:P0}\u200E מהקיבולת הכוללת", "◈", palette.Thermal(ThermalLevel.Fair)));

        if (snapshot?.MemoryChangeGiB is { } change)
        {
            var direction = change > 0 ? "עלה" : "ירד";
            var amount = Number(Math.Abs(change), "0.0");
            items.Add(($"השימוש ב־RAM {direction} ב־\u200E{amount} GB\u200E לאחרונה", change > 0 ? "↗" : "↘", palette.MemoryText));
        }

        if (items.Count == 0)
            items.Add(actual == ThermalLevel.Unknown || pressure == MemoryPressureLevel.Unknown
                ? ("נתוני העומס זמינים חלקית", "ⓘ", palette.Muted)
                : ("לחץ הזיכרון תקין כרגע", "✓", palette.Thermal(ThermalLevel.Nominal)));

        for (int index = 0; index < activityText.Length; index++)
        {
            bool hasItem = index < items.Count;
            activityText[index].Text = hasItem ? items[index].Text : string.Empty;
            activityIcons[index].Text = hasItem ? items[index].Icon : string.Empty;
            activityIcons[index].ForeColor = hasItem ? items[index].Color : palette.Muted;
        }
    }

    private void ApplyPalette()
    {
        palette = new DashboardPalette(darkOverride ?? WindowsUsesDarkTheme());
        BackColor = palette.SurfaceTop;

        foreach (var (control, _, _, _) in elements)
        {
            control.ForeColor = control.Tag is true ? palette.Muted : palette.Ink;
            if (control is ChipButton button) button.Palette = palette;
        }

        memoryPercent.ForeColor = palette.MemoryText;
        RefreshReadingLabels();
        Invalidate();
    }

    private static bool WindowsUsesDarkTheme()
    {
        using var themes = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize");
        return themes?.GetValue("AppsUseLightTheme") is int lightTheme && lightTheme == 0;
    }

    private void ApplyScale(float requested)
    {
        var screen = anchor.HasValue ? Screen.FromPoint(anchor.Value) : Screen.FromControl(this);
        scale = Math.Min(requested, Math.Min((screen.WorkingArea.Width - 8f) / DashboardWidth,
            (screen.WorkingArea.Height - 8f) / DashboardHeight));
        scale = Math.Max(0.25f, scale);
        SuspendLayout();
        // WinForms can keep the previous Font instance when a replacement compares equal.
        // Cache each DPI/font combination until the children have been disposed.
        ClientSize = new Size(Px(DashboardWidth), Px(DashboardHeight));
        foreach (var (control, bounds, size, weight) in elements)
        {
            control.Bounds = RectAt(bounds);
            control.Font = FontFor(size, weight);
        }
        if (medianTemperature is not null) RefreshReadingLabels();

        using var regionPath = Rounded(new RectangleF(0, 0, Width, Height), Px(17));
        Region = new Region(regionPath);
        ResumeLayout(false);
        Invalidate();
    }

    private Font FontFor(float size, FontStyle weight)
    {
        var pixels = size * scale;
        var font = fonts.Find(x => Math.Abs(x.Size - pixels) < 0.01f && x.Style == weight);
        if (font is not null) return font;
        font = new Font("Segoe UI", pixels, weight, GraphicsUnit.Pixel);
        fonts.Add(font);
        return font;
    }

    private Label LabelAt(string name, string text, Rectangle bounds, float size, FontStyle weight = FontStyle.Regular,
        ContentAlignment align = ContentAlignment.MiddleRight, bool muted = false)
    {
        var label = new Label
        {
            Name = name,
            Text = text,
            // With RightToLeft enabled WinForms mirrors ContentAlignment.
            TextAlign = align switch
            {
                ContentAlignment.MiddleRight => ContentAlignment.MiddleLeft,
                ContentAlignment.TopRight => ContentAlignment.TopLeft,
                _ => align,
            },
            BackColor = Color.Transparent,
            AutoEllipsis = true,
            UseMnemonic = false,
            UseCompatibleTextRendering = true,
            RightToLeft = align is ContentAlignment.MiddleRight or ContentAlignment.TopRight
                ? RightToLeft.Yes
                : RightToLeft.No,
            Tag = muted,
            AccessibleRole = AccessibleRole.StaticText,
        };
        elements.Add((label, bounds, size, weight));
        Controls.Add(label);
        return label;
    }

    private ChipButton ButtonAt(string name, string text, string accessibleName, Rectangle bounds, float size)
    {
        var button = new ChipButton
        {
            Name = name,
            Text = text,
            AccessibleName = accessibleName,
            BackColor = Color.Transparent,
        };
        elements.Add((button, bounds, size, FontStyle.Bold));
        Controls.Add(button);
        return button;
    }

    protected override void OnPaintBackground(PaintEventArgs e) { }

    protected override void OnPaint(PaintEventArgs e)
    {
        base.OnPaint(e);
        var state = e.Graphics.Save();
        e.Graphics.SmoothingMode = SmoothingMode.AntiAlias;
        e.Graphics.ScaleTransform(scale, scale);
        using var background = new LinearGradientBrush(new Rectangle(0, 0, DashboardWidth, DashboardHeight),
            palette.SurfaceTop, palette.SurfaceBottom, -135f);
        e.Graphics.FillRectangle(background, 0, 0, DashboardWidth + 1, DashboardHeight + 1);
        DrawCard(e.Graphics, HeatCard);
        DrawCard(e.Graphics, MemoryCard);
        DrawCard(e.Graphics, ActivityCard);
        DrawDial(e.Graphics);
        DrawMemoryTrack(e.Graphics);
        DrawHeadings(e.Graphics);

        using var adviceFill = new SolidBrush(Color.FromArgb(13, palette.Thermal(previewLevel ?? snapshot?.ThermalLevel ?? ThermalLevel.Unknown)));
        using var advicePath = Rounded(AdviceCard, 9);
        e.Graphics.FillPath(adviceFill, advicePath);
        using var adviceIcon = new Pen(palette.Thermal(previewLevel ?? snapshot?.ThermalLevel ?? ThermalLevel.Unknown), 1.3f);
        e.Graphics.DrawArc(adviceIcon, 333, 320, 12, 7, 150, 260);
        e.Graphics.DrawLine(adviceIcon, 333, 325, 343, 321);
        e.Graphics.Restore(state);
    }

    private void DrawCard(Graphics graphics, Rectangle bounds)
    {
        using var path = Rounded(bounds, 17);
        using var brush = new LinearGradientBrush(bounds, palette.CardTop, palette.CardBottom, -135f);
        using var edge = new Pen(palette.CardEdge);
        graphics.FillPath(brush, path);
        graphics.DrawPath(edge, path);
    }

    private void DrawDial(Graphics graphics)
    {
        var arcBounds = new RectangleF(DialCenter.X - DialRadius, DialCenter.Y - DialRadius,
            2 * DialRadius, 2 * DialRadius);

        for (int index = 0; index < Levels.Length; index++)
        {
            var start = TemperatureFraction(Boundaries[index]);
            var end = TemperatureFraction(Boundaries[index + 1]);
            var tint = palette.Thermal(Levels[index]);
            DrawArc(graphics, ArcAngle(start), (end - start) * DialSweep, tint, 157, 8,
                index == 0, index == Levels.Length - 1, arcBounds);

            if (temperaturePosition is { } fraction && fraction > start)
                DrawArc(graphics, ArcAngle(start), (Math.Min(end, fraction) - start) * DialSweep, tint, 255, 7,
                    index == 0, fraction <= end || index == Levels.Length - 1, arcBounds);
        }

        for (int index = 0; index <= 24; index++)
        {
            var angle = ArcAngle(index / 24f);
            var major = index % 6 == 0;
            using var mark = new Pen(Color.FromArgb(major ? 105 : 45, palette.Muted));
            graphics.DrawLine(mark, OnDial(angle, DialRadius - 11), OnDial(angle, DialRadius - (major ? 17 : 14)));
        }

        using var ticks = new Font("Consolas", 9, FontStyle.Bold, GraphicsUnit.Pixel);
        using var centered = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center };
        for (int index = 0; index < Boundaries.Length; index++)
        {
            var angle = ArcAngle(TemperatureFraction(Boundaries[index]));
            if (index > 0 && index < Levels.Length)
            {
                using var divider = new Pen(palette.CardTop, 2);
                graphics.DrawLine(divider, OnDial(angle, DialRadius - 5), OnDial(angle, DialRadius + 6));
            }

            using var label = new SolidBrush(index < Levels.Length ? palette.Thermal(Levels[index]) : palette.Muted);
            graphics.DrawString(Boundaries[index].ToString(CultureInfo.InvariantCulture), ticks, label,
                OnDial(angle, DialRadius + 19), centered);
        }

        if (temperaturePosition is { } position)
        {
            var marker = OnDial(ArcAngle(position), DialRadius);
            using var rim = new SolidBrush(palette.Ink);
            using var center = new SolidBrush(palette.SurfaceTop);
            graphics.FillEllipse(rim, marker.X - 5.5f, marker.Y - 5.5f, 11, 11);
            graphics.FillEllipse(center, marker.X - 2.75f, marker.Y - 2.75f, 5.5f, 5.5f);
        }

        if (nextBandIndex is { } next)
        {
            using var dot = new SolidBrush(palette.Thermal(Levels[next]));
            graphics.FillEllipse(dot, 280, 248, 4, 4);
        }
    }

    private static void DrawArc(Graphics graphics, float start, float sweep, Color tint, int alpha, float width,
        bool startRound, bool endRound, RectangleF bounds)
    {
        if (Math.Abs(sweep) < 0.005f) return;
        using var pen = new Pen(Color.FromArgb(alpha, tint), width)
        {
            StartCap = startRound ? LineCap.Round : LineCap.Flat,
            EndCap = endRound ? LineCap.Round : LineCap.Flat,
        };
        graphics.DrawArc(pen, bounds, start, sweep);
    }

    private void DrawMemoryTrack(Graphics graphics)
    {
        using var track = Rounded(MemoryTrack, MemoryTrack.Height / 2f);
        using var background = new SolidBrush(Color.FromArgb(47, palette.Muted));
        graphics.FillPath(background, track);

        if (memoryPosition is not > 0) return;
        var width = MemoryTrack.Width * memoryPosition.Value;
        var bounds = new RectangleF(MemoryTrack.Right - width, MemoryTrack.Y, width, MemoryTrack.Height);
        using var fill = Rounded(bounds, MemoryTrack.Height / 2f);
        using var gradient = new LinearGradientBrush(bounds, palette.MemoryTrailing, palette.MemoryLeading, 0f);
        graphics.FillPath(gradient, fill);
    }

    private void DrawHeadings(Graphics graphics)
    {
        using var pen = new Pen(palette.Muted, 1.3f) { StartCap = LineCap.Round, EndCap = LineCap.Round };
        graphics.DrawEllipse(pen, 343, 91, 6, 6);
        graphics.DrawLine(pen, 346, 94, 346, 83);
        graphics.DrawArc(pen, 344, 80, 4, 5, 180, 180);
        graphics.DrawLine(pen, 348, 82, 348, 92);

        using var chip = Rounded(new RectangleF(340, 415, 13, 9), 2);
        graphics.DrawPath(pen, chip);
        graphics.DrawLine(pen, 340, 420, 353, 420);
        for (int x = 342; x <= 351; x += 3)
            graphics.DrawLine(pen, x, 424, x, 426);

        PointF[] waveform = [new(337, 545), new(341, 545), new(343, 541), new(345, 549),
            new(348, 538), new(350, 547), new(352, 545), new(356, 545)];
        graphics.DrawLines(pen, waveform);
    }

    private static float TemperatureFraction(double temperature) =>
        (float)Math.Clamp((temperature - Boundaries[0]) / (Boundaries[^1] - Boundaries[0]), 0, 1);
    private static float ArcAngle(float fraction) => DialStart + DialSweep * fraction;
    private static PointF OnDial(float angle, float radius)
    {
        float radians = angle * MathF.PI / 180;
        return new PointF(DialCenter.X + MathF.Cos(radians) * radius, DialCenter.Y + MathF.Sin(radians) * radius);
    }

    private int Px(float logical) => (int)MathF.Round(logical * scale);
    private Rectangle RectAt(Rectangle logical) => new(Px(logical.X), Px(logical.Y), Px(logical.Width), Px(logical.Height));

    private static GraphicsPath Rounded(RectangleF bounds, float radius)
    {
        var path = new GraphicsPath();
        float diameter = Math.Min(radius * 2, Math.Min(bounds.Width, bounds.Height));
        path.AddArc(bounds.X, bounds.Y, diameter, diameter, 180, 90);
        path.AddArc(bounds.Right - diameter, bounds.Y, diameter, diameter, 270, 90);
        path.AddArc(bounds.Right - diameter, bounds.Bottom - diameter, diameter, diameter, 0, 90);
        path.AddArc(bounds.X, bounds.Bottom - diameter, diameter, diameter, 90, 90);
        path.CloseFigure();
        return path;
    }

    private static double TruncatedCelsius(double celsius) => Math.Floor(celsius * 10) / 10;
    private static string Celsius(double celsius) => Number(TruncatedCelsius(celsius));
    private static string Number(double value, string format = "0.#") => value.ToString(format, CultureInfo.InvariantCulture);

    private static string LevelTitle(ThermalLevel level) => level switch
    {
        ThermalLevel.Nominal => "תקין",
        ThermalLevel.Fair => "מעט מוגבר",
        ThermalLevel.Serious => "גבוה",
        ThermalLevel.Critical => "קריטי",
        _ => "לא זמין",
    };

    protected override void Dispose(bool disposing)
    {
        if (disposing)
        {
            animation.Dispose();
            hints.Dispose();
        }

        base.Dispose(disposing);
        if (disposing)
        {
            foreach (var font in fonts) font.Dispose();
            fonts.Clear();
        }
    }

    private sealed class ChipButton : Button
    {
        private bool hovered;

        [DesignerSerializationVisibility(DesignerSerializationVisibility.Hidden)]
        internal DashboardPalette Palette { get; set; } = new(false);

        [DesignerSerializationVisibility(DesignerSerializationVisibility.Hidden)]
        internal Color? Accent { get; set; }

        [DesignerSerializationVisibility(DesignerSerializationVisibility.Hidden)]
        internal bool Plain { get; set; }

        [DesignerSerializationVisibility(DesignerSerializationVisibility.Hidden)]
        internal bool HasIndicator { get; set; }

        [DesignerSerializationVisibility(DesignerSerializationVisibility.Hidden)]
        internal bool IsSelected { get; set; }

        [DesignerSerializationVisibility(DesignerSerializationVisibility.Hidden)]
        internal bool IsCurrent { get; set; }

        [DesignerSerializationVisibility(DesignerSerializationVisibility.Hidden)]
        internal bool HitTarget { get; set; } = true;

        public ChipButton()
        {
            Cursor = Cursors.Hand;
            FlatStyle = FlatStyle.Flat;
            SetStyle(ControlStyles.SupportsTransparentBackColor | ControlStyles.OptimizedDoubleBuffer, true);
            UseVisualStyleBackColor = false;
            FlatAppearance.BorderSize = 0;
            FlatAppearance.MouseOverBackColor = Color.Transparent;
            FlatAppearance.MouseDownBackColor = Color.Transparent;
        }

        protected override void OnClick(EventArgs e)
        {
            if (HitTarget) base.OnClick(e);
        }

        protected override void OnMouseEnter(EventArgs e)
        {
            base.OnMouseEnter(e);
            hovered = HitTarget;
            Invalidate();
        }

        protected override void OnMouseLeave(EventArgs e)
        {
            base.OnMouseLeave(e);
            hovered = false;
            Invalidate();
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            var graphics = e.Graphics;
            graphics.SmoothingMode = SmoothingMode.AntiAlias;
            bool badge = !HitTarget;
            float scale = Font.Size / (HasIndicator || !HitTarget || Plain ? 11f : 19f);
            using var textFormat = new StringFormat
            {
                Alignment = StringAlignment.Center,
                LineAlignment = StringAlignment.Center,
                FormatFlags = StringFormatFlags.NoWrap | StringFormatFlags.DirectionRightToLeft,
                Trimming = StringTrimming.EllipsisCharacter,
            };
            Color ink = Accent is { } tint && (IsSelected || badge) ? tint : Palette.Muted;
            RectangleF textBounds = ClientRectangle;
            var bounds = new RectangleF(0.5f, 0.5f, ClientSize.Width - 1f, ClientSize.Height - 1f);

            if (badge)
            {
                var width = graphics.MeasureString(Text, Font).Width + 10 * scale;
                bounds.Inflate(-(bounds.Width - width) / 2f, -1);
            }

            using var path = Rounded(bounds, badge ? bounds.Height / 2f : 8 * scale);
            if (!Plain || hovered)
            {
                var fill = Accent ?? Palette.CardEdge;
                using var background = new SolidBrush(Color.FromArgb(hovered ? 48 : IsSelected ? 28 : 16, fill));
                graphics.FillPath(background, path);
                if (!badge)
                {
                    using var border = new Pen(Color.FromArgb(IsSelected ? 82 : 40, fill));
                    graphics.DrawPath(border, path);
                }
            }

            if (HasIndicator)
            {
                var lineWidth = (IsCurrent ? 17 : 8) * scale;
                using var mark = new Pen(Color.FromArgb(IsCurrent ? 255 : 125, Accent ?? ink), Math.Max(2, 3 * scale))
                {
                    StartCap = LineCap.Round,
                    EndCap = LineCap.Round,
                };
                graphics.DrawLine(mark, (Width - lineWidth) / 2, 8 * scale, (Width + lineWidth) / 2, 8 * scale);
                textBounds.Y += (int)(9 * scale);
                textBounds.Height -= (int)(9 * scale);
            }

            using var textBrush = new SolidBrush(HitTarget && Accent is null && !Plain ? Palette.Ink : ink);
            graphics.DrawString(Text, Font, textBrush, textBounds, textFormat);

            if (Focused && ShowFocusCues)
            {
                using var focus = new Pen(Palette.Focus, 1.5f);
                graphics.DrawPath(focus, path);
            }
        }
    }

    private sealed class DashboardPalette(bool dark)
    {
        public Color Ink => Choose(0xf1f6ff, 0x152b48);
        public Color Muted => Choose(0xacbdd4, 0x475f79);
        public Color SurfaceTop => Choose(0x243652, 0xf4f9ff);
        public Color SurfaceBottom => Choose(0x192941, 0xdce9f7);
        public Color CardTop => Choose(0x344660, 0xf8fbff);
        public Color CardBottom => Choose(0x2c3e58, 0xf0f6fd);
        public Color CardEdge => Choose(0x475978, 0xb9cbe2);
        public Color Focus => Choose(0xcbdcff, 0x255db8);
        public Color MemoryText => Choose(0x78e3ff, 0x10609c);
        public Color MemoryLeading => Choose(0x6edcff, 0x1385bf);
        public Color MemoryTrailing => Choose(0x719eff, 0x405ed6);

        public Color Thermal(ThermalLevel level) => level switch
        {
            ThermalLevel.Nominal => Choose(0x62ecc5, 0x08715e),
            ThermalLevel.Fair => Choose(0xffdb83, 0x84601b),
            ThermalLevel.Serious => Choose(0xffa97c, 0xa7451f),
            ThermalLevel.Critical => Choose(0xff839b, 0xb22e53),
            _ => Muted,
        };

        private Color Choose(int darker, int lighter) => Color.FromArgb((dark ? darker : lighter) | unchecked((int)0xff000000));
    }
}
