module UnicodeUtil
  # Strictness levels of the CSS Text 3 `line-break` property.
  enum LineBreakStrictness : UInt8
    Loose
    Normal
    Strict
    # Breaks around every grapheme cluster.
    Anywhere
  end

  # Modes of the CSS Text 3 `word-break` property.
  enum LineBreakWordOption : UInt8
    Normal
    # Lets letters and digits break like ideographs.
    BreakAll
    # Forbids breaks between letters, ideographs included.
    KeepAll
  end

  # One character as the line break rules see it: its class after LB1 and the
  # CSS tailoring, and after LB10 for a mark that has no base.
  private struct LineToken
    getter code : UInt32
    getter line_class : LineBreakClass

    def initialize(@code : UInt32, @properties : Properties, @line_class : LineBreakClass, @lone_mark : Bool = false)
    end

    # Whether a character of class ComplexContext is a mark (LB1).
    def self.combining?(properties : Properties) : Bool
      category = properties.general_category
      category.nonspacing_mark? || category.spacing_mark?
    end

    # LB10: a mark without a base acts as *line_class*.
    def as_lone_mark(line_class : LineBreakClass) : LineToken
      LineToken.new(@code, @properties, line_class, true)
    end

    def is?(set : LB) : Bool
      set.includes?(LB.new(1_u64 << @line_class.value))
    end

    def mark? : Bool
      is?(LB[CM, ZWJ])
    end

    # Classes that LB9 does not attach marks to. LB6 and LB7 forbid a break
    # before the same classes.
    def barrier? : Bool
      is?(LB[BK, CR, LF, NL, SP, ZW])
    end

    def zwj? : Bool
      @properties.line_break_class.zwj?
    end

    def east_asian? : Bool
      !@lone_mark && @properties.east_asian_width.east_asian?
    end

    def initial_quote? : Bool
      is?(LB[QU]) && @properties.general_category.initial_punctuation?
    end

    def final_quote? : Bool
      is?(LB[QU]) && @properties.general_category.final_punctuation?
    end

    # The bases of LB28a.
    def aksara? : Bool
      is?(LB[AK, AS]) || dotted_circle?
    end

    def dotted_circle? : Bool
      @code == 0x25CC
    end

    # The bases of LB30b.
    def emoji_base? : Bool
      is?(LB[EB]) || (@properties.extended_pictographic? && @properties.general_category.unassigned?)
    end

    # Whether `word-break: keep-all` joins this character to its neighbours.
    def keep_all? : Bool
      raw = @properties.line_break_class
      return !LineToken.combining?(@properties) if raw.complex_context?
      LB[AI, AL, ID, NU, HY, H2, H3, JL, JV, JT, CJ, XX, SG].includes?(LB.new(1_u64 << raw.value))
    end
  end

  # What stands before the current run of spaces, for the rules that look
  # through spaces (LB8, LB14 to LB17).
  private enum SpaceRun : UInt8
    None
    ZeroWidth
    Open
    Close
    BreakBoth
    InitialQuote
  end

  # Progress through a number (LB25).
  private enum NumericRun : UInt8
    None
    Digits
    Closed
  end

  # Finds line break opportunities (UAX #14) from left to right. The text
  # follows a virtual mandatory break, which makes offset 0 the first boundary
  # and gives the start-of-text rules their context.
  private struct LineCursor
    @position : Int32 = 0
    @previous : LineToken = LineToken.new(0x0A_u32, UnicodeUtil.properties('\n'), :mandatory_break)
    # Whether the token before `@previous` is East Asian.
    @before_east_asian : Bool = false
    @after_zwj : Bool = false
    @space_run : SpaceRun = :none
    @numeric_run : NumericRun = :none
    # `@previous` is an initial quote that LB15a keeps with what follows.
    @opening_quote : Bool = false
    # `@previous` is a hyphen that starts a word (LB20a).
    @word_initial_hyphen : Bool = false
    # `@previous` is a hyphen after a Hebrew letter (LB21a).
    @hebrew_hyphen : Bool = false
    # `@previous` is a virama after an aksara (LB28a).
    @aksara_virama : Bool = false
    # `@previous` is the first half of a flag (LB30a).
    @flag_open : Bool = false

    def initialize(@text : String, @strictness : LineBreakStrictness, @word_option : LineBreakWordOption, @ja_zh : Bool)
    end

    def next : Int32?
      return if @position == CURSOR_DONE
      size = @text.bytesize
      at = @position
      while at < size
        code, width = Text.decode(@text, at)
        after = at &+ width
        token = classify(code)
        if token.line_class.alphabetic? && @previous.line_class.alphabetic?
          # LB28. A letter leaves no rule state behind, so only the last two
          # letters of a run matter.
          @before_east_asian = @previous.east_asian?
          @after_zwj = false
          @previous = token
          run_end = Text.letters_end(@text, after)
          if run_end > after
            @before_east_asian = run_end &- after == 1 && token.east_asian?
            @previous = classify(@text.to_unsafe[run_end &- 1].to_u32!)
            after = run_end
          end
        elsif token.mark? && !@previous.barrier?
          @after_zwj = token.zwj?
        else
          token = token.as_lone_mark(letter_class) if token.mark?
          breaks = break_before?(token, after)
          push(token)
          if breaks
            @position = after
            return at
          end
        end
        at = after
      end
      @position = CURSOR_DONE
      size
    end

    private def letter_class : LineBreakClass
      @word_option.break_all? ? LineBreakClass::Ideographic : LineBreakClass::Alphabetic
    end

    # LB1 with the class changes of the CSS options.
    private def classify(code : UInt32) : LineToken
      properties = Properties.new(Lookup.packed(code))
      raw = properties.line_break_class
      resolved =
        case raw
        when .complex_context?
          LineToken.combining?(properties) ? LineBreakClass::CombiningMark : letter_class
        when .alphabetic?, .ambiguous?, .surrogate?, .unknown?
          letter_class
        when .numeric?
          @word_option.break_all? ? LineBreakClass::Ideographic : raw
        when .conditional_japanese_starter?
          @word_option.break_all? || !@strictness.strict? ? LineBreakClass::Ideographic : LineBreakClass::Nonstarter
        else
          raw
        end
      LineToken.new(code, properties, resolved)
    end

    # Makes *token* the previous token and updates the rule state.
    private def push(token : LineToken) : Nil
      previous = @previous
      if token.is?(LB[QU, HY, HH, VI, RI, NU, SY, IS, CL, CP, OP, B2, ZW])
        hyphen = token.is?(LB[HY, HH])
        @opening_quote = token.initial_quote? && previous.is?(LB[BK, CR, LF, NL, OP, QU, GL, SP, ZW])
        @word_initial_hyphen = hyphen && previous.is?(LB[BK, CR, LF, NL, SP, ZW, CB, GL])
        @hebrew_hyphen = hyphen && previous.is?(LB[HL])
        @aksara_virama = token.is?(LB[VI]) && previous.aksara?
        @flag_open = token.is?(LB[RI]) && !@flag_open
        @numeric_run = numeric_run_after(token)
        @space_run = space_run_after(token)
      else
        @opening_quote = @word_initial_hyphen = @hebrew_hyphen = @aksara_virama = @flag_open = false
        @numeric_run = NumericRun::None
        @space_run = SpaceRun::None unless token.is?(LB[SP])
      end
      @before_east_asian = previous.east_asian?
      @after_zwj = token.zwj?
      @previous = token
    end

    private def numeric_run_after(token : LineToken) : NumericRun
      return NumericRun::Digits if token.is?(LB[NU])
      return NumericRun::None unless @numeric_run.digits?
      return NumericRun::Digits if token.is?(LB[SY, IS])
      token.is?(LB[CL, CP]) ? NumericRun::Closed : NumericRun::None
    end

    # Expects `@opening_quote` to describe *token* already.
    private def space_run_after(token : LineToken) : SpaceRun
      case token.line_class
      when .zw_space?                               then SpaceRun::ZeroWidth
      when .open_punctuation?                       then SpaceRun::Open
      when .close_punctuation?, .close_parenthesis? then SpaceRun::Close
      when .break_both?                             then SpaceRun::BreakBoth
      else
        @opening_quote ? SpaceRun::InitialQuote : SpaceRun::None
      end
    end

    # Whether a break is allowed between `@previous` and *right*. *after* is
    # the offset behind *right*, where lookahead starts.
    private def break_before?(right : LineToken, after : Int32) : Bool
      left = @previous
      return true if left.is?(LB[BK, LF, NL])
      return !right.is?(LB[LF]) if left.is?(LB[CR])
      return false if right.barrier?
      return true if @space_run.zero_width?
      return false if @after_zwj || left.is?(LB[WJ]) || right.is?(LB[WJ])
      return false if @word_option.keep_all? && left.keep_all? && right.keep_all?
      return true if !@strictness.strict? && relaxed_break?(right, after)

      case (LB_PAIR_TABLE.unsafe_fetch(left.line_class.value) >> (right.line_class.value &* 2)) & 3
      when 0 then true
      when 1 then false
      else        context_break?(right, after)
      end
    end

    # Decides the pairs that need more than their two classes.
    private def context_break?(right : LineToken, after : Int32) : Bool
      left = @previous
      return false if left.is?(LB[OP]) || @opening_quote
      if left.is?(LB[SP])
        return false if @space_run.open? || @space_run.initial_quote?
        return false if closing_quote?(right, after)
        return next_is?(after, LB[NU]) if right.is?(LB[IS])
        return false if @space_run.close? && right.is?(LB[NS])
        return !(@space_run.break_both? && right.is?(LB[B2]))
      end
      return false if closing_quote?(right, after) || quote_joins?(right, after)
      return true if left.is?(LB[CB]) || right.is?(LB[CB])
      return false if @word_initial_hyphen && right.is?(LB[AL, HL])
      return false if right.is?(LB[BA, HH, HY, NS]) || left.is?(LB[BB])
      return false if @hebrew_hyphen && !right.is?(LB[HL])
      !(letters_join?(right) || number_joins?(right, after) || syllable_joins?(right, after) || emoji_joins?(right))
    end

    # LB15b: a final quote stays with what precedes it, unless a word follows.
    private def closing_quote?(right : LineToken, after : Int32) : Bool
      return false unless right.final_quote?
      following = peek(after)
      following.nil? || following[0].is?(LB[SP, GL, WJ, CL, QU, CP, EX, IS, SY, BK, CR, LF, NL, ZW])
    end

    # LB19 and LB19a: quotes join their neighbours, except between East Asian
    # characters.
    private def quote_joins?(right : LineToken, after : Int32) : Bool
      left = @previous
      if right.is?(LB[QU])
        return true if !right.initial_quote? || !left.east_asian?
        following = peek(after)
        return true if following.nil? || !following[0].east_asian?
      end
      left.is?(LB[QU]) && (!left.final_quote? || !right.east_asian? || !@before_east_asian)
    end

    # LB21b, LB22 to LB24, LB28, LB29 and LB30.
    private def letters_join?(right : LineToken) : Bool
      left = @previous
      return true if right.is?(LB[IN])
      if right.is?(LB[AL, HL])
        return true if left.is?(LB[AL, HL, NU, PR, PO, IS])
        return true if left.is?(LB[SY]) && right.is?(LB[HL])
      end
      return true if left.is?(LB[AL, HL]) && right.is?(LB[NU, PR, PO])
      return true if left.is?(LB[PR]) && right.is?(LB[ID, EB, EM])
      return true if left.is?(LB[ID, EB, EM]) && right.is?(LB[PO])
      return true if left.is?(LB[AL, HL, NU]) && right.is?(LB[OP]) && !right.east_asian?
      left.is?(LB[CP]) && !left.east_asian? && right.is?(LB[AL, HL, NU])
    end

    # LB25.
    private def number_joins?(right : LineToken, after : Int32) : Bool
      left = @previous
      return true if right.is?(LB[PO, PR]) && !@numeric_run.none?
      return true if right.is?(LB[NU]) && (@numeric_run.digits? || left.is?(LB[PR, PO, HY, IS]))
      return false unless left.is?(LB[PR, PO]) && right.is?(LB[OP])
      return false unless following = peek(after)
      token, token_end = following
      token.is?(LB[NU]) || (token.is?(LB[IS]) && next_is?(token_end, LB[NU]))
    end

    # LB26 and LB27 for Hangul, LB28a for Brahmic scripts.
    private def syllable_joins?(right : LineToken, after : Int32) : Bool
      left = @previous
      return true if left.is?(LB[JL]) && right.is?(LB[JL, JV, H2, H3])
      return true if left.is?(LB[JV, H2]) && right.is?(LB[JV, JT])
      return true if left.is?(LB[JT, H3]) && right.is?(LB[JT])
      return true if left.is?(LB[JL, JV, JT, H2, H3]) && right.is?(LB[PO])
      return true if left.is?(LB[PR]) && right.is?(LB[JL, JV, JT, H2, H3])
      return true if left.is?(LB[AP]) && right.aksara?
      return true if @aksara_virama && (right.is?(LB[AK]) || right.dotted_circle?)
      return false unless left.aksara?
      right.is?(LB[VF, VI]) || (right.aksara? && next_is?(after, LB[VF]))
    end

    # LB30a and LB30b.
    private def emoji_joins?(right : LineToken) : Bool
      return @flag_open if @previous.is?(LB[RI]) && right.is?(LB[RI])
      right.is?(LB[EM]) && @previous.emoji_base?
    end

    # Whether the `loose` or `normal` level allows a break that the default
    # rules forbid. Rules that the level leaves alone still forbid it.
    private def relaxed_break?(right : LineToken, after : Int32) : Bool
      left = @previous
      nonstarter = right.is?(LB[NS]) && relaxed_nonstarter?(right.code)
      hyphen = inseparable = exclamation = affix = false
      if @strictness.loose?
        hyphen = left.is?(LB[ID]) && right.code.in?(0x2010, 0x2013)
        inseparable = left.is?(LB[IN]) && right.is?(LB[IN])
        if @ja_zh
          exclamation = right.is?(LB[EX]) && right.code.in?(0xFF01, 0xFF1F)
          affix = relaxed_postfix?(right) || relaxed_prefix?(left)
        end
      end
      return false unless nonstarter || hyphen || inseparable || exclamation || affix

      after_space = left.is?(LB[SP])
      return false if left.is?(LB[GL])
      return false if right.is?(LB[GL]) && !left.is?(LB[SP, HY, HH])
      return false if right.is?(LB[CL, CP, SY, IS]) || (right.is?(LB[EX]) && !exclamation)
      return false if left.is?(LB[OP]) || @opening_quote
      return false if after_space && (@space_run.open? || @space_run.initial_quote?)
      return false if closing_quote?(right, after)
      return false if right.is?(LB[NS]) && !nonstarter && (left.is?(LB[CL, CP]) || (after_space && @space_run.close?))
      return false if right.is?(LB[B2]) && (left.is?(LB[B2]) || (after_space && @space_run.break_both?))
      return true if after_space
      return false if quote_joins?(right, after)
      return true if left.is?(LB[CB]) || right.is?(LB[CB])
      return false if right.is?(LB[HY]) || (right.is?(LB[BA, HH]) && !hyphen)
      return false if (right.is?(LB[NS]) && !nonstarter) || left.is?(LB[BB])
      return false if @hebrew_hyphen && !right.is?(LB[HL])
      !right.is?(LB[IN]) || inseparable
    end

    private def relaxed_nonstarter?(code : UInt32) : Bool
      case code
      when 0x301C, 0x30A0
        @ja_zh
      when 0x3005, 0x303B, 0x309D, 0x309E, 0x30FD, 0x30FE
        @strictness.loose?
      when 0x30FB, 0xFF1A, 0xFF1B, 0xFF65, 0x203C, 0x2047..0x2049
        @strictness.loose? && @ja_zh
      else
        false
      end
    end

    private def relaxed_postfix?(token : LineToken) : Bool
      return false unless token.is?(LB[PO])
      token.east_asian? || token.code.in?(0x00B0, 0x2030, 0x2032, 0x2033, 0x2035, 0x2103, 0x2109)
    end

    private def relaxed_prefix?(token : LineToken) : Bool
      return false unless token.is?(LB[PR])
      token.east_asian? || token.code.in?(0x00A4, 0x00B1, 0x20AC, 0x2116)
    end

    # Returns the first token at or after *from* that is not a mark, with the
    # offset behind it. Lookahead starts behind a token that carries marks.
    private def peek(from : Int32) : {LineToken, Int32}?
      size = @text.bytesize
      at = from
      while at < size
        code, width = Text.decode(@text, at)
        at &+= width
        token = classify(code)
        return {token, at} unless token.mark?
      end
    end

    private def next_is?(from : Int32, set : LB) : Bool
      following = peek(from)
      !following.nil? && following[0].is?(set)
    end
  end

  # Yields the byte offset of every line break opportunity (UAX #14).
  #
  # The first offset is 0 and the last is the size of *text*; empty text has
  # the single offset 0. Mandatory breaks are not marked as such. *strictness*
  # and *word_option* apply the CSS `line-break` and `word-break` properties,
  # and *ja_zh* turns on the rules that CSS limits to Chinese and Japanese
  # text.
  #
  # ```
  # UnicodeUtil.each_line_break("one two") { |offset| puts offset } # prints 0, 4, 7
  # ```
  def self.each_line_break(text : String, *, strictness : LineBreakStrictness = :strict, word_option : LineBreakWordOption = :normal, ja_zh : Bool = false, & : Int32 ->) : Nil
    if strictness.anywhere?
      drain_boundaries(GraphemeCursor.new(text)) { |boundary| yield boundary }
    else
      drain_boundaries(LineCursor.new(text, strictness, word_option, ja_zh)) { |boundary| yield boundary }
    end
  end

  # Returns an iterator over the offsets that the block form yields.
  def self.each_line_break(text : String, *, strictness : LineBreakStrictness = :strict, word_option : LineBreakWordOption = :normal, ja_zh : Bool = false)
    if strictness.anywhere?
      BoundaryIterator.new(GraphemeCursor.new(text))
    else
      BoundaryIterator.new(LineCursor.new(text, strictness, word_option, ja_zh))
    end
  end
end
