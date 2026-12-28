---
title: Character properties
description: Look up the Unicode properties of a character, such as its script, width and category.
tags: [unicode, properties, scripts, emoji]
---

# Character properties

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

## Scripts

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

## Brackets and mirroring

```crystal
paren = UnicodeUtil.bidi_mirroring('(')
paren.glyph                     # => ')'
paren.paired_bracket_type.open? # => true
```

`brackets_match?(expected, actual)` compares closing brackets and treats
canonically equivalent ones as equal. These are the building blocks for a
bidirectional layout; the bidirectional algorithm itself is not included.
