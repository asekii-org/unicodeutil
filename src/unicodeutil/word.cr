module UnicodeUtil
  # Sets of `WordBreak` classes as bit masks, one bit per class.
  private module WordSet
    macro of(*classes)
      ({% for name, index in classes %}{% if index > 0 %} | {% end %}(1_u32 << WordBreak::{{name.id}}.value){% end %})
    end

    @[AlwaysInline]
    def self.includes?(set : UInt32, word_break : WordBreak) : Bool
      set.unsafe_shr(word_break.value) & 1 != 0
    end

    # Whether *word_break* attaches to the character before it (WB4).
    @[AlwaysInline]
    def self.absorbed?(word_break : WordBreak) : Bool
      includes?(of(Extend, Format, ZWJ), word_break)
    end
  end

  # What the word rules carry from the characters already in the segment.
  private enum WordState : UInt8
    Start
    Letter
    HebrewLetter
    Numeric
    Katakana
    ExtendNumLet
    RegionalHalf
    RegionalFull
    Space
    ExtendedSpace
    Joiner
    Other
    # A lone character followed by extenders, which absorbs only extenders.
    Extended
    # A Hebrew letter and a single quote, which stand without a letter after them.
    HebrewQuote
    # Punctuation that belongs to the segment only if the right class follows.
    RequireLetter
    RequireHebrewLetter
    RequireNumeric

    def self.after(word_break : WordBreak) : self
      case word_break
      when .a_letter?           then Letter
      when .hebrew_letter?      then HebrewLetter
      when .numeric?            then Numeric
      when .katakana?           then Katakana
      when .extend_num_let?     then ExtendNumLet
      when .regional_indicator? then RegionalHalf
      when .zwj?                then Joiner
      when .w_seg_space?        then Space
      else                           Other
      end
    end

    # Whether a character of class *word_break* joins the segment directly.
    @[AlwaysInline]
    def joins?(word_break : WordBreak) : Bool
      WordSet.includes?(joined, word_break)
    end

    # The classes that join the segment directly.
    private def joined : UInt32
      case self
      when .letter?, .hebrew_letter?, .numeric?
        WordSet.of(ALetter, HebrewLetter, Numeric, ExtendNumLet)
      when .extend_num_let?
        WordSet.of(ALetter, HebrewLetter, Numeric, ExtendNumLet, Katakana)
      when .katakana?                       then WordSet.of(Katakana, ExtendNumLet)
      when .require_letter?, .hebrew_quote? then WordSet.of(ALetter, HebrewLetter)
      when .require_hebrew_letter?          then WordSet.of(HebrewLetter)
      when .require_numeric?                then WordSet.of(Numeric)
      when .regional_half?                  then WordSet.of(RegionalIndicator)
      when .space?                          then WordSet.of(WSegSpace)
      else                                       0_u32
      end
    end

    # Returns the state after punctuation that may turn out to be inside the word.
    def punctuated(word_break : WordBreak) : self?
      case self
      when .letter?, .hebrew_letter?
        if hebrew_letter?
          return RequireHebrewLetter if word_break.double_quote?
          return HebrewQuote if word_break.single_quote?
        end
        RequireLetter if word_break.mid_letter? || word_break.mid_num_let? || word_break.single_quote?
      when .numeric?
        RequireNumeric if word_break.mid_num? || word_break.mid_num_let? || word_break.single_quote?
      end
    end

    def requirement? : Bool
      self >= RequireLetter
    end

    # Whether every ASCII letter, digit and underscore joins the segment.
    def word? : Bool
      letter? || numeric? || extend_num_let? || hebrew_letter?
    end
  end

  private struct WordCursor
    def initialize(@text : String)
      @position = CURSOR_START
      # Properties and width of the character at `@position`, if the previous
      # scan looked it up; the width is 0 otherwise.
      @cached = Properties.new(0_u64)
      @cached_width = 0
    end

    def next : Int32?
      position = @position
      if position < 0
        return if position == CURSOR_DONE
        return advance(0)
      end

      byte = @text.to_unsafe[position]
      return advance(scan(position, WordState::Start)) if byte >= 0x80

      # The cache belongs to an ASCII character here, which the paths below classify.
      @cached_width = 0
      if Text.word_byte?(byte)
        finish = Text.word_end(@text, position &+ 1)
        state = tail_state(@text.to_unsafe[finish &- 1])
        return advance(finish) if finish == @text.bytesize || splits?(state, @text.to_unsafe[finish])
        advance(scan(finish, state))
      elsif byte == 0x20
        finish = Text.space_end(@text, position &+ 1)
        ascii_boundary?(finish) ? advance(finish) : advance(scan(finish, WordState::Space))
      elsif 0x0A <= byte <= 0x0D
        following = position &+ 1
        pair = following < @text.bytesize && Text.crlf?(byte, @text.to_unsafe[following])
        advance(pair ? following &+ 1 : following)
      elsif ascii_boundary?(position &+ 1)
        advance(position &+ 1)
      else
        advance(scan(position, WordState::Start))
      end
    end

    private def advance(boundary : Int32) : Int32
      @position = boundary >= @text.bytesize ? CURSOR_DONE : boundary
      boundary
    end

    private def ascii_boundary?(at : Int32) : Bool
      at == @text.bytesize || @text.to_unsafe[at] < 0x80
    end

    private def tail_state(byte : UInt8) : WordState
      case byte.unsafe_chr
      when '_'      then WordState::ExtendNumLet
      when '0'..'9' then WordState::Numeric
      else               WordState::Letter
      end
    end

    # Whether the ASCII *byte* after a run of word bytes certainly ends the word.
    # A Hebrew letter needs the full rules, as quotes and colons may follow it.
    private def splits?(state : WordState, byte : UInt8) : Bool
      return false if byte >= 0x80

      case byte.unsafe_chr
      when '.', '\'' then state.extend_num_let?
      when ':'       then !state.letter?
      when ',', ';'  then !state.numeric?
      else                true
      end
    end

    # Applies the rules from *from*, where a character starts, and returns the
    # end of the segment.
    private def scan(from : Int32, state : WordState) : Int32
      properties = @cached
      width = @cached_width
      @cached_width = 0
      size = @text.bytesize
      at = from
      current = WordBreak::Other
      saved = properties
      saved_width = 0
      saved_at = 0

      while at < size
        if width == 0
          byte = @text.to_unsafe[at]
          if byte < 0x80 && state.word?
            if Text.word_byte?(byte)
              at = Text.word_end(@text, at &+ 1)
              state = tail_state(@text.to_unsafe[at &- 1])
              current = WordBreak::Other
              next
            end
            return at if !state.hebrew_letter? && splits?(state, byte)
          end
          properties, width = Text.properties(@text, at)
        end
        pictographic = current.zwj? && properties.extended_pictographic?
        current = properties.word_break

        if !state.start? && WordSet.absorbed?(current) # WB4
          state = WordState::ExtendedSpace if state.space?
        elsif pictographic # WB3c
          break if state.requirement? && !state.joins?(current)
          state = WordState.after(current)
        elsif state.start?
          following = at &+ width
          return following if WordSet.includes?(WordSet.of(CR, LF, Newline), current)

          state = WordState.after(current)
          if state.other?
            return following if following == size
            after, after_width = Text.properties(@text, following)
            unless WordSet.absorbed?(after.word_break)
              @cached = after
              @cached_width = after_width
              return following
            end
            state = WordState::Extended
          end
        elsif state.joins?(current)
          state = state.regional_half? ? WordState::RegionalFull : WordState.after(current)
        elsif punctuated = state.punctuated(current)
          unless punctuated.hebrew_quote?
            saved = properties
            saved_width = width
            saved_at = at
          end
          state = punctuated
        elsif state.requirement?
          break
        else
          @cached = properties
          @cached_width = width
          return at
        end
        at = at &+ width
        width = 0
      end

      return size unless state.requirement?

      @cached = saved
      @cached_width = saved_width
      saved_at
    end
  end

  # Yields the byte offset of every word boundary (UAX #29).
  #
  # Spaces and punctuation form segments of their own. The first boundary is 0
  # and the last is the size of *text*; empty text has the single boundary 0.
  def self.each_word_boundary(text : String, & : Int32 ->) : Nil
    drain_boundaries(WordCursor.new(text)) { |boundary| yield boundary }
  end

  # Returns an iterator over the offsets that the block form yields.
  def self.each_word_boundary(text : String)
    BoundaryIterator.new(WordCursor.new(text))
  end

  # Yields every segment between two word boundaries of *text* as a `Segment`.
  #
  # ```
  # words = [] of String
  # UnicodeUtil.each_word("can't stop") { |word| words << word.to_s }
  # words # => ["can't", " ", "stop"]
  # ```
  def self.each_word(text : String, & : Segment ->) : Nil
    drain_segments(text, WordCursor.new(text)) { |segment| yield segment }
  end

  # Returns an iterator over the segments that the block form yields.
  def self.each_word(text : String)
    SegmentIterator.new(text, WordCursor.new(text))
  end
end
