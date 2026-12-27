// Blackbox tests exercising the public `@foundline` API.

///|
test "parse_citations handles mixed formats and skips urls and times" {
  let doc = [
    "See src/app.mbt:12-20 and docs/guide.md#L5.", "Link: [handler](src/http.mbt#L30-L35) => `fn handle`",
    "URI: file:///C:/repo/src/main.mbt#L7", "Ignore https://example.com:8080/path and http://localhost:3000 at 14:45.",
  ].join("\n")
  let refs = @foundline.parse_citations(doc)
  assert_eq(refs.length(), 4)

  assert_eq(refs[0].path, "src/app.mbt")
  assert_eq(refs[0].start_line, 12)
  assert_eq(refs[0].end_line, Some(20))
  assert_eq(refs[0].format, @foundline.CitationFormat::Colon)
  assert_eq(refs[0].source_line, 1)

  assert_eq(refs[1].path, "docs/guide.md")
  assert_eq(refs[1].start_line, 5)
  assert_eq(refs[1].end_line, None)
  assert_eq(refs[1].format, @foundline.CitationFormat::HashL)

  assert_eq(refs[2].path, "src/http.mbt")
  assert_eq(refs[2].start_line, 30)
  assert_eq(refs[2].end_line, Some(35))
  assert_eq(refs[2].expected_snippet, Some("fn handle"))
  assert_eq(refs[2].format, @foundline.CitationFormat::MarkdownLink)

  assert_eq(refs[3].path, "C:/repo/src/main.mbt")
  assert_eq(refs[3].start_line, 7)
  assert_eq(refs[3].format, @foundline.CitationFormat::FileUri)
}

///|
test "dedupe_citations preserves first occurrence" {
  let doc = [
    "First: src/a.mbt:10-12", "Repeat: src/a.mbt#L10-L12", "Different range: src/a.mbt:10-14",
    "With hint: src/a.mbt:10-12 => \"alpha\"",
  ].join("\n")
  let deduped = @foundline.dedupe_citations(@foundline.parse_citations(doc))
  assert_eq(deduped.length(), 3)
  assert_eq(deduped[0].source_line, 1)
  assert_eq(deduped[1].source_line, 3)
  assert_eq(deduped[2].source_line, 4)
}

///|
test "audit_document verifies valid, relocated, out-of-bounds, invalid, and missing refs" {
  let files : Map[String, String] = Map([
    (
      "src/core.mbt", "fn init() {}\nlet version = 1\n// comment\nfn run() {\n  println(version)\n}\n",
    ),
  ])
  let doc = [
    "ok: src/core.mbt:4-6 => `fn run()`", "moved: src/core.mbt:2 => \"println(version)\"",
    "oob: src/core.mbt:10-12", "bad: src/core.mbt:5-2", "miss: src/gone.mbt:1",
  ].join("\n")
  let (results, summary) = @foundline.audit_document(doc, files, context=0)
  assert_eq(summary.total, 5)
  assert_eq(summary.valid, 1)
  assert_eq(summary.mismatch, 1)
  assert_eq(summary.out_of_bounds, 1)
  assert_eq(summary.invalid_range, 1)
  assert_eq(summary.missing, 1)
  assert_eq(summary.relocated, 1)
  assert_eq(results[1].relocated_line, Some(5))
  assert_true(results[0].status is @foundline.VerifyStatus::Valid)
  assert_true(results[1].status is @foundline.VerifyStatus::ContentMismatch(_))
  assert_true(results[2].status is @foundline.VerifyStatus::OutOfBounds(6))
  assert_true(results[3].status is @foundline.VerifyStatus::InvalidRange(_))
  assert_true(results[4].status is @foundline.VerifyStatus::MissingFile)
}

///|
test "extract_snippet and format_snippet render aligned match gutters" {
  let code = "line1\nline2\nline3\nline4\nline5\n"
  match @foundline.extract_snippet(code, 3, 3, context=1) {
    Ok(snip) => {
      assert_eq(snip.start_line, 2)
      assert_eq(snip.end_line, 4)
      assert_eq(snip.lines.length(), 3)
      assert_eq(
        @foundline.format_snippet(snip),
        "  2 | line2\n> 3 | line3\n  4 | line4",
      )
    }
    Err(e) => fail("unexpected error: \{e}")
  }
}

///|
test "find_lines supports case sensitivity and 1-based column positions" {
  let code = "Alpha beta\ngamma ALPHA\ndelta\n"
  let cs = @foundline.find_lines(code, "ALPHA", case_sensitive=true)
  assert_eq(cs.length(), 1)
  assert_eq(cs[0].line, 2)
  assert_eq(cs[0].column, 7)

  let ci = @foundline.find_lines(code, "alpha", case_sensitive=false)
  assert_eq(ci.length(), 2)
  assert_eq(ci[0].line, 1)
  assert_eq(ci[0].column, 1)
  assert_eq(ci[1].line, 2)
  assert_eq(ci[1].column, 7)
}

///|
test "format_json_report and format_markdown_report include summary and escaped paths" {
  let files : Map[String, String] = Map([("src/x.mbt", "let a = \"hi\"\n")])
  let (results, _) = @foundline.audit_document(
    "ref: src/x.mbt:1 => \"let a = \\\"hi\\\"\"", files,
  )
  let md = @foundline.format_markdown_report(results)
  assert_true(md.contains("## Foundline Citation Audit"))
  assert_true(md.contains("`OK`"))
  assert_true(md.contains("1/1 valid"))

  let json = @foundline.format_json_report(results)
  assert_true(json.contains("\"valid\": 1"))
  assert_true(json.contains("\"status\": \"OK\""))
  assert_true(json.contains("\"path\": \"src/x.mbt\""))
}

