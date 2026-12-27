module UnicodeUtil
  private module Text
    # Returns the start of the character that contains byte *at*.
    def self.floor(text : String, at : Int32) : Int32
      return at if at >= text.bytesize

      bytes = text.to_unsafe
      start = at
      while start > 0 && at &- start < 3 && (bytes[start] & 0xC0) == 0x80
        start &-= 1
      end
      return at if start == at

      start &+ Char::Reader.new(text, start).current_char_width > at ? start : at
    end

    # Returns *at*, or the end of the character that contains it.
    def self.ceil(text : String, at : Int32) : Int32
      start = floor(text, at)
      start == at ? at : start &+ Char::Reader.new(text, start).current_char_width
    end

    def self.crlf?(first : UInt8, second : UInt8) : Bool
      first == 0x0D && second == 0x0A
    end

    # Returns eight bytes, the first one lowest.
    def self.load(bytes : UInt8*) : UInt64
      IO::ByteFormat::LittleEndian.decode(UInt64, bytes.to_slice(8))
    end

    # Returns the end of the ASCII run that starts at *from*, at most *size*.
    def self.ascii_end(text : String, from : Int32, size : Int32 = text.bytesize) : Int32
      bytes = text.to_unsafe
      while size &- from >= 8
        high = load(bytes + from) & 0x8080_8080_8080_8080_u64
        return from &+ (high.trailing_zeros_count.to_i32! >> 3) unless high == 0
        from &+= 8
      end
      while from < size && bytes[from] < 0x80
        from &+= 1
      end
      from
    end

    # Returns the end of the run of ASCII letters, digits and underscores from *from*.
    def self.word_end(text : String, from : Int32) : Int32
      bytes = text.to_unsafe
      size = text.bytesize
      while size &- from >= 8
        word = load(bytes + from)
        matches = in_range(word, 0x30, 0x39) | in_range(word | 0x2020_2020_2020_2020_u64, 0x61, 0x7A) |
                  in_range(word, 0x5F, 0x5F)
        stops = ~(matches & ~word) & HIGH_BITS
        return from &+ (stops.trailing_zeros_count.to_i32! >> 3) unless stops == 0
        from &+= 8
      end
      while from < size && word_byte?(bytes[from])
        from &+= 1
      end
      from
    end

    # Returns the end of the run of ASCII letters from *from*.
    def self.letters_end(text : String, from : Int32) : Int32
      bytes = text.to_unsafe
      size = text.bytesize
      while size &- from >= 8
        word = load(bytes + from)
        matches = in_range(word | 0x2020_2020_2020_2020_u64, 0x61, 0x7A)
        stops = ~(matches & ~word) & HIGH_BITS
        return from &+ (stops.trailing_zeros_count.to_i32! >> 3) unless stops == 0
        from &+= 8
      end
      while from < size && 0x61 <= (bytes[from] | 0x20) <= 0x7A
        from &+= 1
      end
      from
    end

    # Returns the end of the run of spaces from *from*.
    def self.space_end(text : String, from : Int32) : Int32
      bytes = text.to_unsafe
      size = text.bytesize
      while size &- from >= 8
        other = load(bytes + from) ^ 0x2020_2020_2020_2020_u64
        return from &+ (other.trailing_zeros_count.to_i32! >> 3) unless other == 0
        from &+= 8
      end
      while from < size && bytes[from] == 0x20
        from &+= 1
      end
      from
    end

    def self.word_byte?(byte : UInt8) : Bool
      char = byte.unsafe_chr
      char.ascii_alphanumeric? || char == '_'
    end

    HIGH_BITS = 0x8080_8080_8080_8080_u64

    # Sets the high bit of every byte whose low seven bits are in *first*..*last*.
    def self.in_range(word : UInt64, first : UInt8, last : UInt8) : UInt64
      low = word & ~HIGH_BITS
      ~(low &+ splat(127_u8 &- last)) & (low &+ splat(128_u8 &- first)) & HIGH_BITS
    end

    private def self.splat(byte : UInt8) : UInt64
      byte.to_u64! &* 0x0101_0101_0101_0101_u64
    end

    # Invalid bytes decode to `INVALID | byte`, which no table contains.
    INVALID = 0x110000_u32

    # Returns the code point at *at* and its width in bytes.
    #
    # Each byte is read only after the one before it proved to be part of the
    # sequence, so the terminating zero byte of *text* stops the reads.
    @[AlwaysInline]
    def self.decode(text : String, at : Int32) : {UInt32, Int32}
      bytes = text.to_unsafe + at
      first = bytes[0].to_u32!
      return {first, 1} if first < 0x80

      if first &- 0xC2 < 0x1E
        second = bytes[1].to_u32! ^ 0x80
        return {((first & 0x1F) << 6) | second, 2} if second < 0x40
      elsif first &- 0xE0 < 0x10
        second = bytes[1].to_u32! ^ 0x80
        if second < 0x40
          third = bytes[2].to_u32! ^ 0x80
          code = ((first & 0x0F) << 12) | (second << 6) | third
          return {code, 3} if third < 0x40 && code >= 0x800 && code &- 0xD800 >= 0x800
        end
      elsif first &- 0xF0 < 5
        second = bytes[1].to_u32! ^ 0x80
        if second < 0x40
          third = bytes[2].to_u32! ^ 0x80
          if third < 0x40
            fourth = bytes[3].to_u32! ^ 0x80
            code = ((first & 0x07) << 18) | (second << 12) | (third << 6) | fourth
            return {code, 4} if fourth < 0x40 && code &- 0x10000 < 0x100000
          end
        end
      end
      {INVALID | first, 1}
    end

    # Returns the properties of the character at *at* and its width in bytes.
    # Invalid bytes have those of a private-use character.
    @[AlwaysInline]
    def self.properties(text : String, at : Int32) : {Properties, Int32}
      code, width = decode(text, at)
      {Properties.new(Lookup.packed(code)), width}
    end

    # Writes the bytes that decode to *code* and returns their number.
    def self.encode(code : UInt32, buffer : UInt8*) : Int32
      if code >= INVALID
        buffer[0] = code.to_u8!
        return 1
      end

      size = 0
      code.unsafe_chr.each_byte do |byte|
        buffer[size] = byte
        size &+= 1
      end
      size
    end
  end
end
