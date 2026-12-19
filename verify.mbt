// Citation verification, relocation heuristic, and document auditing.

///|
fn lookup_file(files : Map[String, String], raw_path : String) -> String? {
  let target = normalize_path(raw_path)
  match files.get(target) {
    Some(content) => Some(content)
    None => {
      // Fallback: match after normalizing map keys as well.
      for k, v in files {
        if normalize_path(k) == target {
          return Some(v)
        }
      }
      None
    }
  }
}

///|
/// Search for the closest line matching `expected` (exact trimmed, then
/// substring, then case-insensitive substring). Returns a 1-based line number.
fn find_relocated_line(
  lines : Array[String],
  expected : String,
  original_line : Int32,
) -> Int32? {
  let needle = trim_ascii(expected)
  if needle.is_empty() {
    return None
  }
  let needle_fp = fingerprint_line(needle)
  let mut best_line : Int32? = None
  let mut best_dist = 2147483647
  // Pass 1: exact trimmed line fingerprint match.
  for i = 0; i < lines.length(); i = i + 1 {
    if fingerprint_line(lines[i]) == needle_fp && trim_ascii(lines[i]) == needle {
      let ln = i + 1
      let dist = if ln > original_line {
        ln - original_line
      } else {
        original_line - ln
      }
      if dist < best_dist {
        best_dist = dist
        best_line = Some(ln)
      }
    }
  }
  match best_line {
    Some(_) => return best_line
    None => ()
  }
  // Pass 2: case-sensitive substring match.
  for i = 0; i < lines.length(); i = i + 1 {
    match find_substring_index(lines[i], needle, true) {
      Some(_) => {
        let ln = i + 1
        let dist = if ln > original_line {
          ln - original_line
        } else {
          original_line - ln
        }
        if dist < best_dist {
          best_dist = dist
          best_line = Some(ln)
        }
      }
      None => ()
    }
  }
  match best_line {
    Some(_) => return best_line
    None => ()
  }
  // Pass 3: case-insensitive substring match.
  for i = 0; i < lines.length(); i = i + 1 {
    match find_substring_index(lines[i], needle, false) {
      Some(_) => {
        let ln = i + 1
        let dist = if ln > original_line {
          ln - original_line
        } else {
          original_line - ln
        }
        if dist < best_dist {
          best_dist = dist
          best_line = Some(ln)
        }
      }
      None => ()
    }
  }
  best_line
}

///|
/// Verify a single citation against an in-memory map of normalized file paths
/// to file contents.
pub fn verify_citation(
  citation : Citation,
  files : Map[String, String],
  context~ : Int32 = 1,
) -> VerificationResult {
  let start_ln = citation.start_line
  let end_ln = match citation.end_line {
    Some(e) => e
    None => start_ln
  }
  if start_ln <= 0 || end_ln <= 0 {
    return {
      citation,
      status: VerifyStatus::InvalidRange("line numbers must be >= 1"),
      snippet: None,
      total_lines: None,
      relocated_line: None,
      detail: "Invalid line range: line numbers must be >= 1",
    }
  }
  if end_ln < start_ln {
    let msg = "end line (\{end_ln}) is less than start line (\{start_ln})"
    return {
      citation,
      status: VerifyStatus::InvalidRange(msg),
      snippet: None,
      total_lines: None,
      relocated_line: None,
      detail: "Invalid line range: \{msg}",
    }
  }
  match lookup_file(files, citation.path) {
    None =>
      {
        citation,
        status: VerifyStatus::MissingFile,
        snippet: None,
        total_lines: None,
        relocated_line: None,
        detail: "Referenced file not found: \{citation.path}",
      }
    Some(content) => {
      let lines = split_lines(content)
      let total = lines.length()
      if start_ln > total || end_ln > total {
        let relocated = match citation.expected_snippet {
          Some(exp) => find_relocated_line(lines, exp, start_ln)
          None => None
        }
        let hint = match relocated {
          Some(ln) => "; relocated match found at line \{ln}"
          None => ""
        }
        return {
          citation,
          status: VerifyStatus::OutOfBounds(total),
          snippet: None,
          total_lines: Some(total),
          relocated_line: relocated,
          detail: "Range \{start_ln}-\{end_ln} exceeds file length (\{total} lines)\{hint}",
        }
      }
      let snippet = match extract_snippet(content, start_ln, end_ln, context~) {
        Ok(s) => Some(s)
        Err(_) => None
      }
      match citation.expected_snippet {
        None =>
          {
            citation,
            status: VerifyStatus::Valid,
            snippet,
            total_lines: Some(total),
            relocated_line: None,
            detail: "Verified within \{total} lines",
          }
        Some(expected) => {
          let buf = StringBuilder()
          for ln = start_ln; ln <= end_ln; ln = ln + 1 {
            buf.write_string(lines[ln - 1])
            if ln < end_ln {
              buf.write_char('\n')
            }
          }
          let window_text = buf.to_string()
          match find_substring_index(window_text, expected, true) {
            Some(_) =>
              {
                citation,
                status: VerifyStatus::Valid,
                snippet,
                total_lines: Some(total),
                relocated_line: None,
                detail: "Verified line range and expected snippet",
              }
            None => {
              let relocated = find_relocated_line(lines, expected, start_ln)
              let hint = match relocated {
                Some(ln) =>
                  "Expected snippet moved to line \{ln} (suggested: \{citation.path}:\{ln})"
                None => "Expected snippet not found anywhere in file"
              }
              {
                citation,
                status: VerifyStatus::ContentMismatch(expected),
                snippet,
                total_lines: Some(total),
                relocated_line: relocated,
                detail: hint,
              }
            }
          }
        }
      }
    }
  }
}

///|
/// Verify an array of citations in order.
pub fn verify_citations(
  citations : Array[Citation],
  files : Map[String, String],
  context~ : Int32 = 1,
) -> Array[VerificationResult] {
  let out : Array[VerificationResult] = []
  for cit in citations {
    out.push(verify_citation(cit, files, context~))
  }
  out
}

///|
/// Compute aggregate pass/fail counts from verification results.
pub fn summarize(results : Array[VerificationResult]) -> AuditSummary {
  let mut valid = 0
  let mut missing = 0
  let mut invalid_range = 0
  let mut out_of_bounds = 0
  let mut mismatch = 0
  let mut relocated = 0
  for r in results {
    match r.status {
      VerifyStatus::Valid => valid += 1
      VerifyStatus::MissingFile => missing += 1
      VerifyStatus::InvalidRange(_) => invalid_range += 1
      VerifyStatus::OutOfBounds(_) => out_of_bounds += 1
      VerifyStatus::ContentMismatch(_) => mismatch += 1
    }
    match r.relocated_line {
      Some(_) => relocated += 1
      None => ()
    }
  }
  {
    total: results.length(),
    valid,
    missing,
    invalid_range,
    out_of_bounds,
    mismatch,
    relocated,
  }
}

///|
/// Parse all citations from a document, verify them against `files`, and return
/// both the detailed results and the summary counters.
pub fn audit_document(
  doc : String,
  files : Map[String, String],
  context~ : Int32 = 1,
) -> (Array[VerificationResult], AuditSummary) {
  let citations = parse_citations(doc)
  let results = verify_citations(citations, files, context~)
  (results, summarize(results))
}
