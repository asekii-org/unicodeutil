module UnicodeUtil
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
    def joins?(word_break : WordBreak) : Bool
      case self
      when .letter?, .hebrew_letter?, .numeric?
        word_break.a_letter? || word_break.hebrew_letter? || word_break.numeric? || word_break.extend_num_let?
      when .extend_num_let?
        word_break.a_letter? || word_break.hebrew_letter? || word_break.numeric? ||
          word_break.extend_num_let? || word_break.katakana?
      when .katakana?
        word_break.katakana? || word_break.extend_num_let?
      when .require_letter?, .hebrew_quote?
        word_break.a_letter? || word_break.hebrew_letter?
      when .require_hebrew_letter?
        word_break.hebrew_letter?
      when .require_numeric?
        word_break.numeric?
      when .regional_half?
        word_break.regional_indicator?
      when .space?
        word_break.w_seg_space?
      else
        false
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
  end

  private struct WordCursor
    def initialize(@text : String)
      @position = CURSOR_START
      # Class of the character at `@position`, if the previous scan looked it up.
      @cached = nil.as(WordBreak?)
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
      @cached = nil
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
      cached = @cached
      @cached = nil
      size = @text.bytesize
      reader = Char::Reader.new(@text, from)
      current = WordBreak::Other
      saved = WordBreak::Other
      saved_at = 0

      while (at = reader.pos.to_i32!) < size
        pictographic = false
        if cached
          current = cached
          cached = nil
        else
          properties = UnicodeUtil.properties(reader.current_char)
          pictographic = current.zwj? && properties.extended_pictographic?
          current = properties.word_break
        end

        if !state.start? && (current.extend? || current.format? || current.zwj?) # WB4
          state = WordState::ExtendedSpace if state.space?
        elsif pictographic # WB3c
          break if state.requirement? && !state.joins?(current)
          state = WordState.after(current)
        elsif state.start?
          following = at &+ reader.current_char_width.to_i32!
          return following if current.cr? || current.lf? || current.newline?

          state = WordState.after(current)
          if state.other?
            return following if following == size
            after = UnicodeUtil.word_break(reader.peek_next_char)
            unless after.extend? || after.format? || after.zwj?
              @cached = after
              return following
            end
            state = WordState::Extended
          end
        elsif state.joins?(current)
          state = state.regional_half? ? WordState::RegionalFull : WordState.after(current)
        elsif punctuated = state.punctuated(current)
          unless punctuated.hebrew_quote?
            saved = current
            saved_at = at
          end
          state = punctuated
        elsif state.requirement?
          break
        else
          @cached = current
          return at
        end
        reader.next_char
      end

      return size unless state.requirement?

      @cached = saved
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
