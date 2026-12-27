module UnicodeUtil
  # Views one segment of a string without copying it.
  #
  # Compares equal to any segment or `String` with the same bytes.
  struct Segment
    # Returns the byte offset of the segment in the segmented string.
    getter byte_offset : Int32
    getter bytesize : Int32

    # :nodoc:
    def initialize(@text : String, @byte_offset : Int32, @bytesize : Int32)
    end

    # Returns the bytes of the segment as a read-only slice.
    def to_slice : Bytes
      Bytes.new(@text.to_unsafe + @byte_offset, @bytesize, read_only: true)
    end

    # Returns the segment as a `String`.
    def to_s : String
      @text.byte_slice(@byte_offset, @bytesize)
    end

    def to_s(io : IO) : Nil
      io.write_string(to_slice)
    end

    def inspect(io : IO) : Nil
      to_s.inspect(io)
    end

    def ==(other : Segment) : Bool
      to_slice == other.to_slice
    end

    def ==(other : String) : Bool
      to_slice == other.to_slice
    end

    def hash(hasher)
      hasher.bytes(to_slice)
    end
  end

  # The grapheme, word and line break cursors are the segmentation cores. `next`
  # returns the first offset, then every further boundary up to the end, then
  # `nil`. Block and iterator forms of the public methods both run on them.

  # Cursor positions that are not offsets.
  private CURSOR_START = -1
  private CURSOR_DONE  = -2

  private class BoundaryIterator(C)
    include Iterator(Int32)

    def initialize(@cursor : C)
    end

    def next
      @cursor.next || stop
    end
  end

  private class SegmentIterator(C)
    include Iterator(Segment)

    @from : Int32

    def initialize(@text : String, cursor : C)
      @from = cursor.next || 0
      @cursor = cursor
    end

    def next
      return stop unless to = @cursor.next

      from = @from
      @from = to
      Segment.new(@text, from, to &- from)
    end
  end

  private def self.drain_boundaries(cursor, & : Int32 ->) : Nil
    while boundary = cursor.next
      yield boundary
    end
  end

  private def self.drain_segments(text : String, cursor, & : Segment ->) : Nil
    from = cursor.next || 0
    while to = cursor.next
      yield Segment.new(text, from, to &- from)
      from = to
    end
  end
end
