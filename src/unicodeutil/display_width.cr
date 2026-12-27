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
    # Returns the columns of `text[from...to]`.
    def self.sum(text : String, from : Int32, to : Int32) : Int32
      bytes = text.to_unsafe
      width = 0
      position = from
      while position < to
        if bytes[position] < 0x80
          stop = Text.ascii_end(text, position, to)
          # The last ASCII character can be the base of a longer cluster.
          stop &-= 1 if stop < to
          if stop > position
            width &+= ascii(bytes + position, stop &- position)
            position = stop
            next
          end
        end
        position, columns = cluster(text, position, to)
        width &+= columns
      end
      width
    end

    private def self.ascii(bytes : UInt8*, size : Int32) : Int32
      width = 0
      size.times do |index|
        width &+= 1 if bytes[index] &- 0x20 < 0x5F
      end
      width
    end

    # Returns the end and the columns of the cluster that starts at *from*.
    #
    # Characters add up, because a spacing vowel sign or a halfwidth voicing
    # mark has its own column. Emoji sequences are drawn as one wide glyph.
    private def self.cluster(text : String, from : Int32, to : Int32) : {Int32, Int32}
      reader = Char::Reader.new(text, from)
      char = reader.current_char
      base = UnicodeUtil.properties(char)
      state = GraphemeState.new(base)
      columns = scalar(char, base)
      emoji = false
      second = true
      while (following = reader.pos &+ reader.current_char_width) < to
        char = reader.next_char
        properties = UnicodeUtil.properties(char)
        break if state.break?(properties)

        columns &+= scalar(char, properties)
        emoji ||= second && char == EMOJI_PRESENTATION && base.emoji?
        emoji ||= base.extended_pictographic? &&
                  (properties.emoji_modifier? || properties.extended_pictographic?)
        second = false
      end
      {following, emoji ? 2 : columns}
    end

    private def self.scalar(char : Char, properties : Properties) : Int32
      return 1 if char == SOFT_HYPHEN

      unless properties.grapheme_cluster_break.prepend?
        return 0 if invisible?(properties) || columnless_jamo?(char)
      end
      width = properties.east_asian_width
      width.wide? || width.fullwidth? ? 2 : 1
    end

    private def self.invisible?(properties : Properties) : Bool
      category = properties.general_category
      return true if category.nonspacing_mark? || category.enclosing_mark? || category.format?

      kind = properties.grapheme_cluster_break
      kind.control? || kind.cr? || kind.lf?
    end

    # Vowels and trailing consonants are drawn inside the leading consonant, and
    # the two fillers are not drawn at all.
    private def self.columnless_jamo?(char : Char) : Bool
      '\u1160' <= char <= '\u11FF' || '\uD7B0' <= char <= '\uD7FF' ||
        char == '\u3164' || char == '\uFFA0'
    end

    SOFT_HYPHEN        = '\u00AD'
    EMOJI_PRESENTATION = '\uFE0F'
  end
end
