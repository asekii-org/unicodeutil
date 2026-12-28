---
title: Getting started
description: Find the method for a task, and learn how offsets, iterators and invalid UTF-8 work.
tags: [unicode, offsets, iterators, utf-8]
---

# Getting started

`UnicodeUtil` provides Unicode 18.0.0 character properties, text
segmentation, terminal column widths and normalization.

```crystal
require "unicodeutil"

UnicodeUtil::UNICODE_VERSION                                # => "18.0.0"
UnicodeUtil.each_grapheme("e\u0301a").map(&.to_s).to_a.size # => 2
```

| Task                                        | Start with                                                |
|---------------------------------------------|-----------------------------------------------------------|
| Count or cut what readers see as characters | [`each_grapheme`](segmentation.md#grapheme-clusters)      |
| Move a cursor                               | [`next_grapheme_boundary`](segmentation.md#move-a-cursor) |
| Find words                                  | [`each_word`](segmentation.md#words)                      |
| Wrap lines                                  | [`each_line_break`](segmentation.md#line-breaks)          |
| Measure text in terminal columns            | [`display_width`](display-width.md)                       |
| Place text on a terminal grid               | [`Cells`](terminal-cells.md)                              |
| Compare text from different sources         | [`to_nfc`](normalization.md)                              |
| Classify a character                        | [`properties`](character-properties.md)                   |

## Offsets are bytes

Every position is a byte offset into the string, not a character index. Cut
text with `byte_slice`, never with `text[i]`:

```crystal
text = "né!"
offsets = UnicodeUtil.each_grapheme_boundary(text).to_a
offsets                                              # => [0, 1, 3, 4]
text.byte_slice(offsets[1], offsets[2] - offsets[1]) # => "é"
```

Boundaries include 0 and the text size. Empty text has the single boundary 0.

## Block or iterator

Every `each_*` method has two forms. The block form allocates no iterator. The
iterator form composes with `Iterator` methods, which are lazy: finish with
`to_a`, `size` or similar.

```crystal
UnicodeUtil.each_word("one two") { |word| puts word }

UnicodeUtil.each_word("one two").map(&.bytesize).to_a # => [3, 1, 3]
```

`each_grapheme` and `each_word` yield a `Segment`, a view of the original
string. It has `byte_offset`, `bytesize` and `to_slice`, compares with strings,
and copies text only when you call `to_s`.

## Invalid UTF-8

Every method accepts any string. Each byte that is not part of valid UTF-8
counts as one U+FFFD that is one byte wide, so offsets stay correct:

```crystal
broken = String.new(Bytes[0x61, 0xff, 0x62])

UnicodeUtil.each_grapheme_boundary(broken).to_a        # => [0, 1, 2, 3]
UnicodeUtil.to_nfc(broken).to_slice == broken.to_slice # => true
```

Normalization keeps such bytes as they are, and nothing composes or reorders
across them.

[`Cells`](terminal-cells.md) counts differently: one U+FFFD per ill-formed
sequence, not per byte, as terminals do.
