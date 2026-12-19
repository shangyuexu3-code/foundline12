# Foundline

Pure MoonBit source-citation parser, line-range snippet extractor, and stale-evidence verifier for Markdown docs, code reviews, and AI coding agents.

See [`README.md`](README.md) for full bilingual documentation and usage examples.

## Executable Example

```mbt check
test "readme example" {
  let files : Map[String, String] = Map([
    (
      "src/core.mbt",
      "fn init() {}\nlet version = 1\nfn run() {\n  println(version)\n}\n",
    ),
  ])
  let doc = "ok: src/core.mbt:3-5 => `fn run()`\nmoved: src/core.mbt:2 => `println(version)`"
  let (results, summary) = @foundline.audit_document(doc, files, context=0)
  assert_eq(summary.valid, 1)
  assert_eq(summary.mismatch, 1)
  assert_eq(summary.relocated, 1)
  assert_eq(results[1].relocated_line, Some(4))
}
```
