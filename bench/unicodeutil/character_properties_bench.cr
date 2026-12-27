require "../bench_helper"

private BRACKETS = {
  "brackets" => Bench.fill("f(a[0]) {<b>} ⟨c⟩「d」≤").chars,
  "letters"  => Bench::CHARS["latin"],
}

Bench.each("Properties of every character, 64 KiB of text", Bench::CHARS) do |chars|
  chars.count { |char| UnicodeUtil.properties(char).xid_continue? }
end

Bench.compare("Reading four properties, 64 KiB of text", Bench::CHARS.select("ascii", "cjk"), {
  "properties once" => ->(chars : Array(Char)) do
    chars.count do |char|
      properties = UnicodeUtil.properties(char)
      properties.script.latin? || properties.emoji? || properties.general_category.mark? || properties.east_asian_width.wide?
    end
  end,
  "four shortcuts" => ->(chars : Array(Char)) do
    chars.count do |char|
      UnicodeUtil.script(char).latin? || UnicodeUtil.emoji?(char) || UnicodeUtil.general_category(char).mark? || UnicodeUtil.east_asian_width(char).wide?
    end
  end,
})

Bench.compare("Marks, 64 KiB of text", Bench::CHARS.select("ascii", "decomposed", "devanagari"), {
  "general_category" => ->(chars : Array(Char)) { chars.count { |char| UnicodeUtil.general_category(char).mark? } },
  "stdlib mark?"     => ->(chars : Array(Char)) { chars.count(&.mark?) },
})

Bench.compare("Scripts, 64 KiB of text", Bench::CHARS.select("ascii", "arabic", "devanagari", "cjk"), {
  "script"            => ->(chars : Array(Char)) { chars.count { |char| UnicodeUtil.script(char).neutral? } },
  "script_extensions" => ->(chars : Array(Char)) { chars.sum(0) { |char| UnicodeUtil.script_extensions(char).size } },
  "script_extension?" => ->(chars : Array(Char)) { chars.count { |char| UnicodeUtil.script_extension?(char, :han) } },
})

Bench.compare("Brackets, 64 KiB of text", BRACKETS, {
  "bidi_mirrored?"  => ->(chars : Array(Char)) { chars.count { |char| UnicodeUtil.bidi_mirrored?(char) } },
  "bidi_mirroring"  => ->(chars : Array(Char)) { chars.count { |char| UnicodeUtil.bidi_mirroring(char).glyph } },
  "brackets_match?" => ->(chars : Array(Char)) { chars.count { |char| UnicodeUtil.brackets_match?(')', char) } },
})
