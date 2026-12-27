require "../bench_helper"

private BOUNDARIES = ->(text : String) do
  count = 0
  UnicodeUtil.each_grapheme_boundary(text) { count &+= 1 }
  count
end

private POSITIONS = 1024

# Sums *lookup* over evenly spaced byte offsets, most of them inside a character or cluster.
private def at_positions(text : String, & : Int32 -> Int32) : Int32
  step = text.bytesize // POSITIONS
  sum = 0
  POSITIONS.times { |index| sum &+= yield index &* step }
  sum
end

Bench.each("Grapheme boundaries, 64 KiB", Bench::TEXTS, &BOUNDARIES)
Bench.each("Grapheme boundaries, short string", Bench::SHORT, &BOUNDARIES)
Bench.each("Grapheme boundaries, one 64 KiB run", Bench::RUNS, &BOUNDARIES)

Bench.compare("Grapheme APIs, 64 KiB", Bench::TEXTS.select("ascii", "latin", "emoji"), {
  "boundary block"    => BOUNDARIES,
  "boundary iterator" => ->(text : String) { UnicodeUtil.each_grapheme_boundary(text).size },
  "segment block"     => ->(text : String) do
    bytes = 0
    UnicodeUtil.each_grapheme(text) { |segment| bytes &+= segment.bytesize }
    bytes
  end,
  "segment iterator" => ->(text : String) { UnicodeUtil.each_grapheme(text).sum(&.bytesize) },
  "stdlib block"     => ->(text : String) do
    count = 0
    text.each_grapheme { count &+= 1 }
    count
  end,
})

Bench.compare("Cursor, #{POSITIONS} offsets", Bench::TEXTS.select("ascii", "latin", "devanagari", "emoji"), {
  "previous"  => ->(text : String) { at_positions(text) { |at| UnicodeUtil.previous_grapheme_boundary(text, at) } },
  "next"      => ->(text : String) { at_positions(text) { |at| UnicodeUtil.next_grapheme_boundary(text, at) } },
  "floor"     => ->(text : String) { at_positions(text) { |at| UnicodeUtil.floor_grapheme_boundary(text, at) } },
  "ceil"      => ->(text : String) { at_positions(text) { |at| UnicodeUtil.ceil_grapheme_boundary(text, at) } },
  "boundary?" => ->(text : String) { at_positions(text) { |at| UnicodeUtil.grapheme_boundary?(text, at) ? 1 : 0 } },
})

Bench.compare("Cursor, middle of one 64 KiB run", Bench::RUNS, {
  "previous" => ->(text : String) { UnicodeUtil.previous_grapheme_boundary(text, text.bytesize // 2) },
  "next"     => ->(text : String) { UnicodeUtil.next_grapheme_boundary(text, text.bytesize // 2) },
})
