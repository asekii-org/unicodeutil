# UnicodeUtil

`UnicodeUtil` provides Unicode 17.0.0 character properties, text
segmentation, terminal column widths and normalization.

```crystal
require "unicodeutil"

UnicodeUtil::UNICODE_VERSION                                # => "17.0.0"
UnicodeUtil.each_grapheme("e\u0301a").map(&.to_s).to_a.size # => 2
```

| Task                                        | Start with                                 |
|---------------------------------------------|--------------------------------------------|
| Count or cut what readers see as characters | [`each_grapheme`](#grapheme-clusters)      |
| Move a cursor                               | [`next_grapheme_boundary`](#move-a-cursor) |
| Find words                                  | [`each_word`](#words)                      |
| Wrap lines                                  | [`each_line_break`](#line-breaks)          |
| Measure text in terminal columns            | [`display_width`](#display-width)          |
| Compare text from different sources         | [`to_nfc`](#normalization)                 |
| Classify a character                        | [`properties`](#character-properties)      |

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

A simple wrapper that measures lines in terminal columns:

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

## Display width

`display_width` returns the number of terminal columns a text takes:

```crystal
UnicodeUtil.display_width("naïve")  # => 5
UnicodeUtil.display_width("日本語") # => 6
UnicodeUtil.display_width("👩‍💻")     # => 2
```

A grapheme cluster has a width too. This cuts a text to a number of columns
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

## Normalization

The same text can be stored in different ways. Normalize both sides before you
compare them:

```crystal
composed = "\u00e9"
decomposed = "e\u0301"

composed == decomposed                     # => false
composed == UnicodeUtil.to_nfc(decomposed) # => true
UnicodeUtil.to_nfd(composed) == decomposed # => true
```

`to_nfc` composes and suits storage and comparison. `to_nfd` decomposes, which
helps when you process marks separately:

```crystal
plain = UnicodeUtil.to_nfd("Crème brûlée").each_char.reject do |char|
  UnicodeUtil.general_category(char).mark?
end
plain.join # => "Creme brulee"
```

Text that is already normalized is returned as the same `String` object. Both
methods also take an `IO` and append to it; what the `IO` already holds is not
normalized with the new text.

For single characters there are `canonical_decomposition`, `compose` and
`canonical_combining_class`. A decomposition is one step deep:

```crystal
UnicodeUtil.canonical_decomposition('é') == {'e', '\u0301'} # => true
UnicodeUtil.compose('e', '\u0301')                          # => 'é'
UnicodeUtil.compose('e', 'x')                               # => nil
UnicodeUtil.canonical_combining_class('\u0301')             # => 230
```

Compatibility forms (NFKC, NFKD) and case folding are not provided.

## Character properties

Each property has its own method. When you need several for one character, call
`properties` once and read them from the result:

```crystal
UnicodeUtil.emoji?('👍') # => true

han = UnicodeUtil.properties('漢')
han.script.han?            # => true
han.east_asian_width.wide? # => true
han.general_category.mark? # => false
```

- Values: `script`, `general_category`, `east_asian_width`, `bidi_class`,
  `line_break_class`, `word_break`, `grapheme_cluster_break`,
  `indic_conjunct_break`
- Emoji: `emoji?`, `emoji_presentation?`, `emoji_modifier?`,
  `emoji_modifier_base?`, `extended_pictographic?`, `regional_indicator?`,
  `variation_selector?`
- Identifiers: `xid_start?`, `xid_continue?`, `id_start?`, `id_continue?`
- Direction: `bidi_mirrored?`

`emoji?` is true for the digits, `#` and `*`, because they start keycap
sequences. Use `emoji_presentation?` to find characters shown as emoji by
default.

### Scripts

Some characters are used by several scripts. `script` gives one value;
`script_extensions` gives all of them:

```crystal
script = UnicodeUtil::Script::Hiragana

UnicodeUtil.script('ー').common?            # => true
UnicodeUtil.script_extension?('ー', script) # => true
UnicodeUtil.script('ひ').iso15924           # => "Hira"
```

`Script#neutral?` is true for common, inherited and unknown characters, which
take the script of the text around them. `Script#cjk?` covers Han, Hiragana,
Katakana, Hangul and Bopomofo.

### Brackets and mirroring

```crystal
paren = UnicodeUtil.bidi_mirroring('(')
paren.glyph                     # => ')'
paren.paired_bracket_type.open? # => true
```

`brackets_match?(expected, actual)` compares closing brackets and treats
canonically equivalent ones as equal. These are the building blocks for a
bidirectional layout; the bidirectional algorithm itself is not included.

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
