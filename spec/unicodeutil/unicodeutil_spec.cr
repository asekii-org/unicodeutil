require "../spec_helper"

private alias Strictness = UnicodeUtil::LineBreakStrictness
private alias WordOption = UnicodeUtil::LineBreakWordOption

private WORDS = [
  {"a.b", ["a.b"]},
  {"a..b", ["a", ".", ".", "b"]},
  {"a.", ["a", "."]},
  {".a", [".", "a"]},
  {"a.1", ["a", ".", "1"]},
  {"1.a", ["1", ".", "a"]},
  {"a_b.c", ["a_b.c"]},
  {"a_.c", ["a_", ".", "c"]},
  {"1_2,3", ["1_2,3"]},
  {"1_,3", ["1_", ",", "3"]},
  {"a1.2", ["a1.2"]},
  {"1a.b", ["1a.b"]},
  {"1a,2", ["1a", ",", "2"]},
  {"1,234.56", ["1,234.56"]},
  {"can't", ["can't"]},
  {"'quoted'", ["'", "quoted", "'"]},
  {"1'2", ["1'2"]},
  {"1'a", ["1", "'", "a"]},
  {"a'1", ["a", "'", "1"]},
  {"a:b", ["a:b"]},
  {"a:1", ["a", ":", "1"]},
  {"1:2", ["1", ":", "2"]},
  {"a;b", ["a", ";", "b"]},
  {"1;2", ["1;2"]},
  {"a,b", ["a", ",", "b"]},
  {"a\"b", ["a", "\"", "b"]},
  {"1\"2", ["1", "\"", "2"]},
  {"\"hello\"", ["\"", "hello", "\""]},
  {"\"\u{05E9}\u{05DC}\u{05D5}\u{05DD}\"", ["\"", "\u{05E9}\u{05DC}\u{05D5}\u{05DD}", "\""]},
  {"\u{05E9}\"\u{05DD}", ["\u{05E9}\"\u{05DD}"]},
  {"a\u{05E9}\"\u{05DD}", ["a\u{05E9}\"\u{05DD}"]},
  {"a\u{05E9}'", ["a\u{05E9}'"]},
  {"a'", ["a", "'"]},
  {"a\"\u{05E9}", ["a", "\"", "\u{05E9}"]},
  {"foo_\u{30AB}\u{30BF}", ["foo_\u{30AB}\u{30BF}"]},
  {"foo\u{00E9}", ["foo\u{00E9}"]},
  {"foo\u{65E5}", ["foo", "\u{65E5}"]},
  {" \u{200D} ", [" \u{200D}", " "]},
  {"  \u{0301}", ["  \u{0301}"]},
  {"  \u{0301} ", ["  \u{0301}", " "]},
  {"  \u{2000} ", ["  \u{2000} "]},
  {".\u{0301}", [".\u{0301}"]},
  {".\u{200D}\u{1F600}", [".\u{200D}\u{1F600}"]},
  {"a:\u{200D}\u{1F600}", ["a", ":\u{200D}\u{1F600}"]},
  {"12345678:\u{200D}\u{1F600}", ["12345678", ":\u{200D}\u{1F600}"]},
  {"abcdefgh:\u{200D}\u{1F600}", ["abcdefgh", ":\u{200D}\u{1F600}"]},
  {"\u{200D}\u{1F600}a", ["\u{200D}\u{1F600}", "a"]},
  {"a.\u{0301}b", ["a.\u{0301}b"]},
  {"a:\u{0301}", ["a", ":\u{0301}"]},
  {"1,\u{0301}2", ["1,\u{0301}2"]},
  {"\r\n", ["\r\n"]},
  {"\r", ["\r"]},
  {"\n", ["\n"]},
  {"\r\r\n", ["\r", "\r\n"]},
  {"\n\r", ["\n", "\r"]},
  {"\x0B", ["\x0B"]},
  {"\x0C", ["\x0C"]},
  {"\r\u{0301}", ["\r", "\u{0301}"]},
  {"\n\u{0301}", ["\n", "\u{0301}"]},
  {"\x0B\u{0301}", ["\x0B", "\u{0301}"]},
  {"\x0C\u{0301}", ["\x0C", "\u{0301}"]},
  {"a\r\nb", ["a", "\r\n", "b"]},
  {"\t\t", ["\t", "\t"]},
  {"!!", ["!", "!"]},
  {"\t ", ["\t", " "]},
  {" \t", [" ", "\t"]},
  {"\u{65E5}hello", ["\u{65E5}", "hello"]},
  {"\u{65E5}   !", ["\u{65E5}", "   ", "!"]},
  {"\u{65E5}\r\n", ["\u{65E5}", "\r\n"]},
  {"\u{65E5}!", ["\u{65E5}", "!"]},
  {"\u{65E5}a.b", ["\u{65E5}", "a.b"]},
  {"\u{65E5}a\u{00E9}", ["\u{65E5}", "a\u{00E9}"]},
  {"\u{65E5}  \u{0301} ", ["\u{65E5}", "  \u{0301}", " "]},
  {"a..", ["a", ".", "."]},
  {"a.\u{0301}", ["a", ".\u{0301}"]},
  {"\u{05E9}\u{05DC}\u{05D5}\u{05DD}..", ["\u{05E9}\u{05DC}\u{05D5}\u{05DD}", ".", "."]},
  {"a:\u{65E5}", ["a", ":", "\u{65E5}"]},
  {"\u{1F1FA}\u{1F1F8}hello", ["\u{1F1FA}\u{1F1F8}", "hello"]},
  {"\u{200D}hello", ["\u{200D}", "hello"]},
  {"a.\u{200D}\u{1F600}", ["a", ".\u{200D}\u{1F600}"]},
]

