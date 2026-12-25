package com.danyzmaj.pocketterm.core

import kotlinx.serialization.json.JsonObject
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertNull

class TerminalTest {
    private fun term(vararg pairs: Pair<String, String>): JsonObject = jsonOf(*pairs)

    @Test
    fun `keyBytes sends what a terminal sends for each key, Shift+Enter as Alt+Enter`() {
        assertEquals("\r", keyBytes("enter"))
        assertEquals("\u001b", keyBytes("esc"))
        assertEquals("\t", keyBytes("tab"))
        assertEquals("\u001b[Z", keyBytes("shift+tab"))
        assertEquals("\u001b[A", keyBytes("up"))
        assertEquals("\u001b[D", keyBytes("left"))
        assertEquals("\u007f", keyBytes("backspace"))
        assertEquals("\u001b\r", keyBytes("shift+enter"))
        assertEquals("\u0003", keyBytes("ctrl+c"))
        assertEquals("\u0001", keyBytes("ctrl+a"))
        assertEquals("3", keyBytes("3"))
        assertFailsWith<TerminalException> { keyBytes("ctrl+shift+x") }
        assertFailsWith<TerminalException> { keyBytes("ctrl+a\n") }
    }

    @Test
    fun `nothing known - null`() {
        assertNull(windowOfTerm(null))
        assertNull(windowOfTerm(term()))
        assertNull(windowOfTerm(term("TERM_PROGRAM" to "vscode", "tty" to "/dev/ttys003")))
    }
}
