---
title: Normalization
description: Normalize text before comparing it, so that equal text compares as equal.
tags: [normalization, nfc, nfd]
---

# Normalization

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
