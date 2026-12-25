package com.danyzmaj.pocketterm.core

import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlin.random.Random
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse
import kotlin.test.assertTrue

/** Port of pocketterm_core/test/live_test.dart (and live_test's part of fuzz_test.dart). */
class LiveTest {
    private fun text(id: String, text: String, kind: ItemKind = ItemKind.assistant) = LiveItem(id = id, kind = kind, text = text)

    /** What a phone ends up with when every op reaches it through JSON. */
    private fun follow(log: LiveLog, ops: List<LiveOp>, view: LiveView? = null): LiveView {
        val v = view ?: LiveView(epoch = log.epoch)
        val wire = ops.map { LiveOp.fromJson(jsonDecode(jsonEncode(it.toJson())).obj!!) }
        assertTrue(v.apply(log.epoch, wire))
        return v
    }

    private fun LiveView.catchUpAll(log: LiveLog) = apply { catchUp(epoch = log.epoch, seq = log.seq, reset = true, items = log.items, last = true) }

    // LiveLog → LiveView

    @Test
    fun followerEndsWithWhatTheMacHas() {
        val log = LiveLog(listOf(text("u1", "hi", ItemKind.user)), older = false)
        val view = LiveView(epoch = log.epoch).catchUpAll(log)
        val ops = listOf(
            log.upsert(text("a1", "")),
            log.append("a1", "Hel")!!,
            log.append("a1", "lo")!!,
            log.upsert(LiveItem(id = "t1", kind = ItemKind.tool, tool = "bash", args = "ls")),
            log.upsert(LiveItem(id = "t1", kind = ItemKind.tool, tool = "bash", args = "ls", output = "a\nb")),
        )
        follow(log, ops, view)
        assertEquals(listOf("u1", "a1", "t1"), view.items.map { it.id })
        assertEquals("Hello", view.items[1].text)
        assertEquals("a\nb", view.items[2].output)
        assertEquals(log.seq, view.seq)
    }

    @Test
    fun replacedItemShowsNewTextAfterTheListWasRead() {
        val log = LiveLog(emptyList(), older = false)
        val view = follow(log, listOf(log.upsert(text("a1", "")), log.append("a1", "Hel")!!))
        assertEquals("Hel", view.items.single().text)
        // The answer's final text, whole: the last streamed bit never went out on its own.
        follow(log, listOf(log.upsert(text("a1", "Hello."))), view)
        assertEquals("Hello.", view.items.single().text)
    }

    @Test
    fun opHoldsItemAsItWas() {
        val log = LiveLog(emptyList(), older = false)
        val upsert = log.upsert(text("a1", "He"))
        val append = log.append("a1", "llo")!!
        // Both are serialized only now, as a batch would be.
        assertEquals("Hello", follow(log, listOf(upsert, append)).items.single().text)
    }

    @Test
    fun missingOpIsDetectedAndCatchUpFillsTheGap() {
        val log = LiveLog(emptyList(), older = false)
        val view = follow(log, listOf(log.upsert(text("a1", "one"))))
        log.upsert(text("a2", "two")) // lost on the way
        val third = log.upsert(text("a3", "three"))
        assertFalse(view.apply(log.epoch, listOf(third)))
        view.catchUp(epoch = log.epoch, seq = log.seq, reset = false, items = log.since(view.seq), last = true)
        assertEquals(listOf("one", "two", "three"), view.items.map { it.text })
        assertEquals(log.seq, view.seq)
        // Ops the catch-up already covered are skipped, not doubled.
        assertTrue(view.apply(log.epoch, listOf(third)))
        assertEquals(3, view.items.size)
    }

    @Test
    fun newEpochRefusedByApplyAndReplacesOnReset() {
        val old = LiveLog(listOf(text("x", "old")), older = false)
        val view = LiveView(epoch = old.epoch).catchUpAll(old)
        val log = LiveLog(listOf(text("y", "new")), older = true)
        assertFalse(view.apply(log.epoch, listOf(log.upsert(text("z", "!")))))
        view.catchUp(epoch = log.epoch, seq = log.seq, reset = true, items = log.items, last = true, older = log.older)
        assertEquals(listOf("y", "z"), view.items.map { it.id })
        assertTrue(view.older)
    }

