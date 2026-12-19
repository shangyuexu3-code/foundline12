// Line indexing, normalization, hashing, snippet extraction, and literal search.

///|
/// Normalize CRLF (`\r\n`) and lone CR (`\r`) line endings to LF (`\n`).
pub fn normalize_newlines(text : String) -> String {
  let chars = text.to_array()
  let buf = StringBuilder()
  let mut i = 0
  while i < chars.length() {
    let ch = chars[i]
    if ch == '\r' {
      buf.write_char('\n')
      if i + 1 < chars.length() && chars[i + 1] == '\n' {
        i += 2
        continue
      }
    } else {
      buf.write_char(ch)
    }
    i += 1
  }
  buf.to_string()
}

///|
/// Split text into logical lines without a phantom trailing empty line when the
/// input ends with a newline. Returns an empty array for empty input.
pub fn split_lines(text : String) -> Array[String] {
  if text.is_empty() {
    return []
  }
  let normalized = normalize_newlines(text)
  let chars = normalized.to_array()
  let lines : Array[String] = []
  let mut buf = StringBuilder()
  let mut i = 0
  while i < chars.length() {
    let ch = chars[i]
    if ch == '\n' {
      lines.push(buf.to_string())
      buf = StringBuilder()
    } else {
      buf.write_char(ch)
    }
    i += 1
  }
  // Only push the final buffer if text did not end with '\n'.
  if chars[chars.length() - 1] != '\n' {
    lines.push(buf.to_string())
  }
  lines
}

///|
/// Trim ASCII whitespace (space, tab, CR, LF) from both ends of a string.
pub fn trim_ascii(text : String) -> String {
  let chars = text.to_array()
  let mut start = 0
  let mut end = chars.length()
  while start < end && is_ascii_space(chars[start]) {
    start += 1
  }
  while end > start && is_ascii_space(chars[end - 1]) {
    end -= 1
  }
  slice_chars(chars, start, end)
}

///|
fn is_ascii_space(ch : Char) -> Bool {
  ch == ' ' || ch == '\t' || ch == '\r' || ch == '\n'
}

///|
fn is_ascii_digit(ch : Char) -> Bool {
  ch >= '0' && ch <= '9'
}

///|
fn to_lower_ascii_char(ch : Char) -> Char {
  if ch >= 'A' && ch <= 'Z' {
    (ch.to_int() + 32).unsafe_to_char()
  } else {
    ch
  }
}

///|
/// Convert ASCII uppercase letters to lowercase while leaving other chars intact.
pub fn to_lower_ascii(text : String) -> String {
  let buf = StringBuilder()
  for ch in text {
    buf.write_char(to_lower_ascii_char(ch))
  }
  buf.to_string()
}

///|
fn slice_chars(chars : Array[Char], start : Int32, end : Int32) -> String {
  let s = if start < 0 { 0 } else { start }
  let e = if end > chars.length() { chars.length() } else { end }
  if s >= e {
    return ""
  }
  let buf = StringBuilder()
  for i = s; i < e; i = i + 1 {
    buf.write_char(chars[i])
  }
  buf.to_string()
}

///|
fn find_substring_index(
  haystack : String,
  needle : String,
  case_sensitive : Bool,
) -> Int32? {
  if needle.is_empty() {
    return Some(0)
  }
  let h_src = if case_sensitive { haystack } else { to_lower_ascii(haystack) }
  let n_src = if case_sensitive { needle } else { to_lower_ascii(needle) }
  let h = h_src.to_array()
  let n = n_src.to_array()
  if n.length() > h.length() {
    return None
  }
  let limit = h.length() - n.length()
  for i = 0; i <= limit; i = i + 1 {
    let mut matched = true
    for j = 0; j < n.length(); j = j + 1 {
      if h[i + j] != n[j] {
        matched = false
        break
      }
    }
    if matched {
      return Some(i)
    }
  }
  None
}

///|
/// Compute a deterministic 64-bit FNV-1a fingerprint over trimmed line content.
pub fn fingerprint_line(line : String) -> UInt64 {
  let normalized = trim_ascii(line)
  let mut hash : UInt64 = 14695981039346656037UL
  let prime : UInt64 = 1099511628211UL
  for ch in normalized {
    hash = hash ^ ch.to_int().to_uint64()
    hash = hash * prime
  }
  hash
}

///|
/// Extract a 1-based inclusive line range with optional surrounding context.
pub fn extract_snippet(
  content : String,
  start_line : Int32,
  end_line : Int32,
  context~ : Int32 = 0,
) -> Result[Snippet, String] {
  if start_line <= 0 || end_line <= 0 {
    return Err("line numbers must be >= 1")
  }
  if end_line < start_line {
    return Err("end_line (\{end_line}) is less than start_line (\{start_line})")
  }
  let lines = split_lines(content)
  let total = lines.length()
  if total == 0 {
    return Err("file is empty (0 lines)")
  }
  if start_line > total || end_line > total {
    return Err(
      "line range \{start_line}-\{end_line} exceeds file length (\{total})",
    )
  }
  let ctx = if context < 0 { 0 } else { context }
  let from = if start_line - ctx < 1 { 1 } else { start_line - ctx }
  let to = if end_line + ctx > total { total } else { end_line + ctx }
  let out : Array[SnippetLine] = []
  for ln = from; ln <= to; ln = ln + 1 {
    out.push({
      number: ln,
      text: lines[ln - 1],
      is_match: ln >= start_line && ln <= end_line,
    })
  }
  Ok({ start_line: from, end_line: to, lines: out, })
}

///|
/// Render a snippet with right-aligned 1-based line numbers and `>` match markers.
pub fn format_snippet(snippet : Snippet) -> String {
  let width = snippet.end_line.to_string().length()
  let buf = StringBuilder()
  for i = 0; i < snippet.lines.length(); i = i + 1 {
    let item = snippet.lines[i]
    let marker = if item.is_match { ">" } else { " " }
    let num_str = item.number.to_string()
    let pad = width - num_str.length()
    buf.write_string(marker)
    buf.write_char(' ')
    for p = 0; p < pad; p = p + 1 {
      buf.write_char(' ')
    }
    buf.write_string(num_str)
    buf.write_string(" | ")
    buf.write_string(item.text)
    if i + 1 < snippet.lines.length() {
      buf.write_char('\n')
    }
  }
  buf.to_string()
}

///|
/// Search for a literal substring across lines and return 1-based hits with context.
pub fn find_lines(
  content : String,
  query : String,
  case_sensitive~ : Bool = true,
  context~ : Int32 = 0,
) -> Array[MatchHit] {
  if query.is_empty() {
    return []
  }
  let lines = split_lines(content)
  let total = lines.length()
  let ctx = if context < 0 { 0 } else { context }
  let hits : Array[MatchHit] = []
  for i = 0; i < total; i = i + 1 {
    let line_text = lines[i]
    match find_substring_index(line_text, query, case_sensitive) {
      Some(col_zero) => {
        let ln = i + 1
        let from = if ln - ctx < 1 { 1 } else { ln - ctx }
        let to = if ln + ctx > total { total } else { ln + ctx }
        let snip_lines : Array[SnippetLine] = []
        for s = from; s <= to; s = s + 1 {
          snip_lines.push({ number: s, text: lines[s - 1], is_match: s == ln, })
        }
        hits.push({
          line: ln,
          column: col_zero + 1,
          text: line_text,
          snippet: { start_line: from, end_line: to, lines: snip_lines, },
        })
      }
      None => ()
    }
  }
  hits
}
