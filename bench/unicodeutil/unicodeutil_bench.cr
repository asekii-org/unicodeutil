require "../bench_helper"

private SIZE = 64 * 1024

private def fill(sample : String) : String
  sample * (SIZE // sample.bytesize)
end

private TEXTS = {
  "ascii"      => fill("The quick brown fox jumps over 13 lazy dogs, twice.\n"),
  "latin"      => fill("Où êtes-vous né, señor Müller? Þetta er fínt. "),
  "decomposed" => fill("Ou\u0300 e\u0302tes-vous ne\u0301, sen\u0303or Mu\u0308ller? "),
  "cjk"        => fill("日本語の文章は、単語の間に空白を入れない。한국어 문장입니다. "),
  "emoji"      => fill("👩‍👩‍👧‍👦 🇫🇷🇩🇪 👍🏽 ❤️ 1️⃣ "),
}

TEXTS.each do |name, text|
  chars = text.chars

  Benchmark.ips(calculation: 100.milliseconds, warmup: 20.milliseconds, interactive: false) do |benchmark|
    benchmark.report("#{name} properties 64 KiB") do
      chars.count { |char| UnicodeUtil.properties(char).xid_continue? }
    end
    benchmark.report("#{name} to_nfc 64 KiB") { UnicodeUtil.to_nfc(text) }
    benchmark.report("#{name} to_nfd 64 KiB") { UnicodeUtil.to_nfd(text) }
    benchmark.report("#{name} graphemes 64 KiB") do
      count = 0
      UnicodeUtil.each_grapheme_boundary(text) { count &+= 1 }
      count
    end
    benchmark.report("#{name} display_width 64 KiB") { UnicodeUtil.display_width(text) }
    benchmark.report("#{name} words 64 KiB") do
      count = 0
      UnicodeUtil.each_word_boundary(text) { count &+= 1 }
      count
    end
    benchmark.report("#{name} line breaks 64 KiB") do
      count = 0
      UnicodeUtil.each_line_break(text) { count &+= 1 }
      count
    end
  end
end