    @Test
    fun seqMovesOnlyWithTheLastChunk() {
        val log = LiveLog((0 until 4).map { text("$it", "$it") }, older = false)
        val view = LiveView(epoch = log.epoch)
        val items = log.items
        view.catchUp(epoch = log.epoch, seq = log.seq, reset = true, items = items.subList(0, 2), last = false)
        assertEquals(0, view.seq)
        view.catchUp(epoch = log.epoch, seq = log.seq, reset = true, items = items.subList(2, 4), last = true)
        assertEquals(log.seq, view.seq)
        assertEquals(4, view.items.size)
    }

    @Test
    fun olderItemsGoAboveTheOldest() {
        val log = LiveLog(listOf(text("c", "c"), text("d", "d")), older = true)
        val view = LiveView(epoch = log.epoch).catchUpAll(log)
        follow(log, log.addOlder(listOf(text("a", "a"), text("b", "b"), text("c", "dup")), more = false), view)
        assertEquals(listOf("a", "b", "c", "d"), view.items.map { it.id })
        assertEquals("c", view.items[2].text, "an item already there is not replaced by an older copy")
        assertFalse(log.older)
    }

    @Test
    fun logPastCapDropsOldest() {
        val log = LiveLog((0 until 5).map { text("$it", "$it") }, older = false, cap = 3)
        assertEquals(listOf("2", "3", "4"), log.items.map { it.id })
        assertTrue(log.older)
        log.upsert(text("5", "5"))
        assertEquals(listOf("3", "4", "5"), log.items.map { it.id })
    }

    @Test
    fun viewPastCapDropsOldestButKeepsPagedIn() {
        val log = LiveLog((0 until 3).map { text("$it", "$it") }, older = false, cap = 5)
        val view = LiveView(epoch = log.epoch, cap = 3).catchUpAll(log)
        assertFalse(view.older)
        follow(log, listOf(log.upsert(text("3", "3")), log.upsert(text("4", "4"))), view)
        assertEquals(listOf("2", "3", "4"), view.items.map { it.id })
        assertTrue(view.older, "the Mac has the rest")
        follow(log, log.addOlder(listOf(text("a", "a")), more = false), view)
        assertEquals("a", view.items.first().id, "asked for, so it stays")
        follow(log, listOf(log.upsert(text("5", "5"))), view)
        assertEquals(listOf("3", "4", "5"), view.items.map { it.id })
    }

    @Test
    fun diskCacheKeepsNewest() {
        val log = LiveLog((0 until 10).map { text("$it", "$it") }, older = false)
        val view = LiveView(epoch = log.epoch).catchUpAll(log)
        val back = LiveView.fromJson(jsonDecode(jsonEncode(view.toJson(keep = 4))).obj!!)
        assertEquals(listOf("6", "7", "8", "9"), back.items.map { it.id })
        assertTrue(back.older)
        assertEquals(view.seq, back.seq)
        // A cached view still follows the live ops.
        follow(log, listOf(log.upsert(text("10", "x"))), back)
        assertEquals("10", back.items.last().id)
    }

    @Test
    fun jsonBytesIsWhatTextTakesInJson() {
        for (s in listOf("plain", "quote \" and \\ back", "tab\tnl\n\u0000\u001b[31m", "é中文", "😀👍🏽", "שלום", "a\u200db", "\ud800 lone")) {
            assertEquals(jsonByteLength(s.toJsonElement()) - 2, jsonBytes(s), s)
        }
    }

