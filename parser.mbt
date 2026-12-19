// Citation parser for Markdown links, file:// URIs, #L ranges, and path:line.

///|
/// Normalize a file path by converting backslashes to `/` and stripping
/// `file:///` and leading `./` prefixes.
pub fn normalize_path(path : String) -> String {
  let trimmed = trim_ascii(path)
  let raw_slashes = StringBuilder()
  for ch in trimmed {
    if ch == '\\' {
      raw_slashes.write_char('/')
    } else {
      raw_slashes.write_char(ch)
    }
  }
  let mut s = raw_slashes.to_string()
  if s.has_prefix("file:///") {
    let chars = s.to_array()
    s = slice_chars(chars, 8, chars.length())
  } else if s.has_prefix("file://") {
    let chars = s.to_array()
    s = slice_chars(chars, 7, chars.length())
  }
  while s.has_prefix("./") {
    let chars = s.to_array()
    s = slice_chars(chars, 2, chars.length())
  }
  s
}

///|
/// Parse a positive or zero decimal integer from `chars[start..]`.
/// Returns `(value, next_index)` if at least one ASCII digit is present.
fn parse_uint_at(chars : Array[Char], start : Int32) -> (Int32, Int32)? {
  let mut i = start
  let mut value = 0
  let mut digits = 0
  while i < chars.length() && is_ascii_digit(chars[i]) {
    let d = chars[i].to_int() - '0'.to_int()
    // Guard against absurdly large line numbers overflowing 32-bit Int.
    if value < 100000000 {
      value = value * 10 + d
    }
    digits += 1
    i += 1
  }
  if digits == 0 {
    None
  } else {
    Some((value, i))
  }
}

///|
fn is_path_char(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') ||
  (ch >= 'A' && ch <= 'Z') ||
  (ch >= '0' && ch <= '9') ||
  ch == '_' ||
  ch == '-' ||
  ch == '.' ||
  ch == '/' ||
  ch == '\\'
}

///|
fn has_path_signal(path : String) -> Bool {
  if path.is_empty() {
    return false
  }
  let lower = to_lower_ascii(path)
  if lower.has_prefix("http://") ||
    lower.has_prefix("https://") ||
    lower.has_prefix("mailto:") {
    return false
  }
  // Avoid matching plain clock times like "12:30" or numeric ratios "3:4".
  let chars = path.to_array()
  let mut has_dot = false
  let mut has_slash = false
  let mut has_letter = false
  for ch in chars {
    if ch == '.' {
      has_dot = true
    } else if ch == '/' || ch == '\\' {
      has_slash = true
    } else if (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') {
      has_letter = true
    }
  }
  has_letter && (has_dot || has_slash)
}

///|
/// Parse optional trailing expected snippet on the same line, supporting:
///   - `=> "expected text"`
///   - ``=> `expected text` ``
fn parse_expected_hint(line : String, from_idx : Int32) -> String? {
  let chars = line.to_array()
  let mut i = from_idx
  while i < chars.length() && is_ascii_space(chars[i]) {
    i += 1
  }
  if i + 1 >= chars.length() || chars[i] != '=' || chars[i + 1] != '>' {
    return None
  }
  i += 2
  while i < chars.length() && is_ascii_space(chars[i]) {
    i += 1
  }
  if i >= chars.length() {
    return None
  }
  let quote = chars[i]
  if quote != '"' && quote != '`' {
    return None
  }
  i += 1
  let buf = StringBuilder()
  while i < chars.length() {
    let ch = chars[i]
    if ch == '\\' && quote == '"' && i + 1 < chars.length() {
      buf.write_char(chars[i + 1])
      i += 2
      continue
    }
    if ch == quote {
      let val = buf.to_string()
      return if val.is_empty() { None } else { Some(val) }
    }
    buf.write_char(ch)
    i += 1
  }
  None
}

///|
/// Try to parse a `#L10` or `#L10-L20` (also `#L10-20`) anchor at `hash_idx`.
fn parse_hash_anchor(
  chars : Array[Char],
  hash_idx : Int32,
) -> (Int32, Int32?, Int32)? {
  if hash_idx + 2 >= chars.length() {
    return None
  }
  if chars[hash_idx] != '#' ||
    (chars[hash_idx + 1] != 'L' && chars[hash_idx + 1] != 'l') {
    return None
  }
  match parse_uint_at(chars, hash_idx + 2) {
    None => None
    Some((start_ln, after_start)) =>
      if after_start < chars.length() && chars[after_start] == '-' {
        let mut range_pos = after_start + 1
        if range_pos < chars.length() &&
          (chars[range_pos] == 'L' || chars[range_pos] == 'l') {
          range_pos += 1
        }
        match parse_uint_at(chars, range_pos) {
          Some((end_ln, after_end)) => Some((start_ln, Some(end_ln), after_end))
          None => Some((start_ln, None, after_start))
        }
      } else {
        Some((start_ln, None, after_start))
      }
  }
}

