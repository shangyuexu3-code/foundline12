// Whitebox unit tests covering internal edge cases and helpers.

///|
test "normalize_newlines and split_lines handle CRLF, CR, and trailing LF" {
  assert_eq(normalize_newlines("a\r\nb\rc\n"), "a\nb\nc\n")
  assert_eq(split_lines(""), [])
  assert_eq(split_lines("a\nb\n"), ["a", "b"])
  assert_eq(split_lines("a\r\nb\rc"), ["a", "b", "c"])
  assert_eq(split_lines("\n"), [""])
}

///|
test "normalize_path handles backslashes, dot-slash, and file URIs" {
  assert_eq(normalize_path("./src\\app.mbt"), "src/app.mbt")
  assert_eq(normalize_path("file:///repo/src/app.mbt"), "repo/src/app.mbt")
  assert_eq(normalize_path("  ././a/b.mbt  "), "a/b.mbt")
}

///|
test "fingerprint_line ignores surrounding ASCII whitespace and is deterministic" {
  assert_eq(fingerprint_line("   fn main {   "), fingerprint_line("fn main {"))
  assert_true(fingerprint_line("fn a {}") != fingerprint_line("fn b {}"))
}

///|
test "json_escape escapes control chars, quotes, and backslashes" {
  assert_eq(json_escape("a\"b\\c\nd\te\r"), "a\\\"b\\\\c\\nd\\te\\r")
}

///|
test "parse_citations supports Windows paths and line:col syntax" {
  let doc = "Check C:\\proj\\src\\main.mbt:12:4 and ./lib/util.mbt:8-9"
  let refs = parse_citations(doc)
  assert_eq(refs.length(), 2)
  assert_eq(refs[0].path, "C:/proj/src/main.mbt")
  assert_eq(refs[0].start_line, 12)
  assert_eq(refs[0].end_line, None)
  assert_eq(refs[1].path, "lib/util.mbt")
  assert_eq(refs[1].start_line, 8)
  assert_eq(refs[1].end_line, Some(9))
}

///|
test "extract_snippet rejects invalid ranges and empty files" {
  assert_true(extract_snippet("a\nb\n", 0, 1) is Err(_))
  assert_true(extract_snippet("a\nb\n", 3, 2) is Err(_))
  assert_true(extract_snippet("", 1, 1) is Err(_))
  assert_true(extract_snippet("a\nb\n", 1, 5) is Err(_))
}

///|
test "verify_citation handles CJK lines cleanly" {
  let files : Map[String, String] = Map([
    ("docs/zh.md", "标题\n这里是关键说明\n结尾\n"),
  ])
  let refs = parse_citations("docs/zh.md:2 => `关键说明`")
  assert_eq(refs.length(), 1)
  let res = verify_citation(refs[0], files, context=0)
  assert_true(res.status is VerifyStatus::Valid)
}

///|
test "out_of_bounds citation still attempts relocation when hint exists" {
  let files : Map[String, String] = Map([
    ("src/a.mbt", "line1\nlet target = 42\nline3\n"),
  ])
  let refs = parse_citations("src/a.mbt:99 => `let target = 42`")
  let res = verify_citation(refs[0], files)
  assert_true(res.status is VerifyStatus::OutOfBounds(3))
  assert_eq(res.relocated_line, Some(2))
}