    @Test
    fun hugeItemIsCutTheSameForMacAndPhone() {
        val log = LiveLog(emptyList(), older = false)
        val huge = "中文 ok 😀 \u001b[1m\"".repeat(40000)
        val ops = buildList {
            add(log.upsert(text("u", huge, ItemKind.user)))
            add(log.upsert(text("a", "")))
            for (i in 0 until 300) log.append("a", "$i ${"x".repeat(500)}\n")?.let { add(it) }
            add(log.upsert(LiveItem(id = "t", kind = ItemKind.tool, tool = "bash", args = "y".repeat(100000), output = "z".repeat(100000) + "END")))
        }
        val view = follow(log, ops)
        for (i in log.items) assertTrue(jsonByteLength(i.toJson()) < maxItemTextBytes + 32 * 1024, i.id)
        assertTrue(log.items[0].text.startsWith("中文 ok 😀"))
        assertTrue(log.items[0].text.endsWith(cutNote))
        assertTrue(log.items[1].text.endsWith(cutNote), "streamed text stops at the cap")
        assertTrue(log.items[2].output.endsWith("END"), "a tool's output keeps its end")
        fun texts(i: LiveItem) = jsonEncode(listOf(i.id, i.text, i.args, i.output).toJsonElement())
        assertEquals(log.items.map(::texts), view.items.map(::texts))
        // What a catch-up sends: every chunk under the server's frame once sealed.
        for (chunk in chunkJson(log.items.map { it.toJson() })) {
            assertTrue(jsonByteLength(chunk.toJsonElement()) * 4 / 3 < 256 * 1024)
        }
    }

    // answerKeys

    private fun flat(steps: List<KeyStep>, wait: String = "wait") = steps.map {
        when (it) {
            is Keys -> it.keys.joinToString(" ")
            is Typed -> "type:${it.text}"
            Settle -> wait
        }
    }

    @Test
    fun ompApproval() {
        val a = LiveAsk.approval("call", tool = "bash")
        assertEquals(listOf("enter"), flat(answerKeys(a, approve = true)))
        assertEquals(listOf("down enter"), flat(answerKeys(a)))
    }

    // plan review

    @Test
    fun menuKeysMove() {
        assertEquals(listOf("down", "down", "enter"), menuKeys(1, 3))
        assertEquals(listOf("up", "up", "up", "enter"), menuKeys(3, 0))
        assertEquals(listOf("enter"), menuKeys(2, 2))
        assertEquals(listOf("up", "up", "up"), menuKeys(4, 1, enter = false))
        assertFailsWith<IllegalArgumentException> { menuKeys(2, -1) }
        assertFailsWith<IllegalArgumentException> { menuKeys(-1, 0) }
        assertEquals(listOf("enter"), menuKeys(0, 0))
    }

    @Test
    fun planAskThroughJson() {
        val ask = LiveAsk.plan("call", title = "notes-plan", options = listOf("Approve and execute", "Refine plan"), selected = 1)
        val back = LiveAsk.fromJson(jsonDecode(jsonEncode(ask.toJson())).obj!!)
        assertTrue(back.isPlan)
        assertEquals("call", back.id)
        assertEquals("notes-plan", back.title)
        assertEquals(ask.options, back.options)
        assertEquals(1, back.selected)
        assertEquals("Plan ready: notes-plan", back.text)
        // The extension sends a plan without options; the Mac reads them off the screen.
        val bare = LiveAsk.fromJson(jsonOf("kind" to "plan", "id" to "x", "title" to "notes-plan"))
        assertTrue(bare.isPlan)
        assertTrue(bare.options.isEmpty())
    }

    // pickers

    @Test
    fun pickerThroughJson() {
        val ask = LiveAsk.menu("menu-3", title = "Select model", items = listOf(MenuItem("opus", "Anthropic · 200k"), MenuItem("gpt-5", "")), selected = 1, filter = true)
        val back = LiveAsk.fromJson(jsonDecode(jsonEncode(ask.toJson())).obj!!)
        assertTrue(back.isMenu)
        assertEquals("menu-3", back.id)
        assertEquals("Select model", back.title)
        assertEquals(ask.items, back.items)
        assertEquals(1, back.selected)
        assertTrue(back.filter)
        assertEquals("Select model", back.text)
    }

