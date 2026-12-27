require "../bench_helper"

private NFC = ->(text : String) { UnicodeUtil.to_nfc(text).bytesize }
private NFD = ->(text : String) { UnicodeUtil.to_nfd(text).bytesize }

# Texts that need more than a table lookup per character.
private REORDERED = {
  "hangul syllables" => Bench.fill("한국어문장입니다"),
  "hangul jamo"      => Bench.fill("\u1112\u1161\u11AB\u1100\u116E\u11A8"),
  "marks in order"   => Bench.fill("a\u0316\u0301"),
  "marks reversed"   => Bench.fill("a\u0301\u0316"),
  "eight marks"      => Bench.fill("a\u0315\u0301\u0316\u0327\u0300\u0323\u0302\u031B"),
  "singletons"       => Bench.fill("\u212B\u2126\u212A"),
}

private BUFFER = IO::Memory.new(Bench::SIZE * 4)

private def written(& : IO::Memory -> _) : Int32
  BUFFER.clear
  yield BUFFER
  BUFFER.bytesize
end

{"NFC" => NFC, "NFD" => NFD}.each do |form, action|
  Bench.each("#{form}, 64 KiB", Bench::TEXTS, &action)
  Bench.each("#{form}, short string", Bench::SHORT, &action)
  Bench.each("#{form}, reordering and Hangul, 64 KiB", REORDERED, &action)
end

Bench.compare("Normalization APIs, 64 KiB", Bench::TEXTS.select("ascii", "latin", "decomposed", "cjk"), {
  "to_nfc"     => NFC,
  "to_nfc io"  => ->(text : String) { written { |io| UnicodeUtil.to_nfc(text, io) } },
  "stdlib nfc" => ->(text : String) { text.unicode_normalize(:nfc).bytesize },
  "to_nfd"     => NFD,
  "to_nfd io"  => ->(text : String) { written { |io| UnicodeUtil.to_nfd(text, io) } },
  "stdlib nfd" => ->(text : String) { text.unicode_normalize(:nfd).bytesize },
})

Bench.compare("Canonical data per character", Bench::CHARS.select("ascii", "latin", "decomposed", "cjk"), {
  "canonical_combining_class" => ->(chars : Array(Char)) { chars.sum(0) { |char| UnicodeUtil.canonical_combining_class(char).to_i } },
  "canonical_decomposition"   => ->(chars : Array(Char)) { chars.count { |char| UnicodeUtil.canonical_decomposition(char)[1] } },
  "compose"                   => ->(chars : Array(Char)) { chars.count { |char| UnicodeUtil.compose(char, '\u0301') } },
})
