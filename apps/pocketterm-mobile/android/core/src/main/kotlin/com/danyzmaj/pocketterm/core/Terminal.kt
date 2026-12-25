package com.danyzmaj.pocketterm.core

import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject

// The Mac's terminals as the phone reaches them: one host per terminal app (kitty, WezTerm,
// iTerm2, Ghostty) or multiplexer (tmux), each with what its scripting can do (TermCap). A
// window's key starts with its host's prefix and fits the push function's session keys,
// `[\w.:/-]{1,64}`:
//
//   kitty      kitty-<pid>/<window id>
//   tmux       tmux:<socket name>/<pane n>
//   wezterm    wezterm:<gui pid>/<pane id>
//   ghostty    ghostty:<terminal UUID>
//   iterm      iterm:<session UUID>

/** What a window's terminal lets the phone do with it. */
enum class TermCap {
    /** Its screen can be read (as text, with colors if [ansi]). */
    read,

    /** Its screen comes with its colors as ANSI escapes. */
    ansi,

    /** Text can be typed without Enter, and Enter and Shift+Enter pressed. */
    type,

    /** A line can be typed and run (Enter after it). */
    line,

    /** Keys can be pressed: arrows, Esc, Tab, Ctrl+C, digits. */
    keys,

    /** It can be closed. */
    close,
}

/** Everything, as an older Mac's windows (kitty's) could. */
val allCaps: Set<TermCap> = linkedSetOf(*TermCap.entries.toTypedArray())

/**
 * One terminal window (a tab, a pane, a split), as the phone sees it. [osWindow] and [tabId]
 * say where it sits on the Mac: the app's window (Cmd+N) and the tab in it.
 */
class TermWindow(
    /** The host's prefix, then which window of which instance. */
    val key: String,
    val title: String,
    /** The tab's title. */
    val tab: String,
    /** The foreground program's working directory. */
    val cwd: String,
    /** The foreground program's name: `omp`, `claude`, `zsh`, `nvim`. */
    val program: String,
    /** The window its app has focused. */
    val focused: Boolean = false,
    /** Its host's id: kitty, tmux, wezterm, iterm, ghostty. */
    val app: String = "kitty",
    val caps: Set<TermCap> = allCaps,
    /** The terminal app a tmux pane shows in (its client's), by label. */
    val via: String = "",
    /** The app window it is in, unique across apps (`kitty-123/os2`); empty when unknown. */
    val osWindow: String = "",
    /** The tab it is in, unique across apps like [osWindow]; empty when unknown. */
    val tabId: String = "",
    /** The omp profile its foreground omp runs; '' for the default or where nothing tells. */
    val profile: String = "",
) {
    /** The coding agent running in it, if one is. */
    val agent: Agent? get() = Agent.ofProgram(program)

    fun can(cap: TermCap): Boolean = cap in caps

    fun toJson(): JsonObject = JsonObject(
        linkedMapOf(
            "key" to key.toJsonElement(),
            "title" to title.toJsonElement(),
            "tab" to tab.toJsonElement(),
            "cwd" to cwd.toJsonElement(),
            "program" to program.toJsonElement(),
            "focused" to focused.toJsonElement(),
            "app" to app.toJsonElement(),
            "caps" to TermCap.entries.filter { it in caps }.map { it.name }.toJsonElement(),
        ).apply {
            if (via.isNotEmpty()) put("via", via.toJsonElement())
            if (osWindow.isNotEmpty()) put("osWindow", osWindow.toJsonElement())
            if (tabId.isNotEmpty()) put("tabId", tabId.toJsonElement())
            if (profile.isNotEmpty()) put("profile", profile.toJsonElement())
        },
    )

    companion object {
        /** Throws [IllegalArgumentException] without a string `key`, as Dart's cast does. */
        fun fromJson(j: JsonObject): TermWindow {
            val caps = j["caps"]
            return TermWindow(
                key = j["key"].str ?: throw IllegalArgumentException("TermWindow without a key"),
                title = j["title"].str ?: "",
                tab = j["tab"].str ?: "",
                cwd = j["cwd"].str ?: "",
                program = j["program"].str ?: "",
                focused = j["focused"].bool == true,
                // An older Mac lists only kitty, which can do everything.
                app = j["app"].str ?: "kitty",
                caps = if (caps is JsonArray) {
                    caps.mapNotNullTo(linkedSetOf()) { c -> TermCap.entries.firstOrNull { it.name == c.str } }
                } else {
                    allCaps
                },
                via = j["via"].str ?: "",
                osWindow = j["osWindow"].str ?: "",
                tabId = j["tabId"].str ?: "",
                profile = j["profile"].str ?: "",
            )
        }
    }
}

/** Where a session the phone starts opens on the Mac (the Mac's setting). */
enum class Placement {
    /** A new tab in the app window that holds the project's tabs; a new window when none does. */
    projectWindow,

    /** A new app window each time. */
    newWindow;

    /** As the phone shows it after "Opens in kitty". */
    val describe: String
        get() = when (this) {
            projectWindow -> "as a tab in the project's window"
            newWindow -> "in a new window"
        }
}

/**
 * A window the phone had opened: its `window` key, and `where` it went on the Mac as the phone
 * says it ("a new tab in the kitty window with wrkly"); empty from a Mac that doesn't say.
 */
data class Opened(val window: String, val where: String)

/** Something a terminal couldn't do, said the way the phone shows it. */
open class TerminalException(override val message: String) : Exception(message) {
    override fun toString() = message
}

/** How a terminal stands, for Settings → Terminal. */
enum class TermState {
    /** Usable: the phone sees its windows and can do what its caps say. */
    ready,

    /** Usable, but its scripting can't do everything ([TermStatus.note] says what's missing). */
    limited,

    /** Installed, and needs one thing done first. */
    setup,

    /** Installed and not running: nothing to list now. */
    idle,

    /** Not on this Mac. */
    missing,
}

/** One terminal app's state on the Mac, as Settings and the phone show it. */
class TermStatus(
    val id: String,
    val label: String,
    val state: TermState,
    /** One line: what works, what's missing, what to do. */
    val note: String = "",
) {
    fun toJson(): JsonObject = jsonOf("id" to id, "label" to label, "state" to state.name, "note" to note)

    companion object {
        /** As the phone gets it in the bridge's state; an unknown state reads as limited. */
        fun fromJson(j: JsonObject) = TermStatus(
            j["id"].str ?: "",
            j["label"].str ?: "",
            TermState.entries.firstOrNull { it.name == j["state"].str } ?: TermState.limited,
            note = j["note"].str ?: "",
        )
    }
}