    // summaries and commands

    @Test
    fun summaryProfileThroughJson() {
        val s = LiveSummary(key = "k", id = "s", title = "", cwd = "/x", epoch = "e", seq = 1, profile = "personal")
        assertEquals("personal", s.toJson()["profile"].str)
        assertEquals("personal", LiveSummary.fromJson(jsonDecode(jsonEncode(s.toJson())).obj!!).profile)
        assertFalse("profile" in LiveSummary(key = "k", id = "s", title = "", cwd = "/x", epoch = "e", seq = 1).toJson())
        assertEquals("", LiveSummary.fromJson(jsonOf("key" to "k")).profile)
    }

    private val commands = listOf(
        LiveCommand("model", "Switch model for this session"),
        LiveCommand("new", "Start a new session"),
        LiveCommand("compact", "Manually compact the session context"),
        LiveCommand("plan-review", ""),
        LiveCommand("plan", "Toggle plan mode"),
        LiveCommand("skill:Pdf", "Read PDFs"),
    )

    @Test
    fun summaryKeepsCommands() {
        val s = LiveSummary(key = "k", id = "s", title = "", cwd = "/x", epoch = "e", seq = 1, commands = commands)
        assertEquals(commands, LiveSummary.fromJson(jsonDecode(jsonEncode(s.toJson())).obj!!).commands)
        assertTrue(LiveSummary.fromJson(jsonOf("key" to "k")).commands.isEmpty())
    }

    @Test
    fun chunkJsonKeepsChunksUnderLimitAndLosesNothing() {
        val items = (0 until 50).map { jsonOf("id" to "$it", "t" to "x".repeat(900)) }
        val chunks = chunkJson(items, maxBytes = 5000)
        assertTrue(chunks.size > 1)
        for (c in chunks) assertTrue(jsonByteLength(c.toJsonElement()) < 5000 + 100)
        assertEquals(items, chunks.flatten())
    }

    // Claude Code dialogs (read off and tried on Claude Code 2.1.296 in kitty)

    @Test
    fun claudeApproval() {
        val ask = LiveAsk.approval("t4", tool = "Bash", summary = "touch made-by-fake.txt")
        assertEquals(listOf("1"), flat(answerKeys(ask, approve = true, agent = Agent.claude)))
        assertEquals(listOf("esc"), flat(answerKeys(ask, agent = Agent.claude)))
        val screen = """
 Bash command
 Create a marker file
 touch made-by-fake.txt
 Do you want to proceed?
 ❯ 1. Yes
   2. Yes, and always allow access to /private/tmp/work from this project
   3. No
 Esc to cancel · Tab to amend""".removePrefix("\n")
        assertTrue(askOnScreen(ask, screen, agent = Agent.claude))
        assertFalse(askOnScreen(ask, "❯ say hello\n⏺ Hello.", agent = Agent.claude))
    }

    // fuzz_test.dart: the extension's commands of any shape never throw.

    private fun randomJson(r: Random, depth: Int = 0): JsonElement = when (if (depth > 3) r.nextInt(4) else r.nextInt(7)) {
        0 -> JsonNull
        1 -> r.nextBoolean().toJsonElement()
        2 -> (r.nextInt(2000) - 1000).toJsonElement()
        3 -> listOf("", "name", "description", "model", "😀").random(r).toJsonElement()
        4 -> (0 until r.nextInt(4)).map { randomJson(r, depth + 1) }.toJsonElement()
        else -> JsonObject((0 until r.nextInt(4)).associate { listOf("name", "description", "x").random(r) to randomJson(r, depth + 1) })
    }

    @Test
    fun liveCommandsOfAnyShape() {
        val r = Random(7)
        repeat(2000) { liveCommands(randomJson(r)) }
        assertEquals(listOf(LiveCommand("a", "")), liveCommands(jsonDecode("""[{"name":"a","description":5},{"name":3},"x"]""")))
    }
}
