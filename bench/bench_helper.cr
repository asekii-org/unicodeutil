require "benchmark"
require "../src/unicodeutil"

# Shared inputs and report groups. Every group compares like with like: one
# operation over several inputs, or several operations over one input.
module Bench
  SIZE = 64 * 1024

  CALCULATION = 100.milliseconds
  WARMUP      = 20.milliseconds

  SAMPLES = {
    "ascii"      => "The quick brown fox jumps over 13 lazy dogs, twice.\n",
    "latin"      => "Où êtes-vous né, señor Müller? Þetta er fínt. ",
    "decomposed" => "Ou\u0300 e\u0302tes-vous ne\u0301, sen\u0303or Mu\u0308ller? ",
    "arabic"     => "النص العربي يُكتب من اليمين إلى اليسار (123). ",
    "devanagari" => "क्षत्रिय हिन्दी में लिखा हुआ एक वाक्य है। ",
    "thai"       => "ภาษาไทยเขียนโดยไม่เว้นวรรคระหว่างคำ ",
    "cjk"        => "日本語の文章は、単語の間に空白を入れない。한국어 문장입니다. ",
    "emoji"      => "👩‍👩‍👧‍👦 🇫🇷🇩🇪 👍🏽 ❤️ 1️⃣ ",
    "invalid"    => String.new(Bytes[0x61, 0xFF, 0x62, 0xC3, 0x20, 0xE2, 0x82, 0x63, 0xF0, 0x9F, 0x20]),
  }

  # Each sample repeated up to `SIZE`.
  TEXTS = SAMPLES.transform_values { |sample| fill(sample) }

  # The characters of `TEXTS`, for operations on single characters.
  CHARS = TEXTS.transform_values(&.chars)

  # Strings as short as a label or a table cell, where setup cost dominates.
  SHORT = {
    "ascii" => "status",
    "latin" => "naïve",
    "cjk"   => "日本語",
    "emoji" => "👩‍💻",
  }

  # Texts without any safe point to resume from: one run fills all of `SIZE`.
  RUNS = {
    "flags"      => fill("🇫🇷"),
    "marks"      => "a" + fill("\u0301"),
    "zwj emoji"  => fill("👩\u200D"),
    "one letter" => fill("a"),
  }

  # Repeats *sample* up to `SIZE` bytes.
  def self.fill(sample : String) : String
    sample * (SIZE // sample.bytesize)
  end

  # Compares *action* across *inputs*, in one group.
  def self.each(title : String, inputs : Hash(String, T), &action : T -> Int32) : Nil forall T
    group(title) do |job|
      inputs.each { |name, input| job.report(name) { keep(action.call(input)) } }
    end
  end

  # Compares *actions* with each other, in one group per input.
  def self.compare(title : String, inputs : Hash(String, T), actions : Hash(String, Proc(T, Int32))) : Nil forall T
    inputs.each do |input_name, input|
      group("#{title}: #{input_name}") do |job|
        actions.each { |name, action| job.report(name) { keep(action.call(input)) } }
      end
    end
  end

  private def self.group(title : String, &) : Nil
    puts "\n#{title}"
    Benchmark.ips(calculation: CALCULATION, warmup: WARMUP, interactive: false) { |job| yield job }
  end

  # Makes the optimizer treat *value* as used, so that it keeps the measured work.
  private def self.keep(value : Int32) : Nil
    asm("" :: "r"(value) :: "volatile")
  end
end
