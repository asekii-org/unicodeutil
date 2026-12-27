require "./codepoint"
require "./policy"

module UnicodeUtil::Cells
  # Places code points in cells one at a time, as kitty does, for programs that draw text as it
  # arrives, such as terminal emulators. `Cells.of` and `Cells.each_cluster` measure whole texts by
  # the same rules.
  #
  # `#put` says what a code point did: `Step::Start` opened a cluster of `#width` cells, `Step::Join`
  # added it to the open cluster (VS16, VS15 and Thai and Lao SARA AM change its `#width`) and
  # `Step::Skip` discarded it. A cluster of 0 cells is no cell: a C0 control, or zero-width code
  # points with no cell to join, which kitty discards.
  #
  # The placer knows nothing of escape sequences: kitty keeps the open cell across them. `#reset` it
  # where nothing may join the open cell any more.
  #
  # ```
  # placer = UnicodeUtil::Cells::Placer.new
  # placer.put('e')        # => Start, placer.width == 1
  # placer.put(0x301)      # => Join, placer.width == 1
  # placer.put('\u{2764}') # => Start, placer.width == 1
  # placer.put(0xFE0F)     # => Join, placer.width == 2
  # placer.put(0x301)      # => Join, placer.width == 2
  # placer.reset
  # placer.put(0x301) # => Start, placer.width == 0
  # ```
  struct Placer
    # Tells what `Placer#put` did with a code point.
    enum Step : UInt8
      # Discards an invalid code point (DEL, C1, a surrogate, a noncharacter or a value outside the
      # code space) while a cluster is open, which stays open.
      Skip
      # Joins the open cluster.
      Join
      # Opens a cluster, closing the one that was open.
      Start
    end

    private VS15 = 0xFE0E
    private VS16 = 0xFE0F

    private enum Kind : UInt8
      None
      Cell
      Orphan
      Control
    end

    # Returns the cells of the open cluster: 1 or 2 for a cell; 0 for none, a C0 control, or
    # zero-width and invalid code points with no cell to join.
    getter width = 0
    # Returns the policy that maps code points to cells. A new policy applies from the next code
    # point on.
    property policy : Policy
    @kind = Kind::None
    # The last code point of the open cluster: VS15 and VS16 look at it.
    @last = 0
    @segment = GraphemeState.new

    # Creates a placer that maps code points to cells by *policy*.
    def initialize(@policy : Policy = Policy.new)
    end

    # Whether a cluster is open: a code point came since `new` or `reset`.
    @[AlwaysInline]
    protected def open? : Bool
      !@kind.none?
    end

    # Places *codepoint* and returns what it did.
    @[AlwaysInline]
    def put(codepoint : Codepoint) : Step
      cp = Cells.ord(codepoint)
      cp.to_u32! < 0x20 ? control : step(cp, UnicodeUtil.properties(cp))
    end

    # Places *codepoint*, whose *props* (`UnicodeUtil.properties`) the caller has at hand, and returns
    # what it did.
    @[AlwaysInline]
    def put(codepoint : Codepoint, props : Properties) : Step
      cp = Cells.ord(codepoint)
      cp.to_u32! < 0x20 ? control : step(cp, props)
    end

    # Closes the open cluster: what comes next joins nothing.
    @[AlwaysInline]
    def reset : Nil
      @kind = Kind::None
      @width = 0
      @segment = GraphemeState.new
    end

    # Returns `true` if `#plain!` may stand in for `#put` for the next code point.
    #
    # That code point must have a width, `Properties#plain?` must hold for it and
    # `Properties#invalid?` must not. Returns `false` after a Prepend.
    @[AlwaysInline]
    def plain? : Bool
      !@segment.after_prepend?
    end

    # Moves past *codepoint*, which takes *width* cells (1 or 2) under `#policy`.
    #
    # Does what `#put` does, without its checks: call it only where `#plain?` allows it.
    @[AlwaysInline]
    def plain!(codepoint : Codepoint, width : Int32) : Nil
      @kind = Kind::Cell
      @width = width
      @last = Cells.ord(codepoint)
      @segment = GraphemeState.plain
    end

    @[AlwaysInline]
    private def control : Step
      @segment = GraphemeState.new
      open(Kind::Control, 0)
      Step::Start
    end

    @[AlwaysInline]
    private def step(codepoint : Int32, props : Properties) : Step
      if props.invalid?
        return Step::Skip if @kind.cell? || @kind.orphan?
        open(Kind::Orphan, 0)
        return Step::Start
      end
      if props.plain?
        boundary = !@segment.after_prepend?
        @segment = GraphemeState.plain
      else
        boundary = @segment.break?(props)
        @segment = GraphemeState.new(props) if boundary
      end
      boundary ||= !@policy.graphemes?
      width = @policy.cells(props)
      if @kind.cell?
        if !boundary || width == 0
          join(codepoint, props)
          return Step::Join
        end
      elsif width == 0
        return Step::Join if @kind.orphan?
        open(Kind::Orphan, 0)
        return Step::Start
      end
      open(Kind::Cell, width)
      @last = codepoint
      Step::Start
    end

    @[AlwaysInline]
    private def open(kind : Kind, width : Int32) : Nil
      @kind = kind
      @width = width
    end

    @[AlwaysInline]
    private def join(codepoint : Int32, props : Properties) : Nil
      if @policy.graphemes?
        if codepoint == VS16
          @width = 2 if @width == 1 && UnicodeUtil.properties(@last).emoji_base?
        elsif codepoint == VS15
          @width = 1 if @width == 2 && UnicodeUtil.properties(@last).emoji_base?
        elsif @width == 1 && props.widens?
          @width = 2
        end
      end
      @last = codepoint
    end
  end
end
