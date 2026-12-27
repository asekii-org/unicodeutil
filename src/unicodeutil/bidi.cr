module UnicodeUtil
  # Values of the Bidi_Paired_Bracket_Type property (UAX #9).
  enum BidiPairedBracketType : UInt8
    None  = 0
    Open  = 1
    Close = 2
  end

  # Describes how a character mirrors in right-to-left text.
  struct BidiMirroring
    # Returns the character with the mirrored glyph, or `nil` if there is none.
    getter glyph : Char?
    getter? mirrored : Bool
    getter paired_bracket_type : BidiPairedBracketType

    # :nodoc:
    def initialize(@glyph : Char?, @mirrored : Bool, @paired_bracket_type : BidiPairedBracketType)
    end
  end

  # Returns the bidirectional mirroring data of *char*.
  def self.bidi_mirroring(char : Char) : BidiMirroring
    return BidiMirroring.new(nil, false, :none) unless bidi_mirrored?(char)

    cp = char.ord.to_u32!
    index = Lookup.find(BIDI_MIRROR_BRACKETS, cp) { |entry| entry & 0x1FFFFF }
    return BidiMirroring.new(nil, true, :none) unless index

    entry = BIDI_MIRROR_BRACKETS.unsafe_fetch(index)
    payload = entry >> 24
    glyph = entry.bit(23) == 1 ? BIDI_MIRROR_OVERFLOW.unsafe_fetch(payload) : cp &+ payload.to_u8!.to_i8!
    BidiMirroring.new(glyph.unsafe_chr, true, BidiPairedBracketType.new(((entry >> 21) & 3).to_u8!))
  end

  # Returns the canonical equivalent of the bracket *char*, or *char* itself.
  def self.canonical_bracket(char : Char) : Char
    case char
    when '\u2329' then '\u3008'
    when '\u232A' then '\u3009'
    else               char
    end
  end

  # Returns `true` if *actual* closes a bracket pair that expects *expected*, canonical equivalents included.
  def self.brackets_match?(expected : Char, actual : Char) : Bool
    canonical_bracket(expected) == canonical_bracket(actual)
  end
end