///|
test "format_sarif_report emits valid SARIF 2.1.0 with rules and relatedLocations" {
  let files : Map[String, String] = Map([
    ("src/core.mbt", "fn init() {}\nlet v = 1\nfn run() {}\n"),
  ])
  let doc = [
    "ok: src/core.mbt:1 => `fn init()`", "moved: src/core.mbt:1 => `fn run()`", "missing: src/none.mbt:1",
    "bad: src/core.mbt:3-1", "oob: src/core.mbt:99",
  ].join("\n")
  let (results, _) = @foundline.audit_document(doc, files, context=0)
  let sarif = @foundline.format_sarif_report(
    results,
    document_uri="docs/review.md",
  )
  assert_true(sarif.contains("\"version\": \"2.1.0\""))
  assert_true(sarif.contains("\"ruleId\": \"FL004\""))
  assert_true(sarif.contains("\"level\": \"warning\""))
  assert_true(sarif.contains("\"ruleId\": \"FL001\""))
  assert_true(sarif.contains("\"ruleId\": \"FL002\""))
  assert_true(sarif.contains("\"ruleId\": \"FL003\""))
  assert_true(sarif.contains("\"uri\": \"docs/review.md\""))
  assert_true(sarif.contains("\"relatedLocations\""))
  assert_true(sarif.contains("\"startLine\": 3"))
  // Valid citations must not be emitted as SARIF failures.
  assert_false(sarif.contains("FL000"))
}

///|
test "format_github_annotations outputs warning for relocated drift and error otherwise" {
  let files : Map[String, String] = Map([("src/core.mbt", "line1\nneedle\n")])
  let doc = "ok: src/core.mbt:1\ndrift: src/core.mbt:1 => `needle`\nmiss: src/gone.mbt:2"
  let (results, _) = @foundline.audit_document(doc, files, context=0)
  let ann = @foundline.format_github_annotations(
    results,
    document_uri="docs\\audit.md",
  )
  assert_true(
    ann.contains(
      "::warning file=docs/audit.md,line=2,title=Foundline FL004 (CONTENT_MISMATCH)::",
    ),
  )
  assert_true(
    ann.contains(
      "::error file=docs/audit.md,line=3,title=Foundline FL001 (MISSING_FILE)::",
    ),
  )
  // Valid-only audit yields empty annotation output.
  let (ok_res, _) = @foundline.audit_document("ok: src/core.mbt:1", files)
  assert_eq(@foundline.format_github_annotations(ok_res), "")
}

///|
test "relocate_block finds moved exact and partially-edited multi-line blocks" {
  let content = [
    "// header", "// banner", "pub fn compute(x : Int) -> Int {", "  let doubled = x * 2",
    "  doubled + 1", "}", "let tail = 0",
  ].join("\n")

  // Exact block shifted from line 1 to line 3
  let exact_block = "pub fn compute(x : Int) -> Int {\n  let doubled = x * 2\n  doubled + 1\n}"
  match @foundline.relocate_block(content, exact_block, 1) {
    Some(m) => {
      assert_eq(m.start_line, 3)
      assert_eq(m.end_line, 6)
      assert_eq(m.matched_lines, 4)
      assert_eq(m.total_lines, 4)
      assert_eq(m.score_bps, 10000)
      assert_eq(m.distance, 2)
    }
    None => fail("expected exact multi-line relocation match")
  }

  // Partially edited block (2 of 3 lines still match = 6666 bps >= 6000)
  let edited_block = "pub fn compute(x : Int) -> Int {\n  let doubled = x * 3\n  doubled + 1"
  match @foundline.relocate_block(content, edited_block, 1) {
    Some(m) => {
      assert_eq(m.start_line, 3)
      assert_eq(m.end_line, 5)
      assert_eq(m.matched_lines, 2)
      assert_eq(m.total_lines, 3)
      assert_eq(m.score_bps, 6666)
    }
    None => fail("expected partial multi-line relocation match")
  }

  // Below threshold (only 1 of 3 lines matches = 3333 bps < 6000)
  let unrelated = "fn nope() {\n  let doubled = x * 2\n  return 999"
  assert_eq(@foundline.relocate_block(content, unrelated, 1), None)
}

///|
test "relocate_block breaks ties by closest distance to original_start" {
  let content = [
    "fn alpha() {", "  return 1", "}", "// gap", "// gap", "// gap", "fn alpha() {",
    "  return 1", "}",
  ].join("\n")
  let block = "fn alpha() {\n  return 1\n}"
  match @foundline.relocate_block(content, block, 8) {
    Some(m) => {
      assert_eq(m.start_line, 7)
      assert_eq(m.end_line, 9)
      assert_eq(m.distance, 1)
    }
    None => fail("expected closest tie-break match")
  }
}

///|
test "verify_citation integrates multi-line block relocation on drift" {
  let files : Map[String, String] = Map([
    (
      "src/calc.mbt", "// license\n// author\nfn add(a : Int, b : Int) -> Int {\n  a + b\n}\n",
    ),
  ])
  let cit : @foundline.Citation = {
    raw: "src/calc.mbt:1-3",
    path: "src/calc.mbt",
    start_line: 1,
    end_line: Some(3),
    expected_snippet: Some("fn add(a : Int, b : Int) -> Int {\n  a + b\n}"),
    format: @foundline.CitationFormat::Colon,
    source_line: 1,
  }
  let res = @foundline.verify_citation(cit, files, context=0)
  assert_true(res.status is @foundline.VerifyStatus::ContentMismatch(_))
  assert_eq(res.relocated_line, Some(3))
}
