module UnicodeUtil
  # Collects combining marks and yields them in canonical order.
  private struct MarkRun
    def initialize
      # Entries are `code point:24 | combining class:8`.
      @marks = [] of UInt32
    end

    def empty? : Bool
      @marks.empty?
    end

    def push(code : UInt32, combining_class : UInt8) : Nil
      @marks << (code | (combining_class.to_u32! << 24))
    end

    # Yields each mark in canonical order with its combining class, and keeps
    # those for which the block is truthy.
    def select!(& : UInt32, UInt8 -> _) : Nil
      sort
      @marks.select! { |mark| yield mark & 0xFFFFFF, (mark >> 24).to_u8! }
    end

    # Yields each mark in canonical order with its combining class, then
    # clears the run.
    def drain(& : UInt32, UInt8 ->) : Nil
      return if @marks.empty?

      sort
      @marks.each { |mark| yield mark & 0xFFFFFF, (mark >> 24).to_u8! }
      @marks.clear
    end

    # Both sorts are stable, as marks of one class must keep their order.
    private def sort : Nil
      if @marks.size > Canonical::INSERTION_CUTOFF
        @marks.sort! { |left, right| (left >> 24) <=> (right >> 24) }
        return
      end

      marks = @marks.to_unsafe
      1.upto(@marks.size &- 1) do |index|
        mark = marks[index]
        while index > 0 && (marks[index &- 1] >> 24) > (mark >> 24)
          marks[index] = marks[index &- 1]
          index &-= 1
        end
        marks[index] = mark
      end
    end
  end

  # Writes normalized text to an `IO`.
  private struct WriteSink(T)
    def initialize(@io : T)
    end

    def push(code : UInt32) : Nil
      return @io.write_byte(code.to_u8!) if code < 0x80

      buffer = uninitialized UInt8[4]
      @io.write(buffer.to_slice[0, Text.encode(code, buffer.to_unsafe)])
    end

    def write(bytes : Bytes) : Nil
      @io.write(bytes)
    end

    def commit(at : Int32) : Nil
    end

    def failed? : Bool
      false
    end
  end

  # Compares normalized text with its source instead of writing it.
  private class VerifySink
    # The offset up to which the source is normalized, and from which
    # normalization can restart.
    getter committed : Int32
    getter? failed = false

    # The source must be normalized up to *committed*.
    def initialize(@text : String, @committed : Int32)
      @cursor = @committed
    end

    def push(code : UInt32) : Nil
      buffer = uninitialized UInt8[4]
      write(buffer.to_slice[0, Text.encode(code, buffer.to_unsafe)])
    end

    def write(bytes : Bytes) : Nil
      return if @failed

      if bytes.size <= @text.bytesize &- @cursor &&
         (@text.to_unsafe + @cursor).memcmp(bytes.to_unsafe, bytes.size) == 0
        @cursor &+= bytes.size
      else
        @failed = true
      end
    end

    # Marks *at* as a restart offset if the output matches the source up to it.
    def commit(at : Int32) : Nil
      @committed = at if !@failed && @cursor == at
    end

    def unchanged? : Bool
      !@failed && @cursor == @text.bytesize
    end
  end

  # Composes decomposed code points into a sink, one starter at a time.
  private struct Composer(S)
    def initialize(@sink : S)
      @starter = nil.as(UInt32?)
      @marks = MarkRun.new
    end

    # Adds a code point. Returns `true` if it begins a new composition.
    def push(code : UInt32, combining_class : UInt8) : Bool
      if combining_class == 0
        push_starter(code)
      else
        @marks.push(code, combining_class)
        false
      end
    end

    def flush : Nil
      drain_marks
      if starter = @starter
        @sink.push(starter)
        @starter = nil
      end
    end

    private def push_starter(code : UInt32) : Bool
      drain_marks
      if starter = @starter
        if composite = Canonical.compose(starter, code)
          @starter = composite
          return false
        end
        @sink.push(starter)
      end
      @starter = code
      true
    end

    # Composes the marks with the starter. A mark that stays blocks the starter
    # from what follows, so both are written.
    private def drain_marks : Nil
      return if @marks.empty?

      starter = @starter
      last_class = 0_u8
      @marks.select! do |mark, combining_class|
        if starter && (last_class == 0 || last_class < combining_class) &&
           (composite = Canonical.compose(starter, mark))
          starter = composite
          false
        else
          last_class = combining_class
          true
        end
      end

      @starter = starter
      return if @marks.empty?

      @sink.push(starter) if starter
      @marks.drain { |mark, _| @sink.push(mark) }
      @starter = nil
    end
  end

  # Returns *text* in Normalization Form C.
  #
  # Returns *text* itself if it is normalized. Keeps invalid UTF-8 bytes as they
  # are; nothing composes across them.
  def self.to_nfc(text : String) : String
    return text if trivially_composed?(text)

    last, finish = inert_run(text, 0, &.nfc_inert?)
    return text if finish == text.bytesize

    sink = VerifySink.new(text, last)
    compose_into(text, last, sink)
    return text if sink.unchanged?

    String.build(text.bytesize) do |io|
      io.write(text.to_slice[0, sink.committed])
      compose_into(text, sink.committed, WriteSink.new(io))
    end
  end

  # Writes *text* in Normalization Form C to *io*.
  #
  # Keeps invalid UTF-8 bytes as they are; nothing composes across them. What
  # *io* already holds does not take part.
  def self.to_nfc(text : String, io : IO) : Nil
    if trivially_composed?(text)
      io.write(text.to_slice)
    else
      compose_into(text, 0, WriteSink.new(io))
    end
  end

  # Returns *text* in Normalization Form D.
  #
  # Returns *text* itself if it is normalized. Keeps invalid UTF-8 bytes as they
  # are; no marks reorder across them.
  def self.to_nfd(text : String) : String
    return text if decomposed?(text)

    String.build(text.bytesize &+ text.bytesize // 2) { |io| decompose_into(text, io) }
  end

  # Writes *text* in Normalization Form D to *io*.
  #
  # Keeps invalid UTF-8 bytes as they are; no marks reorder across them. What
  # *io* already holds does not take part.
  def self.to_nfd(text : String, io : IO) : Nil
    if decomposed?(text)
      io.write(text.to_slice)
    else
      decompose_into(text, io)
    end
  end

  # Returns `true` if no byte can belong to a character from U+0300 on, below
  # which all text is in Normalization Form C.
  private def self.trivially_composed?(text : String) : Bool
    bytes = text.to_unsafe
    size = text.bytesize
    at = Text.ascii_end(text, 0)
    while size &- at >= 8
      word = Text.load(bytes + at)
      # The high bit survives in bytes from 0xCC on, the lead byte of U+0300.
      carry = (word & 0x7F7F_7F7F_7F7F_7F7F_u64) &+ 0x3434_3434_3434_3434_u64
      return false unless carry & word & 0x8080_8080_8080_8080_u64 == 0
      at &+= 8
    end
    while at < size
      return false if bytes[at] >= 0xCC
      at &+= 1
    end
    true
  end

  # Returns the offsets of the last character and of the end of the run of
  # characters from *at* on that are ASCII or for which the block is truthy.
  # Both are *at* if the run is empty.
  @[AlwaysInline]
  private def self.inert_run(text : String, at : Int32, & : Properties -> Bool) : {Int32, Int32}
    bytes = text.to_unsafe
    last = at
    while at < text.bytesize
      if bytes[at] < 0x80
        at = Text.ascii_end(text, at)
        last = at &- 1
      else
        properties, width = Text.properties(text, at)
        break unless yield properties

        last = at
        at &+= width
      end
    end
    {last, at}
  end

  private def self.compose_into(text : String, at : Int32, sink) : Nil
    composer = Composer.new(sink)
    bytes = text.to_slice
    while at < bytes.size
      return if sink.failed?

      last, finish = inert_run(text, at, &.nfc_inert?)
      if finish > at
        # Nothing before the run composes with it, but what follows may compose
        # with its last character.
        composer.flush
        last = finish if finish == bytes.size
        sink.write(bytes[at, last &- at])
        sink.commit(last)
        at = last
        break if at == bytes.size
      end

      code, width = Text.decode(text, at)
      if code < 0x80
        composer.push(code, 0_u8)
      else
        first = true
        Canonical.expand(code) do |part, combining_class|
          begins = composer.push(part, combining_class)
          sink.commit(at) if first && begins
          first = false
        end
      end
      at &+= width
    end
    composer.flush
  end

  private def self.decomposed?(text : String) : Bool
    last_class = 0_u8
    at = Text.ascii_end(text, 0)
    while at < text.bytesize
      if text.to_unsafe[at] < 0x80
        last_class = 0_u8
        at = Text.ascii_end(text, at)
        next
      end

      code, width = Text.decode(text, at)
      at &+= width
      if Properties.new(Lookup.packed(code)).nfd_inert?
        last_class = 0_u8
        next
      end
      return false if Canonical.decompose(code)

      combining_class = Canonical.combining_class(code)
      return false if combining_class != 0 && combining_class < last_class

      last_class = combining_class
    end
    true
  end

  private def self.decompose_into(text : String, io : IO) : Nil
    sink = WriteSink.new(io)
    marks = MarkRun.new
    bytes = text.to_slice
    at = 0
    while at < bytes.size
      _, finish = inert_run(text, at, &.nfd_inert?)
      if finish > at
        marks.drain { |mark, _| sink.push(mark) }
        sink.write(bytes[at, finish &- at])
        at = finish
        next
      end

      code, width = Text.decode(text, at)
      Canonical.expand(code) do |part, combining_class|
        if combining_class == 0
          marks.drain { |mark, _| sink.push(mark) }
          sink.push(part)
        else
          marks.push(part, combining_class)
        end
      end
      at &+= width
    end
    marks.drain { |mark, _| sink.push(mark) }
  end
end
