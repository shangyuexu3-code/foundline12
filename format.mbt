// Human-readable, Markdown, and JSON formatters for audit results.

///|
/// Format a citation's normalized target location as `path:start` or `path:start-end`.
pub fn format_citation_target(citation : Citation) -> String {
  match citation.end_line {
    Some(e) => "\{citation.path}:\{citation.start_line}-\{e}"
    None => "\{citation.path}:\{citation.start_line}"
  }
}

///|
fn status_tag(status : VerifyStatus) -> String {
  match status {
    VerifyStatus::Valid => "OK"
    VerifyStatus::MissingFile => "MISSING_FILE"
    VerifyStatus::InvalidRange(_) => "INVALID_RANGE"
    VerifyStatus::OutOfBounds(_) => "OUT_OF_BOUNDS"
    VerifyStatus::ContentMismatch(_) => "CONTENT_MISMATCH"
  }
}

///|
/// Escape a string safely for inclusion inside a JSON double-quoted string literal.
pub fn json_escape(s : String) -> String {
  let buf = StringBuilder()
  for ch in s {
    match ch {
      '"' => buf.write_string("\\\"")
      '\\' => buf.write_string("\\\\")
      '\n' => buf.write_string("\\n")
      '\r' => buf.write_string("\\r")
      '\t' => buf.write_string("\\t")
      c => {
        let code = c.to_int()
        if code < 0x20 {
          buf.write_string("\\u00")
          let hex = "0123456789abcdef".to_array()
          buf.write_char(hex[(code >> 4) & 0xf])
          buf.write_char(hex[code & 0xf])
        } else {
          buf.write_char(c)
        }
      }
    }
  }
  buf.to_string()
}

///|
/// Format verification results as a concise plain-text report suitable for CLI logs.
pub fn format_text_report(results : Array[VerificationResult]) -> String {
  let summary = summarize(results)
  let buf = StringBuilder()
  for r in results {
    let tag = status_tag(r.status)
    let target = format_citation_target(r.citation)
    buf.write_string(
      "[\{tag}] doc line \{r.citation.source_line}: \{target} — \{r.detail}\n",
    )
    match r.snippet {
      Some(snip) => {
        buf.write_string(format_snippet(snip))
        buf.write_char('\n')
      }
      None => ()
    }
  }
  buf.write_string(
    "Summary: \{summary.valid}/\{summary.total} valid, \{summary.missing} missing, \{summary.invalid_range} invalid_range, \{summary.out_of_bounds} out_of_bounds, \{summary.mismatch} mismatch (\{summary.relocated} relocated)",
  )
  buf.to_string()
}

///|
/// Format verification results as a GitHub-flavored Markdown audit table.
pub fn format_markdown_report(results : Array[VerificationResult]) -> String {
  let summary = summarize(results)
  let buf = StringBuilder()
  buf.write_string("## Foundline Citation Audit\n\n")
  buf.write_string("| Doc Line | Status | Reference | Detail |\n")
  buf.write_string("| ---: | :--- | :--- | :--- |\n")
  for r in results {
    let tag = status_tag(r.status)
    let target = format_citation_target(r.citation)
    buf.write_string(
      "| \{r.citation.source_line} | `\{tag}` | `\{target}` | \{r.detail} |\n",
    )
  }
  buf.write_string(
    "\n**Summary:** \{summary.valid}/\{summary.total} valid · \{summary.missing} missing · \{summary.invalid_range} invalid range · \{summary.out_of_bounds} out of bounds · \{summary.mismatch} mismatch · \{summary.relocated} relocated",
  )
  buf.to_string()
}

///|
/// Format verification results as a structured JSON document.
pub fn format_json_report(results : Array[VerificationResult]) -> String {
  let summary = summarize(results)
  let buf = StringBuilder()
  buf.write_string("{\n  \"summary\": {")
  buf.write_string("\"total\": \{summary.total}, ")
  buf.write_string("\"valid\": \{summary.valid}, ")
  buf.write_string("\"missing\": \{summary.missing}, ")
  buf.write_string("\"invalid_range\": \{summary.invalid_range}, ")
  buf.write_string("\"out_of_bounds\": \{summary.out_of_bounds}, ")
  buf.write_string("\"mismatch\": \{summary.mismatch}, ")
  buf.write_string("\"relocated\": \{summary.relocated}},\n")
  buf.write_string("  \"results\": [\n")
  for i = 0; i < results.length(); i = i + 1 {
    let r = results[i]
    let end_json = match r.citation.end_line {
      Some(e) => e.to_string()
      None => "null"
    }
    let reloc_json = match r.relocated_line {
      Some(ln) => ln.to_string()
      None => "null"
    }
    let total_json = match r.total_lines {
      Some(t) => t.to_string()
      None => "null"
    }
    buf.write_string("    {")
    buf.write_string("\"source_line\": \{r.citation.source_line}, ")
    buf.write_string("\"status\": \"\{status_tag(r.status)}\", ")
    buf.write_string("\"path\": \"\{json_escape(r.citation.path)}\", ")
    buf.write_string("\"start_line\": \{r.citation.start_line}, ")
    buf.write_string("\"end_line\": \{end_json}, ")
    buf.write_string("\"total_lines\": \{total_json}, ")
    buf.write_string("\"relocated_line\": \{reloc_json}, ")
    buf.write_string("\"detail\": \"\{json_escape(r.detail)}\"")
    buf.write_string("}")
    if i + 1 < results.length() {
      buf.write_char(',')
    }
    buf.write_char('\n')
  }
  buf.write_string("  ]\n}")
  buf.to_string()
}
