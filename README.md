# UnicodeUtil

Unicode 18.0.0 character properties, normalization, text segmentation and terminal column widths for Crystal, without dependencies.

## Installation

Add the shard to `shard.yml`:

```yaml
dependencies:
  unicodeutil:
    github: asekii-org/unicodeutil
```

## Usage

```crystal
require "unicodeutil"

UnicodeUtil.script('я')     # => UnicodeUtil::Script::Cyrillic
UnicodeUtil.xid_start?('é') # => true
UnicodeUtil.emoji?('👍')    # => true

UnicodeUtil.to_nfc("e\u0301")    # => "é"
UnicodeUtil.to_nfd("é").bytesize # => 3

UnicodeUtil.each_grapheme("🇫🇷é").map(&.to_s).to_a # => ["🇫🇷", "é"]
UnicodeUtil.each_word("Hi, you").map(&.to_s).to_a # => ["Hi", ",", " ", "you"]
UnicodeUtil.each_line_break("one two").to_a       # => [0, 4, 7]
UnicodeUtil.display_width("日本語")               # => 6
UnicodeUtil::Cells.of("\e[1m日本語\e[0m")          # => 6
```

- Properties: `properties(char)` looks up all properties once; each one also has a direct form such as `script(char)` or `emoji?(char)`. `script_extensions`, `bidi_mirroring` and `canonical_bracket` cover the remaining data.
- Normalization: `to_nfc` and `to_nfd` return the same `String` when it is already normalized. Both also append to an `IO`.
- Segmentation: `each_grapheme`, `each_word` and `each_line_break`, plus `each_grapheme_boundary` and `each_word_boundary`. Each takes a block or returns an `Iterator`.
- Cursor movement: `previous_grapheme_boundary`, `next_grapheme_boundary`, `floor_grapheme_boundary` and `ceil_grapheme_boundary` work from any byte offset.
- Line breaks: `strictness`, `word_option` and `ja_zh` follow the CSS `line-break` and `word-break` properties.
- Display width: terminal columns. Tabs and control characters count 0, and ANSI escape sequences are not stripped.
- Terminal cells: widths and clusters as a terminal places them, with kitty's rules, ambiguous width by policy and escape sequences skipped.

Every position is a byte offset. A byte that is not part of valid UTF-8 counts as one U+FFFD character of width 1. `UnicodeUtil::Cells` counts one per ill-formed sequence instead.

## Guides

- [Getting started](guides/getting-started.md): byte offsets, blocks and iterators, invalid UTF-8
- [Text segmentation](guides/segmentation.md): grapheme clusters, cursor movement, words, line breaks
- [Display width](guides/display-width.md): terminal columns
- [Terminal cells](guides/terminal-cells.md): placing text on a terminal grid
- [Normalization](guides/normalization.md): NFC, NFD, composition
- [Character properties](guides/character-properties.md): categories, scripts, emoji, brackets

## Data tables

`src/unicodeutil/enums.cr` and `src/unicodeutil/tables.cr` are generated from the Unicode Character Database by `tools/gen-unicode-tables.py`. Do not edit them by hand. To regenerate them, download the [Unicode 18.0.0 data files](https://www.unicode.org/Public/18.0.0/) and run:

```sh
python3 tools/gen-unicode-tables.py --ucd-dir UCD_DIR
```

`--verify` checks the existing files instead of writing them.

## Development

```sh
crystal spec
crystal run --release bench/all.cr                        # every benchmark
crystal run --release bench/unicodeutil/grapheme_bench.cr # one topic
bench/allocations.sh nfc                                  # allocations by call site, needs `shards install` and ruby
```
