import Foundation
import XCTest

@testable import PocketTermKit

private func text(_ id: String, _ text: String, kind: ItemKind = .assistant) -> LiveItem {
  LiveItem(id: id, kind: kind, text: text)
}

private func roundTrip(_ j: JSONObject) -> JSONObject { try! JSON.parse(j.encoded()).object! }

/// What a phone ends up with when every op reaches it through JSON.
@discardableResult
private func follow(_ log: LiveLog, _ ops: [LiveOp], view: LiveView? = nil, file: StaticString = #filePath,
  line: UInt = #line) -> LiveView
{
  let v = view ?? LiveView(epoch: log.epoch)
  let wire = ops.map { LiveOp(json: roundTrip($0.toJson()))! }
  XCTAssertTrue(v.apply(log.epoch, wire), file: file, line: line)
  return v
}

private func catchUp(_ view: LiveView, _ log: LiveLog, older: Bool? = nil) {
  view.catchUp(epoch: log.epoch, seq: log.seq, reset: true, items: log.items, last: true, older: older)
}

final class LiveLogViewTests: XCTestCase {
  func testFollowerEndsWithWhatTheMacHas() {
    let log = LiveLog([text("u1", "hi", kind: .user)], older: false)
    let view = LiveView(epoch: log.epoch)
    catchUp(view, log)
    let ops = [
      log.upsert(text("a1", "")),
      log.append("a1", "Hel")!,
      log.append("a1", "lo")!,
      log.upsert(LiveItem(id: "t1", kind: .tool, tool: "bash", args: "ls")),
      log.upsert(LiveItem(id: "t1", kind: .tool, tool: "bash", args: "ls", output: "a\nb")),
    ]
    follow(log, ops, view: view)
    XCTAssertEqual(view.items.map(\.id), ["u1", "a1", "t1"])
    XCTAssertEqual(view.items[1].text, "Hello")
    XCTAssertEqual(view.items[2].output, "a\nb")
    XCTAssertEqual(view.seq, log.seq)
  }

  func testReplacedItemShowsNewTextAfterTheListWasRead() {
    let log = LiveLog([], older: false)
    let view = follow(log, [log.upsert(text("a1", "")), log.append("a1", "Hel")!])
    XCTAssertEqual(view.items.map(\.text), ["Hel"])
    // The answer's final text, whole: the last streamed bit never went out on its own.
    follow(log, [log.upsert(text("a1", "Hello."))], view: view)
    XCTAssertEqual(view.items.map(\.text), ["Hello."])
  }

  func testAppendAfterSnapshotIsNotAppliedTwice() {
    let log = LiveLog([], older: false)
    let upsert = log.upsert(text("a1", "He"))
    let append = log.append("a1", "llo")!
    XCTAssertEqual(follow(log, [upsert, append]).items.map(\.text), ["Hello"])
  }

  func testMissingOpIsDetectedAndCatchUpFillsTheGap() {
    let log = LiveLog([], older: false)
    let view = follow(log, [log.upsert(text("a1", "one"))])
    _ = log.upsert(text("a2", "two"))  // lost on the way
    let third = log.upsert(text("a3", "three"))
    XCTAssertFalse(view.apply(log.epoch, [third]))
    view.catchUp(epoch: log.epoch, seq: log.seq, reset: false, items: log.since(view.seq), last: true)
    XCTAssertEqual(view.items.map(\.text), ["one", "two", "three"])
    XCTAssertEqual(view.seq, log.seq)
    // Ops the catch-up already covered are skipped, not doubled.
    XCTAssertTrue(view.apply(log.epoch, [third]))
    XCTAssertEqual(view.items.count, 3)
  }

  func testNewEpochRefusedByApplyAndReplacesOnReset() {
    let old = LiveLog([text("x", "old")], older: false)
    let view = LiveView(epoch: old.epoch)
    catchUp(view, old)
    let log = LiveLog([text("y", "new")], older: true)
    XCTAssertFalse(view.apply(log.epoch, [log.upsert(text("z", "!"))]))
    catchUp(view, log, older: log.older)
    XCTAssertEqual(view.items.map(\.id), ["y", "z"])
    XCTAssertTrue(view.older)
  }

  func testSeqMovesOnlyWithTheLastChunk() {
    let log = LiveLog((0..<4).map { text("\($0)", "\($0)") }, older: false)
    let view = LiveView(epoch: log.epoch)
    let items = log.items
    view.catchUp(epoch: log.epoch, seq: log.seq, reset: true, items: Array(items[0..<2]), last: false)
    XCTAssertEqual(view.seq, 0)
    view.catchUp(epoch: log.epoch, seq: log.seq, reset: true, items: Array(items[2...]), last: true)
    XCTAssertEqual(view.seq, log.seq)
    XCTAssertEqual(view.items.count, 4)
  }

  func testOlderItemsGoAboveAndReachAFollower() {
    let log = LiveLog([text("c", "c"), text("d", "d")], older: true)
    let view = LiveView(epoch: log.epoch)
    catchUp(view, log)
    follow(log, log.addOlder([text("a", "a"), text("b", "b"), text("c", "dup")], more: false), view: view)
    XCTAssertEqual(view.items.map(\.id), ["a", "b", "c", "d"])
    XCTAssertEqual(view.items[2].text, "c", "an item already there is not replaced by an older copy")
    XCTAssertFalse(log.older)
  }

  func testLogCapDropsTheOldest() {
    let log = LiveLog((0..<5).map { text("\($0)", "\($0)") }, older: false, cap: 3)
    XCTAssertEqual(log.items.map(\.id), ["2", "3", "4"])
    XCTAssertTrue(log.older)
    _ = log.upsert(text("5", "5"))
    XCTAssertEqual(log.items.map(\.id), ["3", "4", "5"])
  }

  func testViewCapDropsTheOldestButKeepsPagedInItems() {
    let log = LiveLog((0..<3).map { text("\($0)", "\($0)") }, older: false, cap: 5)
    let view = LiveView(epoch: log.epoch, cap: 3)
    catchUp(view, log)
    XCTAssertFalse(view.older)
    follow(log, [log.upsert(text("3", "3")), log.upsert(text("4", "4"))], view: view)
    XCTAssertEqual(view.items.map(\.id), ["2", "3", "4"])
    XCTAssertTrue(view.older, "the Mac has the rest")
    follow(log, log.addOlder([text("a", "a")], more: false), view: view)
    XCTAssertEqual(view.items.first?.id, "a", "asked for, so it stays")
    follow(log, [log.upsert(text("5", "5"))], view: view)
    XCTAssertEqual(view.items.map(\.id), ["3", "4", "5"])
  }

  func testDiskCacheKeepsTheNewest() {
    let log = LiveLog((0..<10).map { text("\($0)", "\($0)") }, older: false)
    let view = LiveView(epoch: log.epoch)
    catchUp(view, log)
    let back = LiveView(json: roundTrip(view.toJson(keep: 4)))!
    XCTAssertEqual(back.items.map(\.id), ["6", "7", "8", "9"])
    XCTAssertTrue(back.older)
    XCTAssertEqual(back.seq, view.seq)
    // A cached view still follows the live ops.
    follow(log, [log.upsert(text("10", "x"))], view: back)
    XCTAssertEqual(back.items.last?.id, "10")
  }

  func testJsonBytesIsTheEncodedSize() {
    for s in ["plain", #"quote " and \ back"#, "tab\tnl\n\u{0}\u{1b}[31m", "é中文", "😀👍🏽", "שלום", "a\u{200d}b"] {
      XCTAssertEqual(jsonBytes(s), JSON.string(s).encoded().utf8.count - 2, s)
    }
    // "\ud800 lone": a lone surrogate is escaped as \ud800.
    XCTAssertEqual(jsonBytes(utf16: [0xD800] + Array(" lone".utf16)), 6 + 5)
  }

  func testHugeItemIsCutTheSameForMacAndPhone() {
    let log = LiveLog([], older: false)
    let huge = String(repeating: "中文 ok 😀 \u{1b}[1m\"", count: 40000)
    var ops = [log.upsert(text("u", huge, kind: .user)), log.upsert(text("a", ""))]
    for i in 0..<300 {
      if let op = log.append("a", "\(i) \(String(repeating: "x", count: 500))\n") { ops.append(op) }
    }
    ops.append(
      log.upsert(
        LiveItem(
          id: "t", kind: .tool, tool: "bash", args: String(repeating: "y", count: 100000),
          output: String(repeating: "z", count: 100000) + "END")))
    let view = follow(log, ops)
    for i in log.items {
      XCTAssertLessThan(i.toJson().encoded().utf8.count, maxItemTextBytes + 32 * 1024, i.id)
    }
    XCTAssertTrue(log.items[0].text.hasPrefix("中文 ok 😀"))
    XCTAssertTrue(log.items[0].text.hasSuffix(cutNote))
    XCTAssertTrue(log.items[1].text.hasSuffix(cutNote), "streamed text stops at the cap")
    XCTAssertTrue(log.items[2].output.hasSuffix("END"), "a tool's output keeps its end")
    func texts(_ i: LiveItem) -> [String] { [i.id, i.text, i.args, i.output] }
    XCTAssertEqual(view.items.map(texts), log.items.map(texts))
    // What a catch-up sends: every chunk under the server's frame once sealed.
    for chunk in chunkJson(log.items.map { $0.toJson() }) {
      XCTAssertLessThan(JSON.array(chunk.map(JSON.object)).encoded().utf8.count * 4 / 3, 256 * 1024)
    }
  }

  func testChunkJsonKeepsEveryChunkUnderTheLimit() {
    let items: [JSONObject] = (0..<50).map { ["id": .string("\($0)"), "t": .string(String(repeating: "x", count: 900))] }
    let chunks = chunkJson(items, maxBytes: 5000)
    XCTAssertGreaterThan(chunks.count, 1)
    for c in chunks { XCTAssertLessThan(JSON.array(c.map(JSON.object)).encoded().utf8.count, 5000 + 100) }
    XCTAssertEqual(chunks.flatMap { $0 }.count, 50)
  }
}

final class LiveDialogTests: XCTestCase {
  private func flat(_ steps: [KeyStep], wait: String = "wait") -> [String] {
    steps.map {
      switch $0 {
      case .keys(let k): k.joined(separator: " ")
      case .typed(let t): "type:\(t)"
      case .settle: wait
      }
    }
  }

  func testOmpApproval() throws {
    let a = LiveAsk.approval("call", tool: "bash")
    XCTAssertEqual(flat(try answerKeys(a, approve: true)), ["enter"])
    XCTAssertEqual(flat(try answerKeys(a)), ["down enter"])
  }

  func testPlanReview() throws {
    let review = parsePlanReview(planScreen())
    XCTAssertEqual(
      review?.options,
      [
        "Approve and execute", "Approve and compact context",
        "Approve and keep context (~47k / 1m) — then save every draft note as it changes", "Refine plan",
        "Save and quit",
      ])
    XCTAssertEqual(review?.current, 2)
    let plain = planScreen(cursor: 4, slider: false, long: false)
    XCTAssertEqual(parsePlanReview(plain)?.options.count, 5)
    XCTAssertEqual(parsePlanReview(plain)?.current, 4)
    XCTAssertNil(parsePlanReview(planScreen(help: "↑/↓ scroll · a annotate · ⇥ regions")))
    XCTAssertNil(parsePlanReview(planScreen(help: "Applying your selection — this can take a moment.")))
    XCTAssertNil(parsePlanReview("π > waiting for input\n↑/↓ select"))

    XCTAssertEqual(try menuKeys(1, 3), ["down", "down", "enter"])
    XCTAssertEqual(try menuKeys(3, 0), ["up", "up", "up", "enter"])
    XCTAssertEqual(try menuKeys(2, 2), ["enter"])
    XCTAssertEqual(try menuKeys(4, 1, enter: false), ["up", "up", "up"])
    XCTAssertThrowsError(try menuKeys(2, -1))
    XCTAssertThrowsError(try menuKeys(-1, 0))
  }

  func testPlanAskThroughJson() {
    let ask = LiveAsk.plan("call", title: "notes-plan", options: ["Approve and execute", "Refine plan"], selected: 1)
    let back = LiveAsk(json: roundTrip(ask.toJson()))!
    XCTAssertEqual(back, ask)
    XCTAssertEqual(back.text, "Plan ready: notes-plan")
    // The extension sends a plan without options; the Mac reads them off the screen.
    let bare = LiveAsk(json: ["kind": "plan", "id": "x", "title": "notes-plan"])!
    XCTAssertTrue(bare.isPlan)
    XCTAssertTrue(bare.options.isEmpty)
  }

  func testPickerThroughJson() {
    let ask = LiveAsk.menu(
      "menu-3", title: "Select model",
      items: [MenuItem(label: "opus", detail: "Anthropic · 200k"), MenuItem(label: "gpt-5", detail: "")],
      selected: 1, filter: true)
    let back = LiveAsk(json: roundTrip(ask.toJson()))!
    XCTAssertEqual(back, ask)
    XCTAssertTrue(back.isMenu)
    XCTAssertEqual(back.text, "Select model")
  }

  // The screen and keys below were read off and tried on Claude Code 2.1.296 in kitty.
  func testClaudeApproval() throws {
    let ask = LiveAsk.approval("t4", tool: "Bash", summary: "touch made-by-fake.txt")
    XCTAssertEqual(flat(try answerKeys(ask, approve: true, agent: .claude)), ["1"])
    XCTAssertEqual(flat(try answerKeys(ask, agent: .claude)), ["esc"])
    let screen = """
       Bash command
       Create a marker file
       touch made-by-fake.txt
       Do you want to proceed?
       ❯ 1. Yes
         2. Yes, and always allow access to /private/tmp/work from this project
         3. No
       Esc to cancel · Tab to amend
      """
    XCTAssertTrue(askOnScreen(ask, screen, agent: .claude))
    XCTAssertFalse(askOnScreen(ask, "❯ say hello\n⏺ Hello.", agent: .claude))
  }
}

final class LiveSummaryTests: XCTestCase {
  func testScreenDiff() {
    func lines(_ from: Int, _ to: Int) -> [String] { (from..<to).map { "line \($0)" } }
    let a = lines(0, 100)
    let b = lines(5, 100) + lines(100, 105)
    let d = ScreenDiff.between(a, b)!
    XCTAssertEqual([d.drop, d.keep, d.tail.count], [5, 95, 5])
    XCTAssertEqual(d.apply(a), b)

    let a2 = lines(0, 50)
    let b2 = lines(0, 45) + ["x", "y"]
    let d2 = ScreenDiff.between(a2, b2)!
    XCTAssertEqual(d2.tail, ["x", "y"])
    XCTAssertEqual(d2.apply(a2), b2)

    XCTAssertNil(ScreenDiff.between(lines(0, 10), lines(50, 60)))
    XCTAssertNil(ScreenDiff.between(lines(0, 100), lines(10, 110))!.apply(lines(0, 20)))
  }

  func testProfileThroughJson() {
    let s = LiveSummary(key: "k", id: "s", title: "", cwd: "/x", epoch: "e", seq: 1, profile: "personal")
    XCTAssertEqual(s.toJson()["profile"], "personal")
    XCTAssertEqual(LiveSummary(json: roundTrip(s.toJson()))?.profile, "personal")
    XCTAssertNil(LiveSummary(key: "k", id: "s", title: "", cwd: "/x", epoch: "e", seq: 1).toJson()["profile"])
    XCTAssertEqual(LiveSummary(json: ["key": "k"])?.profile, "")
    XCTAssertNil(LiveSummary(json: ["id": "no key"]))
  }

  private let commands = [
    LiveCommand(name: "model", description: "Switch model for this session"),
    LiveCommand(name: "new", description: "Start a new session"),
    LiveCommand(name: "compact", description: "Manually compact the session context"),
    LiveCommand(name: "plan-review", description: ""),
    LiveCommand(name: "plan", description: "Toggle plan mode"),
    LiveCommand(name: "skill:Pdf", description: "Read PDFs"),
  ]

  func testCommandsThroughJson() {
    let s = LiveSummary(key: "k", id: "s", title: "", cwd: "/x", epoch: "e", seq: 1, commands: commands)
    XCTAssertEqual(LiveSummary(json: roundTrip(s.toJson()))?.commands, commands)
    XCTAssertEqual(LiveSummary(json: ["key": "k"])?.commands, [])
  }

  func testAtGoesBackUnchanged() {
    // An odd millisecond count survives the round trip through Date.
    let s = LiveSummary(json: ["key": "k", "at": 1_792_670_400_123])!
    XCTAssertEqual(s.toJson()["at"], 1_792_670_400_123)
    XCTAssertEqual(s.at.map(millisecondsSinceEpoch), 1_792_670_400_123)
  }
}

/// omp's plan review as kitty's plain text shows it `width` columns wide:
/// the plan in a rounded box, then the "next step" prompt, the model slider,
/// the options (cursor on `cursor`) and the help line. Rows too wide for the
/// terminal wrap onto the next line, as they do in kitty.
private func planScreen(
  width: Int = 60, cursor: Int = 2, slider: Bool = true, long: Bool = true,
  help: String = "↑/↓ select · ⏎ confirm · ←/→ model · c copy · ⇥ regions · esc cancel"
) -> String {
  let options = [
    "Approve and execute", "Approve and compact context",
    long
      ? "Approve and keep context (~47k / 1m) — then save every draft note as it changes"
      : "Approve and keep context (~47k / 1m)",
    "Refine plan", "Save and quit",
  ]
  let inner = width - 4
  var out = ["╭─ Plan Review \(String(repeating: "─", count: width - 17))╮"]
  func row(_ content: String) {
    // Dart's padRight and substring count UTF-16 code units; every character here is one.
    let padded = content + String(repeating: " ", count: max(0, inner - content.utf16.count))
    let line = Array("│ \(padded) │".utf16)
    var i = 0
    while i < line.count {
      out.append(String(decoding: line[i..<min(i + width, line.count)], as: UTF16.self))
      i += width
    }
  }
  for r in ["# Notes plan", "", "1. Read the notes store", "2. Save drafts on close", ""] { row(r) }
  out.append("├\(String(repeating: "─", count: width - 2))┤")
  row("Plan mode - next step")
  if slider {
    row("continue with  ◂  smol │ default │ slow  ▸")
    row("  ↳ Claude Sonnet 4.5")
  }
  for (i, o) in options.enumerated() { row("\(i == cursor ? "❯" : " ") \(o)") }
  out.append("├\(String(repeating: "─", count: width - 2))┤")
  row(help)
  out.append("╰\(String(repeating: "─", count: width - 2))╯")
  return out.joined(separator: "\n")
}
