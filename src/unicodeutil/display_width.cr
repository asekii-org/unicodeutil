module UnicodeUtil
  # Returns the number of terminal columns that *text* takes.
  #
  # Counts each grapheme cluster as a terminal with emoji support draws it: East
  # Asian wide characters and emoji take two columns, combining marks none.
  # Characters of ambiguous width take one column. Control characters, tabs and
  # newlines included, take none, and escape sequences are not recognized.
  #
  # ```
  # UnicodeUtil.display_width("naïve") # => 5
  # UnicodeUtil.display_width("日本語")   # => 6
  # UnicodeUtil.display_width("👩‍💻")   # => 2
  # ```
  def self.display_width(text : String) : Int32
    DisplayWidth.sum(text, 0, text.bytesize)
  end

  struct Segment
    # Returns the number of terminal columns that the segment takes, counted
    # like `UnicodeUtil.display_width`.
    def display_width : Int32
      DisplayWidth.sum(@text, @byte_offset, @byte_offset &+ @bytesize)
    end
  end

  private module DisplayWidth
    # Returns the columns of `text[from...to]`; both ends must be cluster
    # boundaries.
    def self.sum(text : String, from : Int32, to : Int32) : Int32
      bytes = text.to_unsafe
      total = 0
      position = from
      while position < to
        if bytes[position] < 0x80
          position, columns = ascii(bytes, position, to)
          total &+= columns
          return total if position >= to
        end

        properties, width = Text.properties(text, position)
        loop do
          following = position &+ width
          return total &+ properties.columns if following >= to

          ahead, ahead_width = Text.properties(text, following)
          if properties.plain? && ahead.plain?
            total &+= properties.columns
          else
            following, columns, ahead, ahead_width =
              cluster(text, properties, following, to, ahead, ahead_width)
            total &+= columns
            return total if following >= to
          end
          position = following
          break if bytes[position] < 0x80

          properties, width = ahead, ahead_width
        end
      end
      total
    end

    # Returns the end and the columns of the ASCII run that starts at *from*.
    #
    # Leaves out the last character if other text follows, because it can be the
    # base of a longer cluster.
    private def self.ascii(bytes : UInt8*, from : Int32, to : Int32) : {Int32, Int32}
      columns = 0
      while to &- from >= 8
        word = Text.load(bytes + from)
        printable = Text.in_range(word, 0x20, 0x7E)
        high = word & Text::HIGH_BITS
        unless high == 0
          kept = (high.trailing_zeros_count.to_i32! >> 3) &- 1
          return {from, columns} if kept <= 0
          return {from &+ kept, columns &+ marked(printable & ((1_u64 << (kept &* 8)) &- 1))}
        end
        columns &+= marked(printable)
        from &+= 8
      end
      while from < to
        break if from &+ 1 < to && bytes[from &+ 1] >= 0x80
        break if bytes[from] >= 0x80
        columns &+= 1 if bytes[from] &- 0x20 < 0x5F
        from &+= 1
      end
      {from, columns}
    end

    # Returns the number of bytes in *mask* that have their high bit set.
    private def self.marked(mask : UInt64) : Int32
      (((mask >> 7) &* 0x0101_0101_0101_0101_u64) >> 56).to_i32!
    end

    # Returns the end and the columns of the cluster of *base*, then the
    # properties and the width of the character after it. The second character
    # of the text is the one at *following*, with properties *ahead*.
    #
    # Characters add up, because a spacing vowel sign or a halfwidth voicing
    # mark has its own column. Emoji sequences are drawn as one wide glyph.
    private def self.cluster(text : String, base : Properties, following : Int32, to : Int32,
                             ahead : Properties, ahead_width : Int32) : {Int32, Int32, Properties, Int32}
      state = GraphemeState.new(base)
      columns = base.columns
      pictographic = base.extended_pictographic?
      emoji = base.emoji? && emoji_presentation?(text.to_unsafe + following)
      until state.break?(ahead)
        columns &+= ahead.columns
        emoji ||= pictographic && (ahead.emoji_modifier? || ahead.extended_pictographic?)
        following &+= ahead_width
        break if following >= to
        ahead, ahead_width = Text.properties(text, following)
      end
      {following, emoji ? 2 : columns, ahead, ahead_width}
    end

    # Returns `true` if U+FE0F is at *bytes*.
    private def self.emoji_presentation?(bytes : UInt8*) : Bool
      bytes[0] == 0xEF && bytes[1] == 0xB8 && bytes[2] == 0x8F
    end
  end
end
