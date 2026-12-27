require "../../spec_helper"

LEGACY = UnicodeUtil::Cells::Policy.new(graphemes: false)
WIDE   = UnicodeUtil::Cells::Policy.new(ambiguous: 2)
RAW    = UnicodeUtil::Cells::Policy.new(escapes: false)

# Collects the `{offset, size, width}` of every cluster of *text*.
def clusters(text : String | Bytes, policy = UnicodeUtil::Cells::Policy.new) : Array({Int32, Int32, Int32})
  found = [] of {Int32, Int32, Int32}
  UnicodeUtil::Cells.each_cluster(text, policy) { |offset, size, width| found << {offset, size, width} }
  found
end

# Decodes a space-separated list of hexadecimal code points.
def hex(sequence : String) : String
  String.build { |io| sequence.split.each { |code| io << code.to_i(16).chr } }
end