private COMPOSED = [
  {"a\u{0301}", "\u{00E1}"},
  {"ba\u{0301}", "b\u{00E1}"},
  {"hello\u{0301}", "hell\u{00F3}"},
  {"a\u{0301}b", "\u{00E1}b"},
  {"hello\u{0301} world", "hell\u{00F3} world"},
  {"1234567e\u{0301}", "1234567\u{00E9}"},
  {"12345678e\u{0301}", "12345678\u{00E9}"},
  {"123456789e\u{0301}", "123456789\u{00E9}"},
  {"\u{00E9}\u{0323}", "\u{1EB9}\u{0301}"},
  {"caf\u{00E9}\u{0323}!", "caf\u{1EB9}\u{0301}!"},
  {"\u{1E0A}\u{0323}", "\u{1E0C}\u{0307}"},
  {"e\u{0301}\u{0301}", "\u{00E9}\u{0301}"},
  {"a\u{0302}\u{0301}", "\u{1EA5}"},
  {"a\u{0301}\u{0302}", "\u{00E1}\u{0302}"},
  {"A\u{0302}\u{0301}", "\u{1EA4}"},
  {"A\u{0301}\u{0302}", "\u{00C1}\u{0302}"},
  {"e\u{0302}\u{0323}", "\u{1EC7}"},
  {"\u{1100}\u{1161}", "\u{AC00}"},
  {"\u{1100}\u{1161}\u{11A8}", "\u{AC01}"},
  {"\u{AC00}\u{11A8}", "\u{AC01}"},
  {"hi \u{1100}\u{1161}\u{11A8} bye", "hi \u{AC01} bye"},
  {"\u{AC00} \u{AC00}\u{11A8}", "\u{AC00} \u{AC01}"},
  {"\u{09C7}\u{09BE}", "\u{09CB}"},
  {"\u{0CC6}\u{0CC2}\u{0CD5}", "\u{0CCB}"},
  {"\u{0DD9}\u{0DCF}\u{0DCA}", "\u{0DDD}"},
  {"\u{0F43}", "\u{0F42}\u{0FB7}"},
  {"\u{0F43}a", "\u{0F42}\u{0FB7}a"},
  {"x\u{0F43}y", "x\u{0F42}\u{0FB7}y"},
  {"\u{1D15E}", "\u{1D157}\u{1D165}"},
  {"\u{2126}", "\u{03A9}"},
  {"\u{212B}", "\u{00C5}"},
  {"\u{212A}", "K"},
  {"\u{F900}", "\u{8C48}"},
  {"\u{2F800}", "\u{4E3D}"},
  {"pre \u{2126} \u{2014} \u{212B} post", "pre \u{03A9} \u{2014} \u{00C5} post"},
  {"\u{0344}", "\u{0308}\u{0301}"},
  {"a\u{0344}b", "\u{00E4}\u{0301}b"},
  {"\u{0F73}", "\u{0F71}\u{0F72}"},
  {"a\u{0F73}b", "a\u{0F71}\u{0F72}b"},
  {"a\u{0301}\u{0F73}b", "\u{00E1}\u{0F71}\u{0F72}b"},
  {"a\u{0301}\u{0F75}", "\u{00E1}\u{0F71}\u{0F74}"},
  {"a\u{0301}\u{0F81}", "\u{00E1}\u{0F71}\u{0F80}"},
  {"\u{0301}\u{0323}", "\u{0323}\u{0301}"},
  {"\u{0301}\u{0323}a", "\u{0323}\u{0301}a"},
  {"\u{0301}\u{0323} \u{2014} ok", "\u{0323}\u{0301} \u{2014} ok"},
  {"long ASCII prefix \u{2014} caf\u{00E9} \u{2014} 각 \u{1F389} e\u{0301}", "long ASCII prefix \u{2014} caf\u{00E9} \u{2014} 각 \u{1F389} \u{00E9}"},
  {"e\u{0301} then long ASCII tail 0123456789 \u{2014} caf\u{00E9}", "\u{00E9} then long ASCII tail 0123456789 \u{2014} caf\u{00E9}"},
  {"e\u{0301}xe\u{0301}", "\u{00E9}x\u{00E9}"},
  {"\u{00E9}a\u{0301}", "\u{00E9}\u{00E1}"},
]

private ALREADY_NFC = [
  "",
  "a",
  "caf\u{00E9}",
  "na\u{00EF}ve fa\u{00E7}ade r\u{00E9}sum\u{00E9}",
  "caf\u{00E9} \u{2014} great",
  "Wait\u{2026} don\u{2019}t go!",
  "日本語テスト",
  "한국어 가나다 각",
  "Привет мир",
  "emoji \u{1F389}\u{1F680} ok",
  "mixed ASCII \u{2014} caf\u{00E9} \u{2014} 日本語 \u{2014} 각 \u{2014} ok",
  "ab\u{0301}",
  "x\u{00E9}\u{0301}y",
  "boundary\u{02FF}ok",
  "\u{00E9}\u{0301}",
  "\u{AC00}",
  "\u{AC01}",
  "\u{AC01}\u{11A8}",
  "\u{AC00}\u{0301}\u{11A8}",
  "\u{1100}\u{0301}\u{1161}",
  "\u{09CB}",
  "\u{09C7}\u{0301}\u{09BE}",
  "x\u{0F42}\u{0FB7}y",
  "\u{1D157}\u{1D165}",
  "\u{0308}\u{0301}",
  "\u{0301}",
  "\u{0301}a",
  "\u{0323}\u{0301}a",
]

