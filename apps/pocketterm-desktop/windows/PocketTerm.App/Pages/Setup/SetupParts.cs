using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Automation;
using Microsoft.UI.Xaml.Controls;
using PocketTerm.App.Views;

namespace PocketTerm.App.Pages;

/// <summary>The pieces every first-run setup screen is made of: its heading with Back, a notice, the screen's main
/// button and its error.</summary>
internal static class SetupParts
{
    /// <summary>A screen's heading and its way back (<c>setup-back</c>).</summary>
    public static StackPanel Header(string title, string text, Action onBack) => Ui.Stack(
        8,
        Ui.IconButton(Ui.Glyph.Back, "Back", onBack, "setup-back").Align(HorizontalAlignment.Left),
        Ui.Text(title, TextKind.Subtitle),
        Ui.Text(text)).Margin(0, 0, 0, 10);

    /// <summary>A note the person must not miss (Flutter's <c>_notice</c>), open while it has <paramref name="text"/>.</summary>
    public static InfoBar Notice(string? text, string id, InfoBarSeverity severity = InfoBarSeverity.Informational, string? glyph = null)
    {
        var bar = new InfoBar { IsClosable = false, Severity = severity }.Id(id);
        if (glyph != null) bar.IconSource = new FontIconSource { Glyph = glyph };
        Show(bar, text);
        return bar;
    }

    /// <summary>A screen's error: open while there is one.</summary>
    public static InfoBar Error(string id) => Notice(null, id, InfoBarSeverity.Error);

    /// <summary>Opens <paramref name="bar"/> with <paramref name="text"/>, or closes it for null.</summary>
    public static void Show(InfoBar bar, string? text)
    {
        if (text != null && bar.Message != text) bar.Message = text;
        bar.IsOpen = text != null;
        bar.Shown(text != null);
    }

    /// <summary>A screen's main action: the accent button, full width.</summary>
    public static Button Primary(string label, Action onClick, string id)
    {
        var button = Ui.Button(label, onClick, id, accent: true);
        button.HorizontalAlignment = HorizontalAlignment.Stretch;
        button.Padding = new Thickness(12, 8, 12, 8);
        AutomationProperties.SetName(button, label);
        return button;
    }

    /// <summary>A main button while its work runs: a progress ring instead of its label, and it waits.</summary>
    public static void Busy(Button button, string label, bool busy, bool enabled = true)
    {
        button.IsEnabled = enabled && !busy;
        if (busy)
        {
            if (button.Content is not ProgressRing) button.Content = new ProgressRing { IsActive = true, Width = 16, Height = 16 };
        }
        else if (button.Content is not string s || s != label)
        {
            button.Content = label;
        }
    }
}
