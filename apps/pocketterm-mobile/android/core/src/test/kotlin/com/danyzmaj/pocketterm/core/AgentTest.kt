package com.danyzmaj.pocketterm.core

import kotlin.test.Test
import kotlin.test.assertEquals

class AgentTest {
    @Test
    fun `only omp runs in a profile, and the default one reads as before`() {
        assertEquals("omp --profile=personal", Agent.omp.commandIn("personal"))
        assertEquals("omp", Agent.omp.commandIn(""))
        assertEquals("claude", Agent.claude.commandIn("personal"))
        assertEquals("omp · personal", Agent.omp.labelIn("personal"))
        assertEquals("omp", Agent.omp.labelIn(""))
        assertEquals("Claude", Agent.claude.labelIn("personal"))
        // As typed once the no-break characters are gone.
        fun typed(s: String) = s.replace("\u00A0", " ").replace("\u2060", "")
        assertEquals("omp --profile=personal -c", typed(Agent.omp.resumeIn("personal")))
        assertEquals(Agent.omp.resume, Agent.omp.resumeIn(""))
        assertEquals("/reload-plugins", Agent.claude.pickUpIn("personal"))
    }
}
