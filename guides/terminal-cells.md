---
title: Terminal cells
description: Measure text the way the kitty terminal places it on its grid.
tags: [terminal, cells, width, kitty]
---

# Terminal cells

`UnicodeUtil::Cells` measures text the way a terminal places it on its grid,
with the width rules of the kitty terminal. Use it when positions must match
what a terminal shows: a terminal emulator, an editor or a table in a TUI.

```crystal
alias Cells = UnicodeUtil::Cells

Cells.of('漢')                            # => 2
Cells.of("e\u{0301}")                     # => 1
Cells.of("\u{1F469}\u{200D}\u{1F4BB} ok") # => 5
Cells.of("\e[1mbold\e[0m")                # => 4
```

`of` takes a character, an integer code point, a `String`, `Bytes`, or a
collection of characters or code points.

## Cells or display width

|                       | `Cells.of`                             | [`display_width`](display-width.md) |
|-----------------------|----------------------------------------|-------------------------------------|
| Width of a cluster    | that of its first character, at most 2 | sum of its characters               |
| Ambiguous characters  | 1 or 2, by policy                      | 1                                   |
| ANSI escape sequences | no cells                               | counted as text                     |
| Ill-formed UTF-8      | one U+FFFD per ill-formed sequence     | one U+FFFD per byte                 |

A variation selector and a few marks change the width of the cluster they
join: `"\u{2764}"` takes 1 cell, `"\u{2764}\u{FE0F}"` takes 2.

## Clusters

`each_cluster` yields the byte offset, size and width of each cluster. The
clusters cover the text without gaps.

```crystal
Cells.each_cluster("a\u{1F44D}\u{1F3FD}") do |offset, size, width|
  puts "#{offset} #{size} #{width}"
end
# 0 1 1
# 1 8 2
```

For a collection of characters or code points, offset and size count its
elements instead of bytes.

## Policy

A `Policy` holds the choices terminals differ in. Pass it as the last argument.

| Option      | Default | Meaning                                            |
|-------------|---------|----------------------------------------------------|
| `ambiguous` | `1`     | cells of an East Asian ambiguous character, 1 or 2 |
| `graphemes` | `true`  | place a grapheme cluster as one unit               |
| `escapes`   | `true`  | give escape sequences no cells                     |

```crystal
Cells.of("±", Cells::Policy.new(ambiguous: 2))                              # => 2
Cells.of("\u{1F469}\u{200D}\u{1F4BB}", Cells::Policy.new(graphemes: false)) # => 4
Cells.of("\e[1mbold\e[0m", Cells::Policy.new(escapes: false))               # => 10
```

`Policy.new` raises `ArgumentError` when *ambiguous* is neither 1 nor 2.

## Placing one character at a time

A `Placer` receives code points as they arrive and tells where each one goes.

```crystal
placer = Cells::Placer.new

placer.put('e')        # => Start
placer.put('\u{0301}') # => Join
placer.put('\u{2764}') # => Start
placer.width           # => 1
placer.put('\u{FE0F}') # => Join
placer.width           # => 2
```

- `Start`: the character opens a cluster. `width` is its number of cells.
- `Join`: it belongs to the open cluster. `width` may have changed.
- `Skip`: it is discarded.

Call `reset` when the next character must not join the last one, for example
after the cursor moved. A `Placer` does not recognize escape sequences: pass it
only the text between them.
