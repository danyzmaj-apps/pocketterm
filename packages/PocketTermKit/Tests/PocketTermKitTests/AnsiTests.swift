import XCTest

@testable import PocketTermKit

final class AnsiTests: XCTestCase {
  let c = TermColors.fallback

  private func text(_ spans: [AnsiSpan]) -> String { spans.map(\.text).joined() }

  func testVectorColorsAreTheFallback() {
    let colors = Vectors.section("ansi")["colors"]!
    XCTAssertEqual(c.foreground.hex, colors["foreground"]?.string)
    XCTAssertEqual(c.background.hex, colors["background"]?.string)
    XCTAssertEqual(c.palette.map(\.hex), colors["palette"]?.strings)
    XCTAssertEqual(colors["palette"]?.array?.count, 256)
  }

  func testVectorTermColorsFromJson() throws {
    let v = Vectors.section("ansi")["termColorsFromJson"]!
    let colors = try XCTUnwrap(TermColors(json: v["input"]!.object!))
    XCTAssertEqual(colors.foreground.hex, v["foreground"]?.string)
    XCTAssertEqual(colors.background.hex, v["background"]?.string)
    XCTAssertEqual(colors.palette.map(\.hex), v["palette"]?.strings)
  }

  func testVectorCases() {
    let cases = Vectors.cases("ansi")
    XCTAssertEqual(cases.count, 30)
    for v in cases {
      let note = v["note"]?.string ?? ""
      let got = ansiSpans(v["input"]!.string!, c)
      let want = v["spans"]!.array!
      XCTAssertEqual(got.count, want.count, note)
      for (g, w) in zip(got, want) {
        XCTAssertEqual(g.text, w["text"]?.string, note)
        XCTAssertEqual(g.fg.hex, w["fg"]?.string, note)
        XCTAssertEqual(g.bg?.hex, w["bg"]?.string, note)
        XCTAssertEqual(g.bold, w["bold"]?.bool, note)
        XCTAssertEqual(g.italic, w["italic"]?.bool, note)
        XCTAssertEqual(g.decoration?.rawValue, w["decoration"]?.string, note)
      }
    }
  }

  func testACutOffCsiBeforeALineBreakIsNotTakenAsCutOff() {
    // Dart's `$` matches only at the very end; the line break and what follows stay text.
    XCTAssertEqual(text(ansiSpans("a\u{1b}[1\nb", c)), "a1\nb")
  }

  func testAShortReportedPaletteLeavesTheDefaultColor() {
    let short = TermColors(foreground: c.foreground, background: c.background, palette: [c.palette[0]])
    XCTAssertEqual(ansiSpans("\u{1b}[31mx", short).first?.fg, c.foreground)
  }
}
