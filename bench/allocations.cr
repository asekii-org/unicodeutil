# Runs every operation once per text, for `bench/allocations.sh`.
#
# `allocations_tracer` logs each allocation of the whole program to stderr, from
# the start of the runtime on. The markers tell the script which ones to count.
# Keep this file apart from the timing benchmarks, which the logging would distort.
require "allocations_tracer"
require "./bench_helper"

private OPERATIONS = {
  "grapheme boundary block"    => ->(text : String) { UnicodeUtil.each_grapheme_boundary(text) { } },
  "grapheme boundary iterator" => ->(text : String) { UnicodeUtil.each_grapheme_boundary(text).each { } },
  "grapheme segment block"     => ->(text : String) { UnicodeUtil.each_grapheme(text) { } },
  "grapheme segment iterator"  => ->(text : String) { UnicodeUtil.each_grapheme(text).each { } },
  "grapheme cursor"            => ->(text : String) do
    middle = text.bytesize // 2
    UnicodeUtil.previous_grapheme_boundary(text, middle)
    UnicodeUtil.next_grapheme_boundary(text, middle)
    UnicodeUtil.floor_grapheme_boundary(text, middle)
    UnicodeUtil.ceil_grapheme_boundary(text, middle)
    UnicodeUtil.grapheme_boundary?(text, middle)
    nil
  end,
  "word boundary block"    => ->(text : String) { UnicodeUtil.each_word_boundary(text) { } },
  "word boundary iterator" => ->(text : String) { UnicodeUtil.each_word_boundary(text).each { } },
  "word segment block"     => ->(text : String) { UnicodeUtil.each_word(text) { } },
  "word segment iterator"  => ->(text : String) { UnicodeUtil.each_word(text).each { } },
  "line break block"       => ->(text : String) { UnicodeUtil.each_line_break(text) { } },
  "line break iterator"    => ->(text : String) { UnicodeUtil.each_line_break(text).each { } },
  "display width"          => ->(text : String) { UnicodeUtil.display_width(text); nil },
  "to_nfc"                 => ->(text : String) { UnicodeUtil.to_nfc(text); nil },
  "to_nfc io"              => ->(text : String) { OUTPUT.clear; UnicodeUtil.to_nfc(text, OUTPUT) },
  "to_nfd"                 => ->(text : String) { UnicodeUtil.to_nfd(text); nil },
  "to_nfd io"              => ->(text : String) { OUTPUT.clear; UnicodeUtil.to_nfd(text, OUTPUT) },
  "character properties"   => ->(text : String) do
    text.each_char do |char|
      UnicodeUtil.properties(char)
      UnicodeUtil.script_extensions(char)
      UnicodeUtil.bidi_mirroring(char)
      UnicodeUtil.canonical_decomposition(char)
      UnicodeUtil.compose(char, '\u0301')
    end
  end,
}

# Large enough for every result, so that only the library's own allocations show.
private OUTPUT = IO::Memory.new(Bench::SIZE * 4)

# Writes *line* to stderr without allocating, which would add to the log.
private def mark(line : String) : Nil
  LibC.write(2, line, line.bytesize)
end

filter = ARGV.first? || ""
selected = OPERATIONS.select { |name, _| name.includes?(filter) }
abort "no operation matches #{filter.inspect}; known: #{OPERATIONS.keys.join(", ")}" if selected.empty?

selected.each do |name, action|
  Bench::TEXTS.each do |text_name, text|
    start = "# begin #{name}: #{text_name}\n"
    mark start
    action.call(text)
    mark "# end\n"
  end
end