///|
/// Parse a single Markdown link target `[label](target)` beginning at `open_paren + 1`.
fn parse_single_target(
  target : String,
  raw : String,
  source_line : Int32,
  expected : String?,
  is_md_link : Bool,
) -> Citation? {
  let trimmed = trim_ascii(target)
  let chars = trimmed.to_array()
  let lower = to_lower_ascii(trimmed)
  if lower.has_prefix("http://") || lower.has_prefix("https://") {
    return None
  }
  let is_file_uri = lower.has_prefix("file://")
  // Check for #L anchor first.
  for i = 0; i < chars.length(); i = i + 1 {
    if chars[i] == '#' {
      match parse_hash_anchor(chars, i) {
        Some((start_ln, end_ln, after_anchor)) => {
          if after_anchor != chars.length() {
            return None
          }
          let path_part = slice_chars(chars, 0, i)
          let norm = normalize_path(path_part)
          if !has_path_signal(norm) && !is_file_uri {
            return None
          }
          let fmt = if is_md_link {
            CitationFormat::MarkdownLink
          } else if is_file_uri {
            CitationFormat::FileUri
          } else {
            CitationFormat::HashL
          }
          return Some({
            raw,
            path: norm,
            start_line: start_ln,
            end_line: end_ln,
            expected_snippet: expected,
            format: fmt,
            source_line,
          })
        }
        None => ()
      }
    }
  }
  // Fall back to trailing :line or :start-end or :line:col (preserve Windows drive C:).
  let mut colon_idx = -1
  let start_scan = if chars.length() >= 3 && chars[1] == ':' { 2 } else { 0 }
  for i = chars.length() - 1; i >= start_scan; i = i - 1 {
    if chars[i] == ':' {
      colon_idx = i
      // Check if previous segment is also digits (line:col)
      if i > start_scan {
        let mut k = i - 1
        let mut prev_digits = 0
        while k >= start_scan && is_ascii_digit(chars[k]) {
          prev_digits += 1
          k -= 1
        }
        if prev_digits > 0 && k >= start_scan && chars[k] == ':' {
          colon_idx = k
        }
      }
      break
    }
  }
  if colon_idx <= 0 {
    return None
  }
  match parse_uint_at(chars, colon_idx + 1) {
    None => None
    Some((start_ln, after_start)) => {
      let mut end_ln : Int32? = None
      if after_start < chars.length() && chars[after_start] == '-' {
        match parse_uint_at(chars, after_start + 1) {
          Some((e, after_end)) =>
            if after_end == chars.length() {
              end_ln = Some(e)
            } else {
              return None
            }
          None => return None
        }
      } else if after_start < chars.length() && chars[after_start] == ':' {
        // Accept path:line:col and drop column.
        match parse_uint_at(chars, after_start + 1) {
          Some((_, after_col)) => if after_col != chars.length() { return None }
          None => return None
        }
      } else if after_start != chars.length() {
        return None
      }
      let path_part = slice_chars(chars, 0, colon_idx)
      let norm = normalize_path(path_part)
      if !has_path_signal(norm) && !is_file_uri {
        return None
      }
      let fmt = if is_md_link {
        CitationFormat::MarkdownLink
      } else if is_file_uri {
        CitationFormat::FileUri
      } else {
        CitationFormat::Colon
      }
      Some({
        raw,
        path: norm,
        start_line: start_ln,
        end_line: end_ln,
        expected_snippet: expected,
        format: fmt,
        source_line,
      })
    }
  }
}

