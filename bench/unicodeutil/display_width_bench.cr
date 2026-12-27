require "../bench_helper"

private WIDTH = ->(text : String) { UnicodeUtil.display_width(text) }

# ASCII up to the last character, to show what leaving the ASCII path costs.
private MOSTLY_ASCII = {
  "all ascii"       => "a" * Bench::SIZE,
  "accent at end"   => "a" * (Bench::SIZE - 2) + "é",
  "accent at start" => "é" + "a" * (Bench::SIZE - 2),
  "control chars"   => Bench.fill("col\tcol\e[0m\n"),
}

Bench.each("Display width, 64 KiB", Bench::TEXTS, &WIDTH)
Bench.each("Display width, short string", Bench::SHORT, &WIDTH)
Bench.each("Display width, mostly ASCII, 64 KiB", MOSTLY_ASCII, &WIDTH)
Bench.each("Display width, one 64 KiB run", Bench::RUNS, &WIDTH)

Bench.compare("Display width APIs, 64 KiB", Bench::TEXTS.select("ascii", "cjk", "emoji"), {
  "whole string" => WIDTH,
  "per segment"  => ->(text : String) do
    width = 0
    UnicodeUtil.each_grapheme(text) { |segment| width &+= segment.display_width }
    width
  end,
})