private CSS_LINE_BREAKS = [
  {"サぁサ", Strictness::Strict, WordOption::Normal, false, ["サぁ", "サ"]},
  {"サぁサ", Strictness::Normal, WordOption::Normal, false, ["サ", "ぁ", "サ"]},
  {"サ〜サ", Strictness::Normal, WordOption::Normal, true, ["サ", "〜", "サ"]},
  {"\u{2060}〜", Strictness::Strict, WordOption::Normal, true, ["\u{2060}〜"]},
  {"\u{2060}〜", Strictness::Normal, WordOption::Normal, true, ["\u{2060}〜"]},
  {"\u{2060}〜", Strictness::Loose, WordOption::Normal, true, ["\u{2060}〜"]},
  {"サ\u{2060}〜サ", Strictness::Strict, WordOption::Normal, true, ["サ\u{2060}〜", "サ"]},
  {"サ\u{2060}〜サ", Strictness::Normal, WordOption::Normal, true, ["サ\u{2060}〜", "サ"]},
  {"サ\u{2060}〜サ", Strictness::Loose, WordOption::Normal, true, ["サ\u{2060}〜", "サ"]},
  {"文\u{2060}‐文", Strictness::Strict, WordOption::Normal, true, ["文\u{2060}‐", "文"]},
  {"文\u{2060}‐文", Strictness::Normal, WordOption::Normal, true, ["文\u{2060}‐", "文"]},
  {"文\u{2060}‐文", Strictness::Loose, WordOption::Normal, true, ["文\u{2060}‐", "文"]},
  {"サ々サ", Strictness::Loose, WordOption::Normal, true, ["サ", "々", "サ"]},
  {"‥‥サ", Strictness::Loose, WordOption::Normal, true, ["‥", "‥", "サ"]},
  {"文€文", Strictness::Loose, WordOption::Normal, true, ["文", "€", "文"]},
  {"文€文", Strictness::Loose, WordOption::Normal, false, ["文", "€文"]},
  {"文‐文", Strictness::Loose, WordOption::Normal, true, ["文", "‐", "文"]},
  {"文\u{2013}文", Strictness::Strict, WordOption::Normal, true, ["文\u{2013}", "文"]},
  {"文\u{2013}文", Strictness::Loose, WordOption::Normal, true, ["文", "\u{2013}", "文"]},
  {"a\u{2013}\u{00A0}b", Strictness::Strict, WordOption::Normal, false, ["a\u{2013}\u{00A0}b"]},
  {"a\u{2013}\u{00A0}b", Strictness::Loose, WordOption::Normal, false, ["a\u{2013}\u{00A0}b"]},
  {"aa‐", Strictness::Loose, WordOption::Normal, false, ["aa‐"]},
  {"latin", Strictness::Strict, WordOption::BreakAll, false, ["l", "a", "t", "i", "n"]},
  {"日本語", Strictness::Strict, WordOption::KeepAll, false, ["日本語"]},
  {"しょう。", Strictness::Strict, WordOption::KeepAll, false, ["しょう。"]},
  {"XX\u{2060}XX", Strictness::Anywhere, WordOption::Normal, false, ["X", "X", "\u{2060}", "X", "X"]},
  {"「〜」", Strictness::Normal, WordOption::Normal, true, ["「〜」"]},
  {"「〜」", Strictness::Loose, WordOption::Normal, true, ["「〜」"]},
  {"( 〜)", Strictness::Normal, WordOption::Normal, true, ["( 〜)"]},
  {"( 〜)", Strictness::Loose, WordOption::Normal, true, ["( 〜)"]},
  {"\u{00A0}〜", Strictness::Normal, WordOption::Normal, true, ["\u{00A0}〜"]},
  {"\u{00A0}〜", Strictness::Loose, WordOption::Normal, true, ["\u{00A0}〜"]},
  {"「々」", Strictness::Loose, WordOption::Normal, false, ["「々」"]},
  {"「々」", Strictness::Loose, WordOption::Normal, true, ["「々」"]},
  {"( 々)", Strictness::Loose, WordOption::Normal, false, ["( 々)"]},
  {"( 々)", Strictness::Loose, WordOption::Normal, true, ["( 々)"]},
  {"\u{00A0}々", Strictness::Loose, WordOption::Normal, false, ["\u{00A0}々"]},
  {"\u{00A0}々", Strictness::Loose, WordOption::Normal, true, ["\u{00A0}々"]},
  {"\u{201C} 々\u{201D}", Strictness::Loose, WordOption::Normal, false, ["\u{201C} 々\u{201D}"]},
  {"\u{201C} 々\u{201D}", Strictness::Loose, WordOption::Normal, true, ["\u{201C} 々\u{201D}"]},
  {"「！」", Strictness::Loose, WordOption::Normal, true, ["「！」"]},
  {"「℃」", Strictness::Loose, WordOption::Normal, true, ["「℃」"]},
  {"a ！", Strictness::Loose, WordOption::Normal, true, ["a ", "！"]},
  {"100℃", Strictness::Loose, WordOption::Normal, true, ["100", "℃"]},
  {"100℃", Strictness::Loose, WordOption::Normal, false, ["100℃"]},
  {"€)", Strictness::Loose, WordOption::Normal, true, ["€)"]},
  {"￥」", Strictness::Loose, WordOption::Normal, true, ["￥」"]},
  {"€,", Strictness::Loose, WordOption::Normal, true, ["€,"]},
  {"€\u{00A0}", Strictness::Loose, WordOption::Normal, true, ["€\u{00A0}"]},
  {"€\u{201D}", Strictness::Loose, WordOption::Normal, true, ["€\u{201D}"]},
  {"€\u{201C}文", Strictness::Loose, WordOption::Normal, true, ["€\u{201C}文"]},
  {"￥\u{201D}文", Strictness::Loose, WordOption::Normal, true, ["￥\u{201D}", "文"]},
  {"€-", Strictness::Loose, WordOption::Normal, true, ["€-"]},
  {"￥…", Strictness::Loose, WordOption::Normal, true, ["￥…"]},
  {"\u{05D0}-々", Strictness::Loose, WordOption::Normal, false, ["\u{05D0}-々"]},
  {"文\u{201D}℃", Strictness::Loose, WordOption::Normal, true, ["文\u{201D}℃"]},
  {"a 〜", Strictness::Normal, WordOption::Normal, false, ["a ", "〜"]},
  {"a 〜", Strictness::Loose, WordOption::Normal, false, ["a ", "〜"]},
  {"100 ℃", Strictness::Loose, WordOption::Normal, false, ["100 ", "℃"]},
  {"€—", Strictness::Loose, WordOption::Normal, false, ["€", "—"]},
  {"€€", Strictness::Loose, WordOption::Normal, false, ["€", "€"]},
]

