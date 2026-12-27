module UnicodeUtil
  # Decides extended grapheme cluster breaks inside one cluster (UAX #29).
  private struct GraphemeState
    enum Pictograph : UInt8
      None
      Seen
      SeenZWJ
    end

    @pictograph : Pictograph
    @linked : Bool

    # Starts a cluster at a character with *properties*.
    @[AlwaysInline]
    def initialize(properties : Properties)
      @previous = properties.grapheme_cluster_break
      @odd_indicators = @previous.regional_indicator?
      @pictograph = properties.extended_pictographic? ? Pictograph::Seen : Pictograph::None
      @linked = properties.indic_conjunct_break.linker?
    end

    # Starts before any character: whatever comes next begins a cluster.
    @[AlwaysInline]
    def initialize
      @previous = GraphemeClusterBreak::Control
      @odd_indicators = false
      @pictograph = Pictograph::None
      @linked = false
    end

    # Starts a cluster at a `Properties#plain?` character.
    @[AlwaysInline]
    def self.plain : self
      new(Properties.new(0_u64))
    end

    # Returns `true` if the last character is a Prepend, which joins what follows.
    @[AlwaysInline]
    def after_prepend? : Bool
      @previous.prepend?
    end

    # Returns `true` if the cluster ends before the character with
    # *properties*, else adds that character.
    @[AlwaysInline]
    def break?(properties : Properties) : Bool
      following = properties.grapheme_cluster_break
      return true unless joins?(following, properties)

      @odd_indicators = following.regional_indicator? && !@odd_indicators
      @pictograph =
        if properties.extended_pictographic?
          Pictograph::Seen
        elsif @pictograph.seen? && following.extend?
          Pictograph::Seen
        elsif @pictograph.seen? && following.zwj?
          Pictograph::SeenZWJ
        else
          Pictograph::None
        end
      case properties.indic_conjunct_break
      in .linker? then @linked = true
      in .extend?
      in .consonant?, .none? then @linked = false
      end
      @previous = following
      false
    end

    @[AlwaysInline]
    private def joins?(following : GraphemeClusterBreak, properties : Properties) : Bool
      case @previous
      when .cr?            then return following.lf?
      when .control?, .lf? then return false
      when .prepend?       then return !(following.control? || following.cr? || following.lf?)
      when .l?             then return true if following.l? || following.v? || following.lv? || following.lvt?
      when .lv?, .v?       then return true if following.v? || following.t?
      when .lvt?, .t?      then return true if following.t?
      when .regional_indicator?
        return true if following.regional_indicator? && @odd_indicators
      end
      return true if following.extend? || following.zwj? || following.spacing_mark?
      return true if @linked && properties.indic_conjunct_break.consonant?
      @pictograph.seen_zwj? && properties.extended_pictographic?
    end
  end

  # Walks the grapheme cluster boundaries of `text[from...to]`; both ends must
  # be boundaries.
  private struct GraphemeCursor
    # Properties and width of the character at `@position`; the width is 0 if
    # they are not known yet.
    @ahead : Properties
    @ahead_width : Int32

    def initialize(@text : String, @from : Int32, @to : Int32)
      @position = CURSOR_START
      @ahead = Properties.new(0_u64)
      @ahead_width = 0
    end

    def self.new(text : String)
      new(text, 0, text.bytesize)
    end

    def next : Int32?
      position = @position
      if position < 0
        return if position == CURSOR_DONE
        return advance(@from)
      end

      bytes = @text.to_unsafe
      byte = bytes[position]
      following = position &+ 1
      if byte < 0x80
        return advance(following) if following == @to
        second = bytes[following]
        if second < 0x80
          @ahead_width = 0
          return advance(Text.crlf?(byte, second) ? following &+ 1 : following)
        end
      end

      properties, width = @ahead, @ahead_width
      properties, width = Text.properties(@text, position) if width == 0
      following = position &+ width
      return advance(following) if following >= @to

      ahead, ahead_width = Text.properties(@text, following)
      unless properties.plain? && ahead.plain?
        state = GraphemeState.new(properties)
        until state.break?(ahead)
          following &+= ahead_width
          return advance(following) if following >= @to
          ahead, ahead_width = Text.properties(@text, following)
        end
      end
      @ahead = ahead
      @ahead_width = ahead_width
      advance(following)
    end

    private def advance(boundary : Int32) : Int32
      @position = boundary >= @to ? CURSOR_DONE : boundary
      boundary
    end
  end

  # Finds the stretch of text that decides the boundaries near an offset.
  private module GraphemeWindow
    # Returns a cursor over the boundaries around the character boundary *at*.
    def self.around(text : String, at : Int32) : GraphemeCursor
      GraphemeCursor.new(text, first(text, at), last(text, at))
    end

    private def self.first(text : String, at : Int32) : Int32
      return 0 if at == 0

      reader = Char::Reader.new(text, at)
      right = UnicodeUtil.properties(reader.previous_char)
      while (start = reader.pos) > 0
        left = UnicodeUtil.properties(reader.previous_char)
        return start if always_breaks?(left, right)
        right = left
      end
      0
    end

    private def self.last(text : String, at : Int32) : Int32
      return at if at >= text.bytesize

      reader = Char::Reader.new(text, at)
      left = UnicodeUtil.properties(reader.current_char)
      while (start = reader.pos &+ reader.current_char_width) < text.bytesize
        right = UnicodeUtil.properties(reader.next_char)
        return start if always_breaks?(left, right)
        left = right
      end
      text.bytesize
    end

    # Returns `true` if a boundary lies between the two characters whatever
    # precedes them.
    private def self.always_breaks?(left : Properties, right : Properties) : Bool
      before = left.grapheme_cluster_break
      after = right.grapheme_cluster_break
      return true if before.control? || before.lf? || (before.cr? && !after.lf?)
      return true if after.control? || after.cr? || (after.lf? && !before.cr?)

      case after
      when .l?, .lv?, .lvt?
        case before
        when .other?, .extend?, .spacing_mark?, .lv?, .lvt?, .v?, .t? then true
        else                                                               false
        end
      when .other?
        case before
        when .other?
          # Some linkers have no grapheme break class of their own.
          !(left.indic_conjunct_break.linker? && right.indic_conjunct_break.consonant?)
        when .lv?, .lvt?, .v?, .t?    then true
        when .extend?, .spacing_mark? then !right.indic_conjunct_break.consonant?
        else                               false
        end
      else
        false
      end
    end
  end

  # Yields the byte offset of every extended grapheme cluster boundary (UAX #29).
  #
  # The first boundary is 0 and the last is the size of *text*; empty text has
  # the single boundary 0.
  def self.each_grapheme_boundary(text : String, & : Int32 ->) : Nil
    drain_boundaries(GraphemeCursor.new(text)) { |boundary| yield boundary }
  end

  # Returns an iterator over the offsets that the block form yields.
  def self.each_grapheme_boundary(text : String)
    BoundaryIterator.new(GraphemeCursor.new(text))
  end

  # Yields every extended grapheme cluster of *text* as a `Segment`.
  def self.each_grapheme(text : String, & : Segment ->) : Nil
    drain_segments(text, GraphemeCursor.new(text)) { |segment| yield segment }
  end

  # Returns an iterator over the extended grapheme clusters of *text*, each a `Segment`.
  def self.each_grapheme(text : String)
    SegmentIterator.new(text, GraphemeCursor.new(text))
  end

  # Returns the last grapheme cluster boundary before byte offset *at*, or 0.
  #
  # Clamps *at* to *text*.
  def self.previous_grapheme_boundary(text : String, at : Int) : Int32
    at = at.clamp(0, text.bytesize).to_i32
    return 0 if at <= 1

    bytes = text.to_unsafe
    if bytes[at &- 1] < 0x80 && bytes[at &- 2] < 0x80
      return Text.crlf?(bytes[at &- 2], bytes[at &- 1]) ? at &- 2 : at &- 1
    end

    found = 0
    drain_boundaries(GraphemeWindow.around(text, Text.floor(text, at))) do |boundary|
      break if boundary >= at
      found = boundary
    end
    found
  end

  # Returns the first grapheme cluster boundary after byte offset *at*, or the size of *text*.
  #
  # Clamps *at* to *text*.
  def self.next_grapheme_boundary(text : String, at : Int) : Int32
    size = text.bytesize
    at = at.clamp(0, size).to_i32
    return size if at >= size &- 1

    bytes = text.to_unsafe
    if bytes[at] < 0x80 && bytes[at &+ 1] < 0x80
      return Text.crlf?(bytes[at], bytes[at &+ 1]) ? at &+ 2 : at &+ 1
    end

    drain_boundaries(GraphemeWindow.around(text, Text.floor(text, at))) do |boundary|
      return boundary if boundary > at
    end
    size
  end

  # Returns *at* if it is a grapheme cluster boundary, else the next one.
  #
  # Clamps *at* to *text*.
  def self.ceil_grapheme_boundary(text : String, at : Int) : Int32
    at = at.clamp(0, text.bytesize).to_i32
    grapheme_boundary?(text, at) ? at : next_grapheme_boundary(text, at)
  end

  # Returns *at* if it is a grapheme cluster boundary, else the previous one.
  #
  # Clamps *at* to *text*.
  def self.floor_grapheme_boundary(text : String, at : Int) : Int32
    at = at.clamp(0, text.bytesize).to_i32
    grapheme_boundary?(text, at) ? at : previous_grapheme_boundary(text, at)
  end

  # Returns `true` if a grapheme cluster starts or ends at byte offset *at*.
  #
  # Offsets outside *text* are never boundaries.
  def self.grapheme_boundary?(text : String, at : Int) : Bool
    size = text.bytesize
    return false unless 0 <= at <= size
    return true if at == 0 || at == size

    at = at.to_i32
    bytes = text.to_unsafe
    if bytes[at &- 1] < 0x80 && bytes[at] < 0x80
      return !Text.crlf?(bytes[at &- 1], bytes[at])
    end
    return false unless Text.floor(text, at) == at

    drain_boundaries(GraphemeWindow.around(text, at)) do |boundary|
      return boundary == at if boundary >= at
    end
    false
  end
end