///|
/// Parse all source citations from plain text or Markdown documents.
///
/// Supported forms:
/// - `src/app.mbt:12` / `src/app.mbt:12-20` / `src/app.mbt:12:4`
/// - `src/app.mbt#L12` / `src/app.mbt#L12-L20`
/// - `file:///repo/src/app.mbt#L12-L20`
/// - `[label](src/app.mbt#L12-L20)`
/// - Optional trailing expectation: ``=> `fn main` `` or `=> "fn main"`
pub fn parse_citations(text : String) -> Array[Citation] {
  let lines = split_lines(text)
  let results : Array[Citation] = []
  for line_idx = 0; line_idx < lines.length(); line_idx = line_idx + 1 {
    let line = lines[line_idx]
    let source_line = line_idx + 1
    let chars = line.to_array()
    let mut i = 0
    while i < chars.length() {
      // 1. Markdown link: [label](target)
      if chars[i] == '[' {
        let mut close_bracket = -1
        for k = i + 1; k < chars.length(); k = k + 1 {
          if chars[k] == ']' {
            close_bracket = k
            break
          }
        }
        if close_bracket > i &&
          close_bracket + 1 < chars.length() &&
          chars[close_bracket + 1] == '(' {
          let mut close_paren = -1
          for k = close_bracket + 2; k < chars.length(); k = k + 1 {
            if chars[k] == ')' {
              close_paren = k
              break
            }
          }
          if close_paren > close_bracket + 1 {
            let target = slice_chars(chars, close_bracket + 2, close_paren)
            let raw = slice_chars(chars, i, close_paren + 1)
            let hint = parse_expected_hint(line, close_paren + 1)
            match parse_single_target(target, raw, source_line, hint, true) {
              Some(cit) => {
                results.push(cit)
                i = close_paren + 1
                continue
              }
              None => ()
            }
          }
        }
      }
      // 2. Skip http:// or https:// URLs completely so port numbers aren't parsed.
      if i + 7 <= chars.length() {
        let probe8 = if i + 8 <= chars.length() {
          to_lower_ascii(slice_chars(chars, i, i + 8))
        } else {
          ""
        }
        let probe7 = to_lower_ascii(slice_chars(chars, i, i + 7))
        if probe8 == "https://" || probe7 == "http://" {
          while i < chars.length() &&
                !is_ascii_space(chars[i]) &&
                chars[i] != ')' &&
                chars[i] != ']' &&
                chars[i] != '>' {
            i += 1
          }
          continue
        }
      }
      // 3. file:// URI
      if i + 7 <= chars.length() &&
        to_lower_ascii(slice_chars(chars, i, i + 7)) == "file://" {
        let start = i
        while i < chars.length() &&
              !is_ascii_space(chars[i]) &&
              chars[i] != ')' &&
              chars[i] != ']' &&
              chars[i] != ',' &&
              chars[i] != ';' &&
              chars[i] != '`' &&
              chars[i] != '>' {
          i += 1
        }
        let raw = slice_chars(chars, start, i)
        let hint = parse_expected_hint(line, i)
        match parse_single_target(raw, raw, source_line, hint, false) {
          Some(cit) => {
            results.push(cit)
            continue
          }
          None => ()
        }
        continue
      }
      // 4. Bare path with #L or :line / :start-end (supports Windows C:/...).
      let is_win_drive = i + 2 < chars.length() &&
        (
          (chars[i] >= 'a' && chars[i] <= 'z') ||
          (chars[i] >= 'A' && chars[i] <= 'Z')
        ) &&
        chars[i + 1] == ':' &&
        (chars[i + 2] == '/' || chars[i + 2] == '\\')
      if is_path_char(chars[i]) || is_win_drive {
        let start = i
        if is_win_drive {
          i += 3
        }
        while i < chars.length() && is_path_char(chars[i]) {
          i += 1
        }
        if i < chars.length() && chars[i] == '#' {
          match parse_hash_anchor(chars, i) {
            Some((_, _, after_anchor)) => {
              let raw = slice_chars(chars, start, after_anchor)
              let hint = parse_expected_hint(line, after_anchor)
              match parse_single_target(raw, raw, source_line, hint, false) {
                Some(cit) => {
                  results.push(cit)
                  i = after_anchor
                  continue
                }
                None => ()
              }
            }
            None => ()
          }
        } else if i < chars.length() && chars[i] == ':' {
          match parse_uint_at(chars, i + 1) {
            Some((_, after_first)) => {
              let mut end_pos = after_first
              if after_first < chars.length() &&
                (chars[after_first] == '-' || chars[after_first] == ':') {
                match parse_uint_at(chars, after_first + 1) {
                  Some((_, after_second)) => end_pos = after_second
                  None => ()
                }
              }
              let raw = slice_chars(chars, start, end_pos)
              let hint = parse_expected_hint(line, end_pos)
              match parse_single_target(raw, raw, source_line, hint, false) {
                Some(cit) => {
                  results.push(cit)
                  i = end_pos
                  continue
                }
                None => ()
              }
            }
            None => ()
          }
        }
        continue
      }
      i += 1
    }
  }
  results
}

///|
/// Deduplicate citations by `(path, start_line, end_line, expected_snippet)`
/// while preserving the order of first appearance.
pub fn dedupe_citations(citations : Array[Citation]) -> Array[Citation] {
  let seen : Map[String, Bool] = Map([])
  let out : Array[Citation] = []
  for cit in citations {
    let end_key = match cit.end_line {
      Some(e) => e.to_string()
      None => ""
    }
    let exp_key = match cit.expected_snippet {
      Some(s) => s
      None => ""
    }
    let key = "\{cit.path}|\{cit.start_line}|\{end_key}|\{exp_key}"
    match seen.get(key) {
      Some(_) => ()
      None => {
        seen[key] = true
        out.push(cit)
      }
    }
  }
  out
}
