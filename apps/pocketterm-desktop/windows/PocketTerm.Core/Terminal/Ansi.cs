namespace PocketTerm.Core;

/// <summary>A terminal's basic colors, as ARGB (<c>0xAARRGGBB</c>).</summary>
public static class TermColors
{
    private static readonly uint[] Basic =
    [
        0x000000, 0xCD0000, 0x00CD00, 0xCDCD00, 0x0000EE, 0xCD00CD, 0x00CDCD, 0xE5E5E5,
        0x7F7F7F, 0xFF0000, 0x00FF00, 0xFFFF00, 0x5C5CFF, 0xFF00FF, 0x00FFFF, 0xFFFFFF,
    ];

    /// <summary>xterm's 16 basic colors.</summary>
    public static uint Xterm(int i) => 0xFF000000u | Basic[i];
}