private INVALID = {
  "\xFF", "a\xFFb", "\x80\x80", "a\xE6\x97", "\xE6\x97a", "\xF0\x9F\x98", "\xC0\xAF",
  "\xED\xA0\x80", "\xF4\x90\x80\x80", "\xFF\u0301", "e\xFF\u0301", "a \xFF b", "🇺\xFF🇸",
  "👩\u200D\xFF", "aaaaaaaa\xFFaaaaaaaa", "é\xC3",
}

private CLUSTERS = {
  "👨\u200D👩\u200D👧\u200D👦!", "👋🏽ok", "🇺🇸🇯🇵🇺", "\u1100\u1161\u11A8a", "\uAC01a",
  "\u0915\u094D\u0937!", "a\u094D\u0937!", "a\u1CF5\u0915\u0915", "a\r\nb\nc", "a\u00E9", "",
}

private def graphemes(text)
  UnicodeUtil.each_grapheme(text).map(&.to_s).to_a
end

private def assert_words(text, expected, file = __FILE__, line = __LINE__)
  segments = UnicodeUtil.each_word(text).to_a
  segments.map(&.to_s).should eq(expected), file: file, line: line

  offset = 0
  boundaries = [0]
  segments.each do |segment|
    segment.byte_offset.should eq(offset), file: file, line: line
    offset += segment.bytesize
    boundaries << offset
  end
  offset.should eq(text.bytesize), file: file, line: line
  UnicodeUtil.each_word_boundary(text).to_a.should eq(boundaries), file: file, line: line

  yielded = [] of String
  UnicodeUtil.each_word(text) { |segment| yielded << segment.to_s }
  yielded.should eq(expected), file: file, line: line
end

private def line_breaks(text, **options)
  UnicodeUtil.each_line_break(text, **options).to_a
end

private def normalized(text, form)
  String.build { |io| form == :nfc ? UnicodeUtil.to_nfc(text, io) : UnicodeUtil.to_nfd(text, io) }
end

private def assert_same_nfc(text, file = __FILE__, line = __LINE__)
  UnicodeUtil.to_nfc(text).should be(text), file: file, line: line
  normalized(text, :nfc).should eq(text), file: file, line: line
end

private def assert_same_nfd(text, file = __FILE__, line = __LINE__)
  UnicodeUtil.to_nfd(text).should be(text), file: file, line: line
  normalized(text, :nfd).should eq(text), file: file, line: line
end

private def assert_nfc(text, expected, file = __FILE__, line = __LINE__)
  UnicodeUtil.to_nfc(text).should eq(expected), file: file, line: line
  normalized(text, :nfc).should eq(expected), file: file, line: line
end

private def assert_random_access(text, file = __FILE__, line = __LINE__)
  boundaries = UnicodeUtil.each_grapheme_boundary(text).to_a
  (0..text.bytesize).each do |at|
    actual = {
      UnicodeUtil.floor_grapheme_boundary(text, at),
      UnicodeUtil.ceil_grapheme_boundary(text, at),
      UnicodeUtil.previous_grapheme_boundary(text, at),
      UnicodeUtil.next_grapheme_boundary(text, at),
      UnicodeUtil.grapheme_boundary?(text, at),
    }
    expected = {
      boundaries.reverse.find!(&.<= at),
      boundaries.find!(&.>= at),
      boundaries.reverse.find(&.< at) || 0,
      boundaries.find(&.> at) || text.bytesize,
      boundaries.includes?(at),
    }
    actual.should eq(expected), file: file, line: line
  end
