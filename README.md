# Foundline

> **Pure MoonBit source-citation parser, line-range snippet extractor, and stale-evidence verifier for Markdown docs, code reviews, and AI coding agents.**
>
> 纯 MoonBit 实现的源码引用解析、行号片段提取与失效引用校验库及 CLI 演示工具（零外部依赖，兼容 `wasm` / `wasm-gc` / `js` 目标）。

[![License: Apache-2.0](https://img.shields.io/badge/License-Apache--2.0-blue.svg)](LICENSE)

## Why Foundline? / 为什么做 Foundline？

AI coding agents, architecture specs, and code reviews constantly cite source locations such as `src/auth.mbt:12-20`, `[handler](src/http.mbt#L30-L35)`, or `file:///repo/main.mbt#L7`. As code evolves, these line references silently drift out of range or point to the wrong lines.

**Foundline** turns those citations into structured, verifiable evidence:

- **Multi-format parsing (`parser.mbt`)**: Parses `path:line`, `path:start-end`, `path:line:col`, `path#L10-L20`, Markdown links `[label](path#L10-L20)`, `file:///` URIs, and Windows paths (`C:\proj\file.mbt:12:4`) while ignoring `http(s)://` URL ports and clock times (`12:30`).
- **Optional drift hints**: Supports inline expectation hints such as ``src/auth.mbt:2 => `token.has_prefix("tok_")` `` or `=> "..."`.
- **Line engine & fingerprinting (`lines.mbt`)**: CRLF/CR/LF normalization, 1-based line indexing without phantom trailing lines, deterministic 64-bit FNV-1a trimmed-line fingerprints, context-aware snippet extraction, and literal line search (`find_lines`).
- **Smart verification & relocation (`verify.mbt`)**: Detects `Valid`, `MissingFile`, `InvalidRange`, `OutOfBounds`, and `ContentMismatch`, and attempts to relocate moved snippets using fingerprint + substring matching (exact, then case-insensitive fallback).
- **Multiple report formats (`format.mbt`)**: Outputs plain-text audit logs with aligned match gutters, GitHub-flavored Markdown tables, and properly escaped JSON reports.
- **Zero external dependencies**: Built strictly on MoonBit's standard library for fast compilation and portability across targets.

## Quick Start / 快速开始

```bash
# Run the full test suite (blackbox + whitebox tests)
moon test

# Run tests on JavaScript and Wasm-GC targets
moon test --target js
moon test --target wasm-gc

# Run the reproducible CLI demo
moon run cmd/main

# Format & regenerate package interface (.mbti)
moon fmt
moon info
```

## Example Output / 运行示例

Running `moon run cmd/main` audits a sample review document containing valid, drifted, out-of-bounds, inverted, and missing citations (plus an ignored HTTPS URL and timestamp):

```text
[OK] doc line 3: src/auth.mbt:1-3 — Verified line range and expected snippet
> 1 | pub fn check_token(token : String) -> Bool {
> 2 |   if token.is_empty() {
> 3 |     return false
  4 |   }
[CONTENT_MISMATCH] doc line 4: src/auth.mbt:2 — Expected snippet moved to line 6 (suggested: src/auth.mbt:6)
  1 | pub fn check_token(token : String) -> Bool {
> 2 |   if token.is_empty() {
  3 |     return false
[OUT_OF_BOUNDS] doc line 5: src/server.mbt:20-25 — Range 20-25 exceeds file length (4 lines)
[INVALID_RANGE] doc line 6: src/server.mbt:4-2 — Invalid line range: end line (2) is less than start line (4)
[MISSING_FILE] doc line 7: src/removed.mbt:1 — Referenced file not found: src/removed.mbt
Summary: 1/5 valid, 1 missing, 1 invalid_range, 1 out_of_bounds, 1 mismatch (1 relocated)
```

## Public API Overview / 核心 API

| Module | Functions | Purpose |
| :--- | :--- | :--- |
| `foundline.mbt` | `CitationFormat`, `Citation`, `Snippet`, `MatchHit`, `VerifyStatus`, `VerificationResult`, `AuditSummary`, `RelocationMatch` | Core public data types |
| `lines.mbt` | `normalize_newlines`, `split_lines`, `trim_ascii`, `to_lower_ascii`, `fingerprint_line`, `extract_snippet`, `format_snippet`, `find_lines` | Text indexing, hashing, snippet slicing, and literal search |
| `parser.mbt` | `normalize_path`, `parse_citations`, `dedupe_citations` | Structured multi-format citation parser |
| `verify.mbt` | `relocate_block`, `verify_citation`, `verify_citations`, `audit_document`, `summarize` | Verification engine with single-line and multi-line sliding-window relocation |
| `format.mbt` | `format_citation_target`, `format_text_report`, `format_markdown_report`, `format_json_report`, `format_sarif_report`, `format_github_annotations`, `json_escape` | Plain-text, Markdown, JSON, SARIF v2.1.0, and GitHub Actions annotation formatters |

## Usage in MoonBit / 库调用示例

```moonbit
let files : Map[String, String] = Map([
  ("src/core.mbt", "fn init() {}\nlet version = 1\nfn run() {\n  println(version)\n}\n"),
])
let doc = "ok: src/core.mbt:3-5 => `fn run()`\nmoved: src/core.mbt:2 => `println(version)`"
let (results, summary) = @foundline.audit_document(doc, files, context=0)
println(@foundline.format_markdown_report(results))
// summary.valid == 1, summary.mismatch == 1, summary.relocated == 1
```

## Project Layout / 目录结构

```text
foundline/
├── moon.mod              # Module manifest (Apache-2.0, zero external deps)
├── moon.pkg              # Root library package config
├── foundline.mbt         # Public data types
├── lines.mbt             # Line normalization, FNV-1a fingerprinting, snippet & search
├── parser.mbt            # Multi-format citation parser & deduplicator
├── verify.mbt            # Verification engine & relocation suggestions
├── format.mbt            # Text, Markdown, and JSON report formatters
├── pkg.generated.mbti    # Formal public package interface
├── foundline_test.mbt    # Blackbox integration tests
├── foundline_wbtest.mbt  # Whitebox unit & edge-case tests
├── cmd/main/             # Runnable CLI demo package
└── .github/workflows/    # CI check workflow
```

## Roadmap / 后续计划

- [x] Multi-line exact block relocation scoring (sliding window over FNV-1a line hashes) (`relocate_block`, `RelocationMatch`)
- [ ] Optional CLI argument parser (`--format text|md|json`, `--context N`, `--strict`)
- [x] GitHub Action / SARIF annotation output for CI PR checks (`format_sarif_report`, `format_github_annotations`)

## License

Licensed under the [Apache-2.0 License](LICENSE).
