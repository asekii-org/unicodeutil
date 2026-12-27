require "../spec_helper"
require "compress/gzip"

private FIXTURES = "#{__DIR__}/../fixtures/unicode"

private def each_fixture_line(name, &)
  Compress::Gzip::Reader.open("#{FIXTURES}/#{name}.txt.gz") do |gzip|
    gzip.each_line do |line|
      data = line.partition('#')[0].strip
      yield data unless data.empty?
    end
  end
end

private def decode(field)
  field.split.map(&.to_i(16).chr).join
end

# Checks every line of a break test file against the boundaries from the block.
private def assert_break_file(name, count, *, leading, & : String -> Array(Int32))
  failures = [] of String
  lines = 0
  each_fixture_line(name) do |line|
    lines += 1
    expected = leading ? [] of Int32 : [0]
    text = String.build do |io|
      offset = 0
      line.split do |token|
        case token
        when "÷" then expected << offset
        when "×"
        else
          char = token.to_i(16).chr
          io << char
          offset += char.bytesize
        end
      end
    end
    actual = yield text
    failures << "#{line}: got #{actual}" unless actual == expected
  end
  failures.first(5).should be_empty
  lines.should eq(count)
end

describe UnicodeUtil do
  it "passes GraphemeBreakTest" do
    assert_break_file("GraphemeBreakTest", 853, leading: true) { |text| UnicodeUtil.each_grapheme_boundary(text).to_a }
  end

  it "passes WordBreakTest" do
    assert_break_file("WordBreakTest", 1944, leading: true) { |text| UnicodeUtil.each_word_boundary(text).to_a }
  end

  it "passes LineBreakTest" do
    assert_break_file("LineBreakTest", 19346, leading: false) { |text| UnicodeUtil.each_line_break(text).to_a }
  end

  it "passes NormalizationTest" do
    failures = [] of String
    listed = Set(Int32).new
    lines = 0
    part = ""
    each_fixture_line("NormalizationTest") do |line|
      if line.starts_with?('@')
        part = line
        next
      end
      lines += 1
      fields = line.split(';')
      c1, c2, c3, c4, c5 = {decode(fields[0]), decode(fields[1]), decode(fields[2]), decode(fields[3]), decode(fields[4])}
      listed << c1[0].ord if part == "@Part1"
      passed = {c1, c2, c3}.all? { |text| UnicodeUtil.to_nfc(text) == c2 && UnicodeUtil.to_nfd(text) == c3 } &&
               {c4, c5}.all? { |text| UnicodeUtil.to_nfc(text) == c4 && UnicodeUtil.to_nfd(text) == c5 }
      failures << line unless passed
    end
    failures.first(5).should be_empty
    lines.should eq(20171)

    (0..Char::MAX_CODEPOINT).each do |codepoint|
      next if 0xD800 <= codepoint <= 0xDFFF || listed.includes?(codepoint)
      text = codepoint.chr.to_s
      failures << codepoint.to_s(16) unless UnicodeUtil.to_nfc(text).same?(text) && UnicodeUtil.to_nfd(text).same?(text)
    end
    failures.first(5).should be_empty
  end
end
