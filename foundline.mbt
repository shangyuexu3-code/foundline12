// Foundline: deterministic source-citation parsing, line-range extraction,
// and stale-evidence verification for Markdown docs, code reviews, and AI agents.

///|
/// Syntax family from which a source citation was parsed.
#derive(Eq, Debug)
pub(all) enum CitationFormat {
  Colon
  HashL
  MarkdownLink
  FileUri
}

///|
/// A structured source-code citation extracted from text or Markdown.
#derive(Eq, Debug)
pub(all) struct Citation {
  raw : String
  path : String
  start_line : Int32
  end_line : Int32?
  expected_snippet : String?
  format : CitationFormat
  source_line : Int32
}

///|
/// A single 1-based line inside an extracted snippet.
#derive(Eq, Debug)
pub(all) struct SnippetLine {
  number : Int32
  text : String
  is_match : Bool
}

///|
/// A bounded slice of a file with optional surrounding context lines.
#derive(Eq, Debug)
pub(all) struct Snippet {
  start_line : Int32
  end_line : Int32
  lines : Array[SnippetLine]
}

///|
/// A single literal search hit with its 1-based coordinates and snippet.
#derive(Eq, Debug)
pub(all) struct MatchHit {
  line : Int32
  column : Int32
  text : String
  snippet : Snippet
}

///|
/// Verification outcome for a single citation.
#derive(Eq, Debug)
pub(all) enum VerifyStatus {
  Valid
  MissingFile
  InvalidRange(String)
  OutOfBounds(Int32)
  ContentMismatch(String)
}

///|
/// Full audit record produced by verifying a citation against a file map.
#derive(Eq, Debug)
pub(all) struct VerificationResult {
  citation : Citation
  status : VerifyStatus
  snippet : Snippet?
  total_lines : Int32?
  relocated_line : Int32?
  detail : String
}

///|
/// Aggregate statistics for a batch of citation verification results.
#derive(Eq, Debug)
pub(all) struct AuditSummary {
  total : Int32
  valid : Int32
  missing : Int32
  invalid_range : Int32
  out_of_bounds : Int32
  mismatch : Int32
  relocated : Int32
}

///|
/// Best sliding-window match for a relocated multi-line snippet block.
#derive(Eq, Debug)
pub(all) struct RelocationMatch {
  start_line : Int32
  end_line : Int32
  matched_lines : Int32
  total_lines : Int32
  score_bps : Int32
  distance : Int32
}
