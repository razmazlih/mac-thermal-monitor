namespace ThermalMonitor;

internal sealed class SettingsForm : Form
{
    private readonly CheckBox notifications = new() { Text = "קבלת התראות", AutoSize = true, Name = "heatAlerts" };
    private readonly CheckBox launch = new() { Text = "פתיחה בכניסה למערכת", AutoSize = true, Name = "launchAtLogin" };
    private readonly ComboBox delay = new() { DropDownStyle = ComboBoxStyle.DropDownList, Width = 112, Name = "alertDelay" };

    internal SettingsForm(MonitorPreferences preferences, Action<MonitorPreferences> save)
    {
        Text = "הגדרות";
        Font = new Font("Segoe UI", 10);
        RightToLeft = RightToLeft.Yes;
        RightToLeftLayout = true;
        StartPosition = FormStartPosition.CenterScreen;
        FormBorderStyle = FormBorderStyle.FixedDialog;
        MaximizeBox = false;
        MinimizeBox = false;
        ShowInTaskbar = false;
        AutoScaleMode = AutoScaleMode.Dpi;
        AutoSize = true;
        AutoSizeMode = AutoSizeMode.GrowAndShrink;

        bool dark = MonitorPreferences.DarkMode;
        BackColor = dark ? Color.FromArgb(34, 37, 44) : SystemColors.Window;
        ForeColor = dark ? Color.WhiteSmoke : SystemColors.WindowText;
        var stack = new TableLayoutPanel
        {
            AutoSize = true, AutoSizeMode = AutoSizeMode.GrowAndShrink, ColumnCount = 1,
            Padding = new Padding(23), Dock = DockStyle.Fill,
        };
        stack.ColumnStyles.Add(new ColumnStyle(SizeType.Absolute, 350));
        Controls.Add(stack);

        AddHeading(stack, "התראות חום");
        notifications.Checked = preferences.NotificationsEnabled;
        stack.Controls.Add(notifications);
        foreach (int minutes in MonitorPreferences.DelayChoices)
            delay.Items.Add(minutes == 1 ? "דקה אחת" : $"{minutes} דקות");
        delay.SelectedIndex = Array.IndexOf(MonitorPreferences.DelayChoices, preferences.SeriousMinutes);
        delay.Enabled = notifications.Checked;
        delay.AccessibleName = "התראה בחום גבוה אחרי";
        notifications.CheckedChanged += (_, _) => delay.Enabled = notifications.Checked;
        var delayRow = new FlowLayoutPanel { AutoSize = true };
        delayRow.Controls.Add(new Label { Text = "התראה בחום גבוה אחרי", AutoSize = true, Margin = new Padding(3, 7, 8, 3) });
        delayRow.Controls.Add(delay);
        stack.Controls.Add(delayRow);
        stack.Controls.Add(Body("בחום קריטי נשלחת התראה מיד. הצגת ההתראות תלויה בהגדרות Windows."));

        AddHeading(stack, "הפעלה");
        launch.Checked = preferences.LaunchAtLogin;
        stack.Controls.Add(launch);

        AddHeading(stack, "המלצות לקירור");
        stack.Controls.Add(Body("בחום גבוה כדאי לדחות פעולות כבדות. בחום קריטי צמצמו עומס מיד ובדקו שפתחי האוורור פנויים."));

        var buttons = new FlowLayoutPanel { AutoSize = true, Margin = new Padding(0, 14, 0, 0) };
        var apply = new Button { Text = "שמירה", AutoSize = true, Name = "savePreferences" };
        var cancel = new Button { Text = "ביטול", AutoSize = true, DialogResult = DialogResult.Cancel };
        buttons.Controls.Add(apply);
        buttons.Controls.Add(cancel);
        stack.Controls.Add(buttons);
        AcceptButton = apply;
        CancelButton = cancel;
        apply.Click += (_, _) =>
        {
            try
            {
                save(new(notifications.Checked, MonitorPreferences.DelayChoices[delay.SelectedIndex], launch.Checked));
                DialogResult = DialogResult.OK;
                Close();
            }
            catch (Exception ex) when (ex is UnauthorizedAccessException or System.IO.IOException or System.Security.SecurityException)
            {
                MessageBox.Show(this, "שמירת ההגדרות נכשלה. בדקו את הרשאות המשתמש ונסו שוב.",
                    Text, MessageBoxButtons.OK, MessageBoxIcon.Warning, MessageBoxDefaultButton.Button1,
                    MessageBoxOptions.RtlReading | MessageBoxOptions.RightAlign);
            }
        };
    }

    private static Label Body(string text) => new()
    {
        Text = text, AutoSize = true, MaximumSize = new Size(340, 0), Margin = new Padding(3, 5, 3, 5),
    };

    private void AddHeading(Control stack, string text)
    {
        var heading = Body(text);
        var bold = new Font(Font, FontStyle.Bold);
        heading.Font = bold;
        heading.Disposed += (_, _) => bold.Dispose();
        heading.Margin = new Padding(3, 10, 3, 4);
        stack.Controls.Add(heading);
    }
}
