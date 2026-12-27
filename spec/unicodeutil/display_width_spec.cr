require "../spec_helper"

private WIDTHS = {
  "nothing"                          => {"", 0},
  "ASCII"                            => {"hello, world", 12},
  "control characters"               => {"a\tb\r\n\e\u{7F}\u{85}", 2},
  "precomposed letters"              => {"na\u{EF}ve", 5},
  "combining marks"                  => {"nai\u{308}ve", 5},
  "a mark after a long ASCII run"    => {"abcdefghijklmnope\u{301}", 17},
  "a mark without a base"            => {"\u{301}", 0},
  "wide characters"                  => {"日本語", 6},
  "fullwidth forms"                  => {"\u{FF21}\u{FF01}", 4},
  "halfwidth katakana with a mark"   => {"\u{FF76}\u{FF9E}", 2},
  "ambiguous characters"             => {"\u{A7}\u{3B1}\u{2026}", 3},
  "a precomposed Hangul syllable"    => {"\u{AC01}", 2},
  "a Hangul syllable of jamo"        => {"\u{1100}\u{1161}\u{11A8}", 2},
  "Hangul fillers"                   => {"\u{3164}\u{FFA0}", 0},
  "a Thai vowel with its own column" => {"\u{E01}\u{E33}", 2},
  "a zero width space"               => {"a\u{200B}b", 2},
  "a soft hyphen"                    => {"a\u{AD}b", 3},
  "an Arabic number sign"            => {"\u{600}1", 2},
  "an emoji"                         => {"\u{1F600}", 2},
  "an emoji family"                  => {"\u{1F469}\u{200D}\u{1F469}\u{200D}\u{1F467}", 2},
  "a skin tone"                      => {"\u{261D}\u{1F3FD}", 2},
  "a flag"                           => {"\u{1F1E9}\u{1F1EA}", 2},
  "a keycap"                         => {"1\u{FE0F}\u{20E3}", 2},
  "a heart in text style"            => {"\u{2764}", 1},
  "a heart in emoji style"           => {"\u{2764}\u{FE0F}", 2},
  "a selector that has no effect"    => {"a\u{FE0F}", 1},
  "invalid bytes"                    => {"\xFFa\xE6\x97", 4},
}

describe "UnicodeUtil.display_width" do
  WIDTHS.each do |name, (text, width)|
    it "measures #{name}" do
      UnicodeUtil.display_width(text).should eq(width)
    end
  end

  it "adds up over grapheme clusters" do
    pieces = WIDTHS.values.map(&.first)
    random = Random.new(7)
    500.times do
      text = Array.new(6) { pieces.sample(random) }.join
      sum = 0
      UnicodeUtil.each_grapheme(text) { |segment| sum += segment.display_width }
      UnicodeUtil.display_width(text).should eq(sum)
    end
  end
end