end

# Splits *text* into valid characters and single invalid bytes.
private def units(text)
  units = [] of String
  offset = 0
  while offset < text.bytesize
    length = (1..Math.min(4, text.bytesize - offset)).find do |size|
      unit = text.byte_slice(offset, size)
      unit.valid_encoding? && unit.size == 1
    end || 1
    units << text.byte_slice(offset, length)
    offset += length
  end
  units
end

# Returns random texts in which valid and invalid sequences meet.
private def broken_texts(count)
  random = Random.new(17)
  pieces = INVALID.to_a + CLUSTERS.to_a + ["\xE6", "\x97", "\xA5", "\xF0\x9F", "\u0301", "\u0323", " ", "日", "각"]
  Array.new(count) { String.build { |io| random.rand(1..8).times { io << pieces.sample(random) } } }
end

describe UnicodeUtil do
  describe "properties" do
    it "assigns constant properties to the high planes" do
      UnicodeUtil.general_category('\u{E1000}').unassigned?.should be_true
      {'\u{F0000}', '\u{FFFFD}', '\u{100000}', '\u{10FFFD}'}.each do |char|
        UnicodeUtil.general_category(char).private_use?.should be_true
        UnicodeUtil.east_asian_width(char).ambiguous?.should be_true
      end
      UnicodeUtil.properties('\u{E0FFF}').should_not eq(UnicodeUtil.properties('\u{E1000}'))
    end

    it "classifies emoji and regional indicators" do
      UnicodeUtil.emoji?('😀').should be_true
      UnicodeUtil.emoji_presentation?('😀').should be_true
      UnicodeUtil.extended_pictographic?('😀').should be_true
      UnicodeUtil.emoji?('#').should be_true
      UnicodeUtil.emoji_presentation?('#').should be_false
      UnicodeUtil.emoji_modifier?('\u{1F3FB}').should be_true
      UnicodeUtil.emoji_modifier_base?('\u{1F44B}').should be_true
      UnicodeUtil.variation_selector?('\uFE0F').should be_true
      UnicodeUtil.regional_indicator?('\u{1F1FA}').should be_true
    end

    it "classifies identifier characters" do
      UnicodeUtil.id_start?('a').should be_true
      UnicodeUtil.xid_start?('a').should be_true
      UnicodeUtil.id_start?('0').should be_false
      UnicodeUtil.xid_start?('0').should be_false
      UnicodeUtil.id_continue?('0').should be_true
      UnicodeUtil.xid_continue?('0').should be_true
      {'\u037A', '\u309B'}.each do |char|
        UnicodeUtil.id_start?(char).should be_true
        UnicodeUtil.xid_start?(char).should be_false
      end
      UnicodeUtil.id_continue?('\u0300').should be_true
      UnicodeUtil.xid_continue?('\u0300').should be_true
    end

    it "classifies break properties" do
      UnicodeUtil.indic_conjunct_break('\u0915').consonant?.should be_true
      UnicodeUtil.indic_conjunct_break('\u094D').linker?.should be_true
      UnicodeUtil.indic_conjunct_break('\u200D').extend?.should be_true
      UnicodeUtil.line_break_class('\u{1F8FF}').unknown?.should be_true
    end
  end

  describe "scripts" do
    it "maps scripts to ISO 15924 codes" do
      {
        UnicodeUtil::Script::Common                  => "Zyyy",
        UnicodeUtil::Script::Inherited               => "Zinh",
        UnicodeUtil::Script::Unknown                 => "Zzzz",
        UnicodeUtil::Script::Latin                   => "Latn",
        UnicodeUtil::Script::Arabic                  => "Arab",
        UnicodeUtil::Script::Devanagari              => "Deva",
        UnicodeUtil::Script::Han                     => "Hani",
        UnicodeUtil::Script::Hiragana                => "Hira",
        UnicodeUtil::Script::Katakana                => "Kana",
        UnicodeUtil::Script::Hangul                  => "Hang",
        UnicodeUtil::Script::Thai                    => "Thai",
        UnicodeUtil::Script::Garay                   => "Gara",
        UnicodeUtil::Script::Sunuwar                 => "Sunu",
        UnicodeUtil::Script::TuluTigalari            => "Tutg",
        UnicodeUtil::Script::BeriaErfe               => "Berf",
        UnicodeUtil::Script::Sidetic                 => "Sidt",
        UnicodeUtil::Script::TaiYo                   => "Tayo",
        UnicodeUtil::Script::TolongSiki              => "Tols",
        UnicodeUtil::Script::TraditionalHanWithLatin => "Hntl",
        UnicodeUtil::Script::Jurchen                 => "Jurc",
        UnicodeUtil::Script::ProtoCuneiform          => "Pcun",
        UnicodeUtil::Script::Seal                    => "Seal",
      }.each { |script, code| script.iso15924.should eq(code) }
    end

    it "groups neutral and CJK scripts" do
      {UnicodeUtil::Script::Common, UnicodeUtil::Script::Inherited, UnicodeUtil::Script::Unknown}.each(&.neutral?.should(be_true))
      UnicodeUtil::Script::Latin.neutral?.should be_false
      {UnicodeUtil::Script::Han, UnicodeUtil::Script::Hangul, UnicodeUtil::Script::Bopomofo}.each(&.cjk?.should(be_true))
      UnicodeUtil::Script::Thai.cjk?.should be_false
    end

    it "returns script extensions" do
      UnicodeUtil.script_extensions('A').to_a.should eq([UnicodeUtil::Script::Latin])
      UnicodeUtil.script_extension?('A', :greek).should be_false

      UnicodeUtil.script('\u060C').common?.should be_true
      UnicodeUtil.script_extensions('\u060C').size.should be >= 3
      UnicodeUtil.script_extension?('\u060C', :arabic).should be_true
      UnicodeUtil.script_extension?('\u060C', :syriac).should be_true
      UnicodeUtil.script_extension?('\u060C', :common).should be_false
    end
  end

  describe "bidi" do
    it "returns mirrored glyphs and bracket types" do
      {
        {'(', ')', true, UnicodeUtil::BidiPairedBracketType::Open},
        {')', '(', true, UnicodeUtil::BidiPairedBracketType::Close},
        {'<', '>', true, UnicodeUtil::BidiPairedBracketType::None},
        {'\u2329', '\u232A', true, UnicodeUtil::BidiPairedBracketType::Open},
        {'\u3008', '\u3009', true, UnicodeUtil::BidiPairedBracketType::Open},
        {'\u2140', nil, true, UnicodeUtil::BidiPairedBracketType::None},
        {'A', nil, false, UnicodeUtil::BidiPairedBracketType::None},
      }.each do |char, glyph, mirrored, type|
        mirroring = UnicodeUtil.bidi_mirroring(char)
        mirroring.glyph.should eq(glyph)
        mirroring.mirrored?.should eq(mirrored)
        mirroring.paired_bracket_type.should eq(type)
      end
    end

    it "matches canonically equivalent brackets" do
      UnicodeUtil.canonical_bracket('\u2329').should eq('\u3008')
      UnicodeUtil.canonical_bracket('\u232A').should eq('\u3009')
      UnicodeUtil.brackets_match?('\u232A', '\u3009').should be_true
      UnicodeUtil.brackets_match?('\u3009', '\u232A').should be_true
      UnicodeUtil.brackets_match?(')', ']').should be_false
    end
  end

  describe "normalization" do
    it "returns canonical combining classes" do
      {'A' => 0, '\u0300' => 230, '\u0323' => 220, '\u031B' => 216}.each do |char, expected|
        UnicodeUtil.canonical_combining_class(char).should eq(expected)
      end
    end

    it "decomposes one step" do
      {
        {'e', 'e', nil}, {'\u212B', '\u00C5', nil}, {'\u2126', '\u03A9', nil}, {'\u1F71', '\u03AC', nil},
        {'\u1EC7', '\u1EB9', '\u0302'}, {'\uAC00', '\u1100', '\u1161'}, {'\uAC01', '\uAC00', '\u11A8'},
        {'\u{2F800}', '\u4E3D', nil},
      }.each do |char, first, second|
        UnicodeUtil.canonical_decomposition(char).should eq({first, second})
      end
      UnicodeUtil.canonical_decomposition('\uFA6C').should_not eq({'\uFA6C', nil})
    end

    it "composes canonical pairs only" do
      {
        {'a', '\u0308', '\u00E4'}, {'\u1EB9', '\u0302', '\u1EC7'}, {'\u09C7', '\u09BE', '\u09CB'},
        {'\u1100', '\u1161', '\uAC00'}, {'\uAC00', '\u11A8', '\uAC01'}, {'\u{1D157}', '\u{1D165}', nil},
        {'A', '\0', nil}, {'A', 'a', nil}, {'e', '\u02FF', nil}, {'\u1100', '\u007F', nil}, {'\uAC00', 'A', nil},
      }.each do |first, second, expected|
        UnicodeUtil.compose(first, second).should eq(expected)
      end
    end

    it "decomposes text" do
      assert_same_nfd("plain ASCII text")
      {
        "caf\u00E9" => "cafe\u0301", "\u1E0A\u0323" => "D\u0323\u0307",
        "\uAC01" => "\u1100\u1161\u11A8", "\u1EC7" => "e\u0323\u0302",
      }.each do |text, expected|
        UnicodeUtil.to_nfd(text).should eq(expected)
        normalized(text, :nfd).should eq(expected)
      end

      decomposed = "prefix0123456789 e\u0301 middle0123456789 \u1100\u1161\u11A8 end"
      assert_same_nfd(decomposed)
      UnicodeUtil.to_nfd(UnicodeUtil.to_nfc(decomposed)).should eq(decomposed)
    end

    it "composes text" do
      COMPOSED.each { |text, expected| assert_nfc(text, expected) }
      assert_nfc("D\u0307\u0323", "\u1E0C\u0307")
      assert_nfc("e\u0302\u0323", "\u1EC7")
    end

    it "returns the same object for normalized text" do
      ALREADY_NFC.each { |text| assert_same_nfc(text) }
      (0..65).each do |size|
        ascii = String.build { |io| size.times { |index| io << 'a' + index % 26 } }
        assert_same_nfc(ascii)
        assert_same_nfd(ascii)
      end
    end

    it "finds the first change at every alignment" do
      (0..17).each do |offset|
        assert_same_nfc("#{"x" * offset}\u2014tail0123456789")
        assert_nfc("#{"x" * offset}e\u0301tail0123456789", "#{"x" * offset}\u00E9tail0123456789")
      end
    end

    it "handles mark runs around the insertion sort limit" do
      {31, 32, 33, 34, 40, 45}.each do |count|
        marks = "\u0301" * count
        assert_same_nfc("\u00E1#{marks}")
        assert_nfc("a#{marks}", "\u00E1#{"\u0301" * (count - 1)}")
        assert_nfc("a#{marks}\u0323z", "\u1EA1#{marks}z")
        assert_nfc("#{marks}\u0323", "\u0323#{marks}")
        assert_same_nfc("\u0323#{marks}")
      end
    end

    it "sorts long mark runs stably" do
      above = String.build { |io| 5000.times { |index| io << {'\u0300', '\u0301', '\u0302'}[index % 3] } }
      below = String.build { |io| 5000.times { |index| io << {'\u0316', '\u0323'}[index % 2] } }
      (UnicodeUtil.to_nfd("A#{above}#{below}") == "A#{below}#{above}").should be_true
    end

    it "appends to an IO" do
      io = IO::Memory.new
      io << "e"
      UnicodeUtil.to_nfc("\u0301e\u0301", io)
      io.to_s.should eq("e\u0301\u00E9")
    end

    it "keeps invalid bytes in place" do
      INVALID.each do |text|
        assert_same_nfc(text) unless text.includes?('é')
        UnicodeUtil.to_nfd(text).should eq(text) unless text.includes?('é')
      end
      assert_nfc("e\u0301\xFFe\u0301\xE6\x97", "\u00E9\xFF\u00E9\xE6\x97")
      assert_same_nfc("a\u0315\xFF\u0323")
      UnicodeUtil.to_nfd("\u00E9\xC3").should eq("e\u0301\xC3")
    end

    it "normalizes the valid runs between invalid bytes" do
      broken_texts(300).each do |text|
        runs = units(text).chunk_while { |left, right| left.valid_encoding? && right.valid_encoding? }.map(&.join).to_a
        {:nfc, :nfd}.each do |form|
          expected = runs.join { |run| run.valid_encoding? ? normalized(run, form) : run }
          normalized(text, form).should eq(expected)
          (form == :nfc ? UnicodeUtil.to_nfc(text) : UnicodeUtil.to_nfd(text)).should eq(expected)
        end
      end
    end
  end

  describe "graphemes" do
    it "splits text into clusters" do
      UnicodeUtil.each_grapheme_boundary("").to_a.should eq([0])
      graphemes("").should be_empty
      graphemes("a\r\nb").should eq(["a", "\r\n", "b"])
      UnicodeUtil.each_grapheme("e\u0301x").map(&.byte_offset).to_a.should eq([0, 3])
      graphemes("👨\u200D👩\u200D👧\u200D👦!").should eq(["👨\u200D👩\u200D👧\u200D👦", "!"])
      graphemes("🇺🇸🇯🇵🇺").should eq(["🇺🇸", "🇯🇵", "🇺"])
      graphemes("\u0915\u094D\u0937!").should eq(["\u0915\u094D\u0937", "!"])
      graphemes("a\u094D\u0937!").should eq(["a\u094D\u0937", "!"])
      graphemes("a\u1CF5\u0915\u0915").should eq(["a", "\u1CF5\u0915", "\u0915"])
    end

    it "finds boundaries around any byte offset" do
      CLUSTERS.each { |text| assert_random_access(text) }
      UnicodeUtil.previous_grapheme_boundary("a\u00E9", 99).should eq(1)
      UnicodeUtil.next_grapheme_boundary("a\u00E9", 99).should eq(3)
    end

    it "treats each invalid byte as one character" do
      graphemes("a\xFFb").should eq(["a", "\xFF", "b"])
      graphemes("a\xE6\x97").should eq(["a", "\xE6", "\x97"])
      graphemes("\xFF\u0301").should eq(["\xFF\u0301"])
      INVALID.each { |text| assert_random_access(text) }
    end

    it "clamps offsets outside the text" do
      {-1, Int32::MIN, Int64::MIN}.each do |at|
        UnicodeUtil.previous_grapheme_boundary("a\u00E9", at).should eq(0)
        UnicodeUtil.floor_grapheme_boundary("a\u00E9", at).should eq(0)
        UnicodeUtil.ceil_grapheme_boundary("a\u00E9", at).should eq(0)
        UnicodeUtil.next_grapheme_boundary("a\u00E9", at).should eq(1)
        UnicodeUtil.grapheme_boundary?("a\u00E9", at).should be_false
      end
      {4, Int32::MAX, Int64::MAX}.each do |at|
        UnicodeUtil.previous_grapheme_boundary("a\u00E9", at).should eq(1)
        UnicodeUtil.floor_grapheme_boundary("a\u00E9", at).should eq(3)
        UnicodeUtil.ceil_grapheme_boundary("a\u00E9", at).should eq(3)
        UnicodeUtil.next_grapheme_boundary("a\u00E9", at).should eq(3)
        UnicodeUtil.grapheme_boundary?("a\u00E9", at).should be_false
      end
    end
  end

  describe "invalid UTF-8" do
    it "segments like U+FFFD in place of each invalid byte" do
      broken_texts(300).each do |text|
        assert_random_access(text)

        offsets = {0 => 0}
        scrubbed = String.build do |io|
          offset = 0
          units(text).each do |unit|
            io << (unit.valid_encoding? ? unit : "\uFFFD")
            offset += unit.bytesize
            offsets[io.bytesize] = offset
          end
        end
        UnicodeUtil.each_grapheme_boundary(text).to_a
          .should eq(UnicodeUtil.each_grapheme_boundary(scrubbed).map { |at| offsets[at] }.to_a)
        UnicodeUtil.each_word_boundary(text).to_a
          .should eq(UnicodeUtil.each_word_boundary(scrubbed).map { |at| offsets[at] }.to_a)
        line_breaks(text).should eq(line_breaks(scrubbed).map { |at| offsets[at] })
      end
    end
  end

  describe "words" do
    it "splits text into words" do
      WORDS.each { |text, expected| assert_words(text, expected) }
      UnicodeUtil.each_word_boundary("").to_a.should eq([0])
      assert_words("", [] of String)
      assert_words("don't stop 1,234.56! 日本", ["don't", " ", "stop", " ", "1,234.56", "!", " ", "日", "本"])
      assert_words("a  b \u0300 c", ["a", "  ", "b", " \u0300", " ", "c"])
      assert_words("a:\u200D😀", ["a", ":\u200D😀"])
      assert_words("\u200D\u24C2\u24C2", ["\u200D\u24C2\u24C2"])
    end

    it "splits runs of every length" do
      (1..24).each do |size|
        ident = String.build { |io| size.times { |index| io << "aZ7_"[index % 4] } }
        spaces = " " * size
        assert_words(ident, [ident])
        assert_words("#{ident}!", [ident, "!"])
        assert_words("#{ident}\r\n", [ident, "\r\n"])
        assert_words(spaces, [spaces])
        assert_words("#{spaces}#{ident} ", [spaces, ident, " "])
      end

      {1, 7, 8, 9, 15, 16, 17}.each do |size|
        letters = "a" * size
        digits = "1" * size
        spaces = " " * size
        assert_words("#{letters}.y", ["#{letters}.y"])
        assert_words("#{letters}.", [letters, "."])
        assert_words("#{letters}..", [letters, ".", "."])
        assert_words("#{digits},2", ["#{digits},2"])
        assert_words("#{digits},a", [digits, ",", "a"])
        assert_words("#{letters}\u0301!", ["#{letters}\u0301", "!"])
        assert_words("#{spaces}\u0301", ["#{spaces}\u0301"])
        assert_words("#{spaces}\u200D ", ["#{spaces}\u200D", " "])
      end
    end

    it "handles every ASCII byte at every position in a run" do
      (0..0x7F).each do |byte|
        char = byte.chr
        (0..7).each do |lane|
          before, after = "a" * lane, "a" * (7 - lane)
          joined = case UnicodeUtil.word_break(char)
                   when .a_letter?, .numeric?, .extend_num_let?     then true
                   when .mid_letter?, .mid_num_let?, .single_quote? then 0 < lane < 7
                   else                                                  false
                   end
          text = "#{before}#{char}#{after}"
          assert_words(text, joined ? [text] : [before, char.to_s, after].reject(&.empty?))
        end
      end
    end

    it "treats each invalid byte as one character" do
      assert_words("a\xFFb", ["a", "\xFF", "b"])
      assert_words("aaaaaaaa\xFFaaaaaaaa", ["aaaaaaaa", "\xFF", "aaaaaaaa"])
      assert_words("ab\xE6\x97", ["ab", "\xE6", "\x97"])
    end
  end

  describe "line breaks" do
    it "breaks lines with default options" do
      line_breaks("").should eq([0])
      line_breaks("\u2014\u2014").should eq([0, 6])
      line_breaks("\n\u302B\u00AB\u3096").should eq([0, 1, 9])
    end

    it "applies CSS strictness" do
      CSS_LINE_BREAKS.each do |text, strictness, word_option, ja_zh, expected|
        offsets = line_breaks(text, strictness: strictness, word_option: word_option, ja_zh: ja_zh)
        yielded = [] of Int32
        UnicodeUtil.each_line_break(text, strictness: strictness, word_option: word_option, ja_zh: ja_zh) { |offset| yielded << offset }
        yielded.should eq(offsets)
        offsets.each_cons_pair.map { |from, to| text.byte_slice(from, to - from) }.to_a.should eq(expected)
      end
    end

    it "applies CSS word options" do
      line_breaks("日本").should eq([0, 3, 6])
      line_breaks("日本", word_option: WordOption::KeepAll).should eq([0, 6])
      line_breaks("abc").should eq([0, 3])
      line_breaks("abc", word_option: WordOption::BreakAll).should eq([0, 1, 2, 3])
      line_breaks("abc", strictness: Strictness::Anywhere).should eq([0, 1, 2, 3])
    end

    it "treats each invalid byte as one character" do
      line_breaks("a\xFFb").should eq([0, 3])
      line_breaks("a \xFF b").should eq([0, 2, 4, 5])
      line_breaks("日\xE6\x97").last.should eq(5)
    end
  end
end
