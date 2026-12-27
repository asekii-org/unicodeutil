require "../bench_helper"

private BOUNDARIES = ->(text : String) do
  count = 0
  UnicodeUtil.each_word_boundary(text) { count &+= 1 }
  count
end

# Text whose words the rules join across punctuation, which needs lookahead.
private JOINED = {
  "contractions" => Bench.fill("can't won't it's o'clock "),
  "numbers"      => Bench.fill("1,234.56 3.14 10:30 v1.2.3 "),
  "identifiers"  => Bench.fill("snake_case_name camelCase x86_64 "),
  "spaces"       => Bench.fill(" "),
}

Bench.each("Word boundaries, 64 KiB", Bench::TEXTS, &BOUNDARIES)
Bench.each("Word boundaries, short string", Bench::SHORT, &BOUNDARIES)
Bench.each("Word boundaries, joined words, 64 KiB", JOINED, &BOUNDARIES)
Bench.each("Word boundaries, one 64 KiB run", Bench::RUNS, &BOUNDARIES)

Bench.compare("Word APIs, 64 KiB", Bench::TEXTS.select("ascii", "latin", "cjk"), {
  "boundary block"    => BOUNDARIES,
  "boundary iterator" => ->(text : String) { UnicodeUtil.each_word_boundary(text).size },
  "segment block"     => ->(text : String) do
    bytes = 0
    UnicodeUtil.each_word(text) { |segment| bytes &+= segment.bytesize }
    bytes
  end,
  "segment iterator" => ->(text : String) { UnicodeUtil.each_word(text).sum(&.bytesize) },
})
