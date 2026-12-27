require "./unicodeutil/enums"
require "./unicodeutil/tables"
require "./unicodeutil/lookup"
require "./unicodeutil/properties"
require "./unicodeutil/script_extensions"
require "./unicodeutil/bidi"
require "./unicodeutil/text"
require "./unicodeutil/segment"
require "./unicodeutil/grapheme"
require "./unicodeutil/display_width"
require "./unicodeutil/word"
require "./unicodeutil/line_break"
require "./unicodeutil/canonical"
require "./unicodeutil/normalization"
require "./unicodeutil/cells"

# Provides Unicode 18.0.0 character properties, normalization, text segmentation and
# terminal cell widths.
#
# Every position is a byte offset into a UTF-8 `String`. A byte that is not
# part of valid UTF-8 counts as one U+FFFD character of width 1, so all
# functions accept any string. `Cells` counts invalid UTF-8 differently.
#
# ```
# UnicodeUtil.script('я')                           # => UnicodeUtil::Script::Cyrillic
# UnicodeUtil.to_nfc("e\u0301")                     # => "é"
# UnicodeUtil.each_grapheme("🇫🇷é").map(&.to_s).to_a # => ["🇫🇷", "é"]
# ```
module UnicodeUtil
  # Version of this shard.
  VERSION = {{ `shards version "#{__DIR__}"`.chomp.stringify }}

  # Version of the Unicode Standard that the data comes from.
  UNICODE_VERSION = "18.0.0"
end
