package com.danyzmaj.pocketterm.core

import kotlinx.serialization.json.JsonNull
import kotlin.test.Test
import kotlin.test.assertEquals

/** tool/vectors `terminal` (what a terminal can do) and `live.models` TermWindow / TermStatus. */
class TerminalVectorsTest {
    private val t = Vectors.section("terminal")

    @Test
    fun caps() {
        val v = t["caps"].obj!!
        assertEquals(v["all"].arr!!.map { it.str }, TermCap.entries.map { it.name })
        assertEquals(v["allCaps"].arr!!.map { it.str }, allCaps.map { it.name })
        assertEquals(v["termStates"].arr!!.map { it.str }, TermState.entries.map { it.name })
        for (p in v["placement"].arr!!) {
            assertEquals(p.obj!!["describe"].str, Placement.valueOf(p.obj!!["name"].str!!).describe)
        }
        assertEquals(v["placement"].arr!!.map { it.obj!!["name"].str }, Placement.entries.map { it.name })
    }

    @Test
    fun termWindowModels() {
        for (c in Vectors.section("live")["models"].obj!!["TermWindow"].arr!!) {
            val o = c.obj!!
            val w = TermWindow.fromJson(o["input"].obj!!)
            assertEquals(jsonEncode(o["output"]!!), jsonEncode(w.toJson()), o["note"].str)
            if (o.containsKey("agent")) assertEquals(o["agent"].takeIf { it != JsonNull }?.str, w.agent?.name, o["note"].str)
        }
    }

    @Test
    fun termStatusModels() {
        for (c in Vectors.section("live")["models"].obj!!["TermStatus"].arr!!) {
            val o = c.obj!!
            assertEquals(jsonEncode(o["output"]!!), jsonEncode(TermStatus.fromJson(o["input"].obj!!).toJson()), o["note"].str)
        }
    }
}
