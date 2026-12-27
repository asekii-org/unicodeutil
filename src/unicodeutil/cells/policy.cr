module UnicodeUtil::Cells
  # Configures how text maps to cells, to match the terminal it is drawn on.
  #
  # - *ambiguous*: cells of an East Asian Ambiguous code point, 1 or 2 (as CJK terminals draw them).
  # - *graphemes*: `true` places grapheme clusters in cells as kitty's algorithm does (mode 2027
  #   terminals); `false` places code points as terminals without grapheme support do: every code
  #   point with a width starts a cell, and variation selectors change nothing.
  # - *escapes*: `true` reads escape sequences (SGR, OSC 8 hyperlinks, ...) as kitty's parser does,
  #   taking no cells; `false` makes ESC a plain C0 control and what follows it text.
  #
  # ```
  # UnicodeUtil::Cells.of("±", UnicodeUtil::Cells::Policy.new(ambiguous: 2))                              # => 2
  # UnicodeUtil::Cells.of("\u{1F469}\u{200D}\u{1F4BB}", UnicodeUtil::Cells::Policy.new(graphemes: false)) # => 4
  # UnicodeUtil::Cells.of("\e[1mbold\e[0m", UnicodeUtil::Cells::Policy.new(escapes: false))               # => 10
  # ```
  struct Policy
    getter ambiguous : Int32
    getter? graphemes : Bool
    getter? escapes : Bool
    @classes : UInt8

    # Creates a policy. Raises `ArgumentError` unless *ambiguous* is 1 or 2.
    def initialize(@ambiguous : Int32 = 1, @graphemes : Bool = true, @escapes : Bool = true)
      unless @ambiguous == 1 || @ambiguous == 2
        raise ArgumentError.new("ambiguous width must be 1 or 2, not #{@ambiguous}")
      end
      @classes = (0b10_01_00 | (@ambiguous << 6)).to_u8!
    end

    # Returns the cells a code point with *props* takes on its own: 0, 1 or 2. Controls and invalid
    # code points are the caller's: `UnicodeUtil::Cells.of` gives them 0.
    @[AlwaysInline]
    def cells(props : Properties) : Int32
      ((@classes >> (props.cell_class << 1)) & 3).to_i32!
    end
  end
end
