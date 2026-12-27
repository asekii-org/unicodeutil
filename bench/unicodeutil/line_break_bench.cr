require "../bench_helper"

private BREAKS = ->(text : String) do
  count = 0
  UnicodeUtil.each_line_break(text) { count &+= 1 }
  count
end

private MARKUP = {
  "urls"    => Bench.fill("https://example.com/a/b?c=d&e=f#g "),
  "numbers" => Bench.fill("$1,234.56 (50%) -7 12/31 "),
  "quotes"  => Bench.fill("« Bonjour », “hello”, 'hi' (\"there\"). "),
  "lines"   => Bench.fill("one\r\ntwo\n"),
}

private def breaks(text : String, strictness : UnicodeUtil::LineBreakStrictness = :strict,
                   word_option : UnicodeUtil::LineBreakWordOption = :normal, ja_zh : Bool = false) : Int32
  count = 0
  UnicodeUtil.each_line_break(text, strictness: strictness, word_option: word_option, ja_zh: ja_zh) { count &+= 1 }
  count
end

Bench.each("Line breaks, 64 KiB", Bench::TEXTS, &BREAKS)
Bench.each("Line breaks, short string", Bench::SHORT, &BREAKS)
Bench.each("Line breaks, punctuation, 64 KiB", MARKUP, &BREAKS)
Bench.each("Line breaks, one 64 KiB run", Bench::RUNS, &BREAKS)

Bench.compare("Line break APIs, 64 KiB", Bench::TEXTS.select("ascii", "cjk"), {
  "block"    => BREAKS,
  "iterator" => ->(text : String) { UnicodeUtil.each_line_break(text).size },
})

Bench.compare("Line break options, 64 KiB", Bench::TEXTS.select("ascii", "cjk"), {
  "defaults"            => BREAKS,
  "strictness normal"   => ->(text : String) { breaks(text, strictness: :normal) },
  "strictness loose"    => ->(text : String) { breaks(text, strictness: :loose) },
  "strictness anywhere" => ->(text : String) { breaks(text, strictness: :anywhere) },
  "keep_all"            => ->(text : String) { breaks(text, word_option: :keep_all) },
  "break_all"           => ->(text : String) { breaks(text, word_option: :break_all) },
  "loose ja_zh"         => ->(text : String) { breaks(text, strictness: :loose, ja_zh: true) },
})
