module UnicodeUtil
  enum GeneralCategory
    # Returns `true` for nonspacing, enclosing and spacing marks.
    def mark? : Bool
      nonspacing_mark? || enclosing_mark? || spacing_mark?
    end
  end

  enum EastAsianWidth
    # Returns `true` for the fullwidth, wide and halfwidth values.
    def east_asian? : Bool
      fullwidth? || wide? || halfwidth?
    end
  end

  enum Script
    # Returns `true` for `Common`, `Inherited` and `Unknown`, which take the script of their context.
    def neutral? : Bool
      common? || inherited? || unknown?
    end

    # Returns `true` for the scripts of Chinese, Japanese and Korean text.
    def cjk? : Bool
      han? || hiragana? || katakana? || hangul? || bopomofo?
    end
  end

  {% begin %}
    {%
      # name, type, lowest bit, mask, documentation
      values = [
        {"script", Script, 0, 0xFF, "Script"},
        {"general_category", GeneralCategory, 8, 0x1F, "General_Category"},
        {"east_asian_width", EastAsianWidth, 13, 0x7, "East_Asian_Width"},
        {"bidi_class", BidiClass, 16, 0x1F, "Bidi_Class"},
        {"indic_conjunct_break", IndicConjunctBreak, 21, 0x3, "Indic_Conjunct_Break"},
        {"grapheme_cluster_break", GraphemeClusterBreak, 24, 0x1F, "Grapheme_Cluster_Break"},
        {"word_break", WordBreak, 29, 0x1F, "Word_Break"},
        {"line_break_class", LineBreakClass, 34, 0x3F, "Line_Break"},
      ]
      # name, bit, documentation
      flags = [
        {"bidi_mirrored?", 23, "Bidi_Mirrored"},
        {"emoji?", 40, "Emoji"},
        {"emoji_presentation?", 41, "Emoji_Presentation"},
        {"emoji_modifier?", 42, "Emoji_Modifier"},
        {"emoji_modifier_base?", 43, "Emoji_Modifier_Base"},
        {"extended_pictographic?", 44, "Extended_Pictographic"},
        {"variation_selector?", 45, "Variation_Selector"},
        {"regional_indicator?", 46, "Regional_Indicator"},
        {"xid_start?", 47, "XID_Start"},
        {"xid_continue?", 48, "XID_Continue"},
        {"id_start?", 49, "ID_Start"},
        {"id_continue?", 50, "ID_Continue"},
      ]
    %}

    # Holds all table properties of one character.
    #
    # Fetch it once with `UnicodeUtil.properties` to read several properties of the
    # same character.
    struct Properties
      # :nodoc:
      def initialize(@bits : UInt64)
      end

      # Returns the terminal columns of the character on its own.
      #
      # :nodoc:
      def columns : Int32
        ((@bits >> 51) & 3).to_i32!
      end

      # Returns `true` if two such characters in a row are always separate
      # grapheme clusters.
      def plain? : Bool
        @bits.bit(53) == 1
      end

      # Returns `true` if the character is a starter that NFC keeps and never
      # composes with a preceding character.
      #
      # :nodoc:
      def nfc_inert? : Bool
        @bits.bit(54) == 1
      end

      # Returns `true` if the character is a starter that NFD keeps.
      #
      # :nodoc:
      def nfd_inert? : Bool
        @bits.bit(55) == 1
      end

      # Returns the cell class: 0, 1 or 2 cells, or 3 for East Asian Ambiguous.
      #
      # :nodoc:
      def cell_class : Int32
        ((@bits >> 56) & 3).to_i32!
      end

      # Returns `true` if a variation selector can change the character's cells.
      #
      # :nodoc:
      def emoji_base? : Bool
        @bits.bit(58) == 1
      end

      # Returns `true` if the character never takes part in text: U+0000, DEL, a
      # C1 control, a surrogate or a noncharacter.
      def invalid? : Bool
        @bits.bit(59) == 1
      end

      # Returns `true` if the character widens the one-cell cluster it joins.
      #
      # :nodoc:
      def widens? : Bool
        grapheme_cluster_break.spacing_mark? && (cell_class == 1 || cell_class == 2)
      end

      {% for value in values %}
        # Returns the {{ value[4].id }} property.
        def {{ value[0].id }} : {{ value[1] }}
          {{ value[1] }}.new(((@bits >> {{ value[2] }}) & {{ value[3] }}).to_u8!)
        end
      {% end %}

      {% for flag in flags %}
        # Returns `true` if the character has the {{ flag[2].id }} property.
        def {{ flag[0].id }} : Bool
          @bits.bit({{ flag[1] }}) == 1
        end
      {% end %}
    end

    # Returns all table properties of *char*.
    def self.properties(char : Char) : Properties
      Properties.new(Lookup.packed(char.ord.to_u32!))
    end

    # Returns all table properties of the code point *codepoint*, which may be a
    # surrogate. A value outside the code space has the properties of U+0000.
    def self.properties(codepoint : Int32 | UInt32) : Properties
      value = codepoint.to_u32!
      Properties.new(Lookup.packed(value > 0x10FFFF ? 0_u32 : value))
    end

    {% for value in values %}
      # Returns the {{ value[4].id }} property of *char*.
      def self.{{ value[0].id }}(char : Char) : {{ value[1] }}
        properties(char).{{ value[0].id }}
      end
    {% end %}

    {% for flag in flags %}
      # Returns `true` if *char* has the {{ flag[2].id }} property.
      def self.{{ flag[0].id }}(char : Char) : Bool
        properties(char).{{ flag[0].id }}
      end
    {% end %}
  {% end %}
end
