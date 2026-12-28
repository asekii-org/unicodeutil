---
title: Text segmentation
description: Split text into grapheme clusters, words and line break opportunities.
tags: [segmentation, graphemes, words, line-breaks]
---

# Text segmentation

`UnicodeUtil` splits text into grapheme clusters, words and line break
opportunities. Every position is a [byte offset](getting-started.md#offsets-are-bytes),
and every `each_*` method takes a block or returns an
[iterator](getting-started.md#block-or-iterator).

## Grapheme clusters

A grapheme cluster is what a reader sees as one character. It can span several
code points:

```crystal
family = "👨‍👩‍👧"
family.size                            # => 5
UnicodeUtil.each_grapheme(family).size # => 1
```

### Move a cursor

| Method                                 | Result                                 |
|----------------------------------------|----------------------------------------|
| `previous_grapheme_boundary(text, at)` | last boundary before *at*, or 0        |
| `next_grapheme_boundary(text, at)`     | first boundary after *at*, or the size |
| `floor_grapheme_boundary(text, at)`    | *at* if a boundary, else the previous  |
| `ceil_grapheme_boundary(text, at)`     | *at* if a boundary, else the next      |
| `grapheme_boundary?(text, at)`         | whether *at* is a boundary             |

Offsets outside the text are clamped; `grapheme_boundary?` returns `false` for
them.

```crystal
line = "ae\u0301b"

UnicodeUtil.next_grapheme_boundary(line, 1)     # => 4
UnicodeUtil.previous_grapheme_boundary(line, 4) # => 1
UnicodeUtil.grapheme_boundary?(line, 2)         # => false
```

To cut text to a byte limit without splitting a character, round down:

```crystal
def truncate(text : String, limit : Int32) : String
  text.byte_slice(0, UnicodeUtil.floor_grapheme_boundary(text, limit))
end

truncate("ab👍🏽", 6) # => "ab"
```

## Words

`each_word` splits the whole text. Spaces and punctuation are segments of their
own, so filter when you want only words:

```crystal
UnicodeUtil.each_word("Don't stop.").map(&.to_s).to_a # => ["Don't", " ", "stop", "."]

words = UnicodeUtil.each_word("Don't stop.").map(&.to_s).select do |word|
  word.each_char.any?(&.alphanumeric?)
end
words.to_a # => ["Don't", "stop"]
```

Chinese, Japanese and Thai need a dictionary to find words, which this module
does not have. Han characters, for example, become one segment each.

## Line breaks

`each_line_break` returns the offsets where a line may break. It does not mark
which breaks are mandatory, so split at newlines first when they matter.

```crystal
UnicodeUtil.each_line_break("one two-three").to_a # => [0, 4, 8, 13]
```

A simple wrapper that measures lines in [terminal columns](display-width.md):

```crystal
def wrap(text : String, columns : Int32) : Array(String)
  lines = [] of String
  start = fit = 0
  UnicodeUtil.each_line_break(text) do |offset|
    line = text.byte_slice(start, offset - start).rstrip
    if fit > start && UnicodeUtil.display_width(line) > columns
      lines << text.byte_slice(start, fit - start).rstrip
      start = fit
    end
    fit = offset
  end
  lines << text.byte_slice(start).rstrip
end

wrap("the quick brown fox", 10) # => ["the quick", "brown fox"]
```

The options follow CSS:

| Option        | CSS property | Values                                                |
|---------------|--------------|-------------------------------------------------------|
| `strictness`  | `line-break` | `:loose`, `:normal`, `:strict` (default), `:anywhere` |
| `word_option` | `word-break` | `:normal` (default), `:break_all`, `:keep_all`        |
| `ja_zh`       |              | `true` for Chinese or Japanese text; default `false`  |

```crystal
UnicodeUtil.each_line_break("日本語").to_a                         # => [0, 3, 6, 9]
UnicodeUtil.each_line_break("日本語", word_option: :keep_all).to_a # => [0, 9]
UnicodeUtil.each_line_break("abc", word_option: :break_all).to_a   # => [0, 1, 2, 3]
```
