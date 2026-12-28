---
title: Display width
description: Count the terminal columns a text takes, and cut it without splitting a character.
tags: [width, columns, graphemes]
---

# Display width

`display_width` returns the number of terminal columns a text takes:

```crystal
UnicodeUtil.display_width("naïve")  # => 5
UnicodeUtil.display_width("日本語") # => 6
UnicodeUtil.display_width("👩‍💻")     # => 2
```

A [grapheme cluster](segmentation.md#grapheme-clusters) has a width too. This cuts a text to a number of columns
without splitting a character:

```crystal
def truncate_columns(text : String, columns : Int32) : String
  used = 0
  UnicodeUtil.each_grapheme(text) do |cluster|
    used += cluster.display_width
    return text.byte_slice(0, cluster.byte_offset) if used > columns
  end
  text
end

truncate_columns("日本語", 5) # => "日本"
```

| Text                                           | Columns |
|------------------------------------------------|---------|
| East Asian wide and fullwidth characters       | 2       |
| Emoji sequences                                | 2       |
| Combining marks and other invisible characters | 0       |
| Tabs, newlines and other control characters    | 0       |
| Ambiguous width, such as `§`                   | 1       |
| An invalid byte                                | 1       |

Expand tabs and remove ANSI escape sequences before measuring: only the escape
character itself counts 0, the rest of the sequence counts as text. Terminals
differ on some emoji, so the result can be off by a column there.

To match a terminal's own placement, with escape sequences skipped, use
[`UnicodeUtil::Cells`](terminal-cells.md).
