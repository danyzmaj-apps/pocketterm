import Foundation
import PocketTermKit
import XCTest

/// The platform-neutral half of terminal.dart: vectors.json's `terminal`
/// section and the model round trips of `live.models`.
final class TerminalModelTests: XCTestCase {
  // ------------------------------------------------------------ vectors

  func testVectorWindowOfTerm() {
    let cases = TermVectors.cases("terminal", "windowOfTerm")
    XCTAssertFalse(cases.isEmpty)
    for c in cases {
      XCTAssertEqual(windowOfTerm(c["term"]?.object), c["window"]?.string, TermVectors.note(c))
    }
  }

  func testVectorTmuxSocketName() {
    for c in TermVectors.cases("terminal", "tmuxSocketName") {
      XCTAssertEqual(tmuxSocketName(c["name"]!.string!), c["ok"]!.bool!, c["name"]!.string!)
    }
  }

  func testVectorKeyBytes() {
    for c in TermVectors.cases("terminal", "keyBytes") {
      let name = c["name"]!.string!
      if let error = c["error"]?.string {
        XCTAssertThrowsError(try keyBytes(name), name) { XCTAssertEqual(($0 as? TerminalException)?.message, error) }
      } else {
        let bytes = try? keyBytes(name)
        XCTAssertEqual(bytes, c["bytes"]?.string, name)
        XCTAssertEqual(bytes.map { Data($0.utf8).map { String(format: "%02x", $0) }.joined() }, c["hex"]?.string, name)
      }
    }
  }

  func testVectorKeyRunsAndPhoneKeys() throws {
    for c in TermVectors.cases("terminal", "keyRuns") {
      XCTAssertEqual(try keyRuns(c["names"]!.strings!), c["runs"]!.strings!, TermVectors.note(c))
    }
    XCTAssertEqual(phoneKeys, Set(TermVectors.at("terminal", "phoneKeys").strings!))
  }

  func testVectorTextChunks() {
    for c in TermVectors.cases("terminal", "textChunks") {
      let chunks = textChunks(c["text"]!.string!, c["maxBytes"]!.int!)
      // By code units: Swift's == would take é and e + U+0301 for one.
      XCTAssertEqual(chunks.map { Array($0.utf16) }, c["chunks"]!.strings!.map { Array($0.utf16) }, TermVectors.note(c))
    }
  }

  func testVectorCleanTitle() {
    let v = TermVectors.at("terminal", "cleanTitle")
    XCTAssertEqual(titleRunes, v["titleRunes"]?.int)
    for c in v["cases"]!.array! {
      XCTAssertEqual(Array(cleanTitle(c["input"]!.string!).utf16), Array(c["title"]!.string!.utf16), TermVectors.note(c))
    }
  }

  func testVectorScreenLines() {
    let v = TermVectors.at("terminal", "screenLines")
    XCTAssertEqual(historyBytes, v["historyBytes"]?.int)
    for c in v["cases"]!.array! {
      XCTAssertEqual(
        screenLines(c["input"]!.string!).map { Array($0.utf16) }, c["lines"]!.strings!.map { Array($0.utf16) },
        TermVectors.note(c))
    }
    for c in v["long"]!.array! {
      let lines = screenLines(TermVectors.text(c["input"])!)
      let want = c["lines"]!.array!
      XCTAssertEqual(lines.count, want.count, TermVectors.note(c))
      for (line, w) in zip(lines, want) {
        if let s = w.string {
          XCTAssertEqual(Array(line.utf16), Array(s.utf16), TermVectors.note(c))
        } else {
          XCTAssertTrue(TermVectors.matches(line, summary: w), TermVectors.note(c))
        }
      }
    }
  }

  func testVectorProcesses() {
    let v = TermVectors.at("terminal", "processes")
    let input = v["parsePs"]!["input"]!.string!
    let procs = parsePs(input)
    let want = v["parsePs"]!["procs"]!.array!
    XCTAssertEqual(procs.count, want.count)
    for (p, w) in zip(procs, want) {
      XCTAssertEqual(p.pid, w["pid"]?.int)
      XCTAssertEqual(p.ppid, w["ppid"]?.int)
      XCTAssertEqual(p.pgid, w["pgid"]?.int)
      XCTAssertEqual(p.tpgid, w["tpgid"]?.int)
      XCTAssertEqual(p.tty, w["tty"]?.string)
      XCTAssertEqual(p.stat, w["stat"]?.string)
      XCTAssertEqual(p.args, w["args"]?.string)
      XCTAssertEqual(p.program, w["program"]?.string)
    }
    for c in v["foreground"]!.array! {
      XCTAssertEqual(Procs(procs).foreground(c["tty"]!.string!)?.pid, c["pid"]?.int, c["tty"]!.string!)
    }
    for c in v["parseLsofCwd"]!.array! {
      let want = Dictionary(uniqueKeysWithValues: c["cwds"]!.object!.map { (Int($0.key)!, $0.value.string!) })
      XCTAssertEqual(parseLsofCwd(c["input"]!.string!), want, TermVectors.note(c))
    }
    for c in v["programOf"]!.array! {
      XCTAssertEqual(programOf(c["args"]!.string!), c["program"]!.string!, c["args"]!.string!)
    }
    for c in v["programOfTitle"]!.array! {
      XCTAssertEqual(programOfTitle(c["title"]!.string!), c["program"]!.string!, c["title"]!.string!)
    }
    for c in v["utf8Locale"]!.array! {
      let env = c["env"]!.object!.mapValues { $0.string! }
      XCTAssertEqual(utf8Locale(env), c["add"]!.object!.mapValues { $0.string! }, "\(env)")
    }
  }

  func testVectorShellQuote() {
    for c in TermVectors.cases("terminal", "shellQuote") {
      XCTAssertEqual(shellQuote(c["input"]!.string!), c["quoted"]!.string!)
    }
  }

  func testVectorCaps() {
    let v = TermVectors.at("terminal", "caps")
    XCTAssertEqual(TermCap.allCases.map(\.name), v["all"]!.strings!)
    XCTAssertEqual(TermCap.allCases.filter(allCaps.contains).map(\.name), v["allCaps"]!.strings!)
    XCTAssertEqual(TermState.allCases.map(\.name), v["termStates"]!.strings!)
    for p in v["placement"]!.array! {
      XCTAssertEqual(Placement(rawValue: p["name"]!.string!)?.describe, p["describe"]!.string!)
    }
    XCTAssertEqual(Placement.allCases.map(\.name), v["placement"]!.array!.map { $0["name"]!.string! })
  }

  func testVectorModels() {
    let models = TermVectors.at("live", "models")
    let windows = models["TermWindow"]!.array!
    XCTAssertFalse(windows.isEmpty)
    for c in windows {
      let w = TermWindow.fromJson(c["input"]!.object!)
      XCTAssertEqual(w.map { JSON.object($0.toJson()) }, c["output"], TermVectors.note(c))
      if let agent = c["agent"] { XCTAssertEqual(w?.agent?.name, agent.string, TermVectors.note(c)) }
    }
    for c in models["TermStatus"]!.array! {
      XCTAssertEqual(JSON.object(TermStatus(json: c["input"]!.object!).toJson()), c["output"], TermVectors.note(c))
    }
    for c in models["AgentIntegration"]!.array! {
      let input = c["input"]!
      // "null" stands for a value that isn't a map.
      let parsed = AgentIntegration.parseAll(input.string == "null" ? .null : input)
      XCTAssertEqual(JSON.object(AgentIntegration.toJsonAll(parsed)), c["output"], TermVectors.note(c))
    }
  }
}
