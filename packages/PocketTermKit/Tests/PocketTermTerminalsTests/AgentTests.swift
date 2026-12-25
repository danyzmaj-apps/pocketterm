import PocketTermKit
import XCTest

/// agent.dart: vectors.json's `live.agent`.
final class AgentTests: XCTestCase {
  func testVectorAgents() {
    let v = TermVectors.at("live", "agent")
    let agents = v["agents"]!.array!
    XCTAssertEqual(agents.map { $0["name"]!.string! }, Agent.allCases.map(\.name))
    for a in agents {
      let agent = Agent(rawValue: a["name"]!.string!)!
      XCTAssertEqual(agent.label, a["label"]?.string)
      XCTAssertEqual(agent.command, a["command"]?.string)
      XCTAssertEqual(agent.steers, a["steers"]?.bool)
      XCTAssertEqual(Array(agent.resume.utf16), Array(a["resume"]!.string!.utf16))
      XCTAssertEqual(Array(agent.pickUp.utf16), Array(a["pickUp"]!.string!.utf16))
      for (profile, want) in a["commandIn"]?.object ?? [:] { XCTAssertEqual(agent.commandIn(profile), want.string) }
      for (profile, want) in a["labelIn"]?.object ?? [:] { XCTAssertEqual(agent.labelIn(profile), want.string) }
      for (profile, want) in a["resumeIn"]?.object ?? [:] {
        XCTAssertEqual(Array(agent.resumeIn(profile).utf16), Array(want.string!.utf16))
      }
      for (profile, want) in a["pickUpIn"]?.object ?? [:] {
        XCTAssertEqual(Array(agent.pickUpIn(profile).utf16), Array(want.string!.utf16))
      }
    }
    for c in v["parse"]!.array! {
      XCTAssertEqual(Agent.parse(c["input"]).name, c["agent"]!.string!, TermVectors.note(c))
    }
    for c in v["ofProgram"]!.array! {
      XCTAssertEqual(Agent.ofProgram(c["input"]!.string!)?.name, c["agent"]?.string, TermVectors.note(c))
    }
    for c in v["sessionOfTitle"]!.array! {
      let agent = Agent(rawValue: c["agent"]!.string!)!
      XCTAssertEqual(agent.sessionOfTitle(c["title"]!.string!), c["session"]?.string, c["title"]!.string!)
    }
    for c in v["isOmpProfile"]!.array! {
      XCTAssertEqual(isOmpProfile(c["input"]!.string!), c["ok"]!.bool!, c["input"]!.string!)
    }
    for c in v["ompProfileOfArgs"]!.array! {
      XCTAssertEqual(ompProfileOfArgs(c["args"]!.string!), c["profile"]!.string!, c["args"]!.string!)
    }
  }
}
