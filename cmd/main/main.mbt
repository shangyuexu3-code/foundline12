///|
/// Reproducible CLI demonstration of Foundline's parsing, verification,
/// relocation, search, and report formatting pipeline.
fn main {
  let files : Map[String, String] = Map([
    (
      "src/auth.mbt", "pub fn check_token(token : String) -> Bool {\n  if token.is_empty() {\n    return false\n  }\n  // Verify prefix before trusting caller identity.\n  token.has_prefix(\"tok_\")\n}\n",
    ),
    (
      "src/server.mbt", "pub fn start(port : Int) -> String {\n  let safe_port = if port <= 0 { 8080 } else { port }\n  \"listening on \" + safe_port.to_string()\n}\n",
    ),
  ])

  let doc = [
    "# Architecture Review Notes", "", "1. Entry point validates token: src/auth.mbt:1-3 => `pub fn check_token`",
    "2. Prefix check drifted after edit: [auth prefix](src/auth.mbt#L2) => `token.has_prefix(\"tok_\")`",
    "3. Out-of-bounds citation: file:///src/server.mbt#L20-L25", "4. Inverted range bug: src/server.mbt:4-2",
    "5. Missing file citation: src/removed.mbt:1", "6. Ignored URL and timestamp: https://example.com:8080/docs at 12:30",
  ].join("\n")

  println("=== Foundline v0.1.0 Demo ===")
  println("")
  let (results, _summary) = @foundline.audit_document(doc, files, context=1)

  println("--- Text Report ---")
  println(@foundline.format_text_report(results))
  println("")

  println("--- Markdown Report ---")
  println(@foundline.format_markdown_report(results))
  println("")

  println("--- JSON Report ---")
  println(@foundline.format_json_report(results))
  println("")

  println("--- GitHub Actions Annotations ---")
  println(
    @foundline.format_github_annotations(
      results,
      document_uri="docs/architecture-review.md",
    ),
  )
  println("")

  println("--- SARIF v2.1.0 Report ---")
  println(
    @foundline.format_sarif_report(
      results,
      document_uri="docs/architecture-review.md",
    ),
  )
  println("")

  println("--- Fresh Search Hits for `has_prefix` in src/auth.mbt ---")
  let hits = @foundline.find_lines(
    files["src/auth.mbt"],
    "has_prefix",
    context=1,
  )
  for hit in hits {
    println("Found at src/auth.mbt:\{hit.line} (col \{hit.column})")
    println(@foundline.format_snippet(hit.snippet))
  }
}
