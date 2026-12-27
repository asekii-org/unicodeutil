require "compress/gzip"
require "./cells_helper"

private FIXTURES = "#{__DIR__}/../../fixtures/unicode"

# Yields each data line of the fixture *name* with its semicolon-separated fields.
private def each_entry(name : String, & : String, Array(String) ->)
  Compress::Gzip::Reader.open("#{FIXTURES}/#{name}.txt.gz") do |gzip|
    gzip.each_line do |line|
      data = line.partition('#')[0]
      next if data.blank?
      yield line, data.split(';').map(&.strip)
    end
  end
end

describe UnicodeUtil::Cells do
  it "gives every emoji of emoji-test.txt one cluster of two cells" do
    checked = 0
    failures = [] of String
    each_entry("emoji-test") do |line, fields|
      next unless fields[1]?.in?("fully-qualified", "component")
      checked += 1
      text = hex(fields[0])
      failures << line unless clusters(text).size == 1 && UnicodeUtil::Cells.of(text) == 2
    end
    failures.should be_empty
    checked.should be > 3000
  end

  it "applies the selectors of emoji-variation-sequences.txt" do
    checked = 0
    failures = [] of String
    each_entry("emoji-variation-sequences") do |line, fields|
      next if fields.size < 2
      checked += 1
      expected = fields[1] == "emoji style" ? 2 : 1
      failures << line unless UnicodeUtil::Cells.of(hex(fields[0])) == expected
    end
    failures.should be_empty
    checked.should be > 300
  end
end
