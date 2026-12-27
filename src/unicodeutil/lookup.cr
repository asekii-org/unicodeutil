module UnicodeUtil
  private module Lookup
    # Returns the packed properties of *cp*.
    @[AlwaysInline]
    def self.packed(cp : UInt32) : UInt64
      if cp < 0x80
        ASCII_PROPS.unsafe_fetch(cp)
      elsif cp < 0x10000
        dictionary(BMP_IDX1.unsafe_fetch((cp >> 4) &- 8), cp)
      else
        supplementary(cp)
      end
    end

    # Kept out of line so that loops over `packed` stay small.
    @[NoInline]
    private def self.supplementary(cp : UInt32) : UInt64
      if cp < 0x40000
        rel = cp &- 0x10000
        mid = SUPP_IDX1.unsafe_fetch(rel >> 9).to_u32 &+ ((rel >> 4) & 0x1F)
        dictionary(SUPP_IDX2.unsafe_fetch(mid), cp)
      elsif cp &- 0xE0000 < 0x200
        dictionary(PLANE14_IDX1.unsafe_fetch((cp &- 0xE0000) >> 4), cp)
      elsif (cp & 0xFFFE) == 0xFFFE
        NONCHARACTER_PROPS
      elsif cp &- 0xE0200 < 0xE00
        PLANE14_IGNORABLE_PROPS
      elsif cp >= 0xF0000
        PRIVATE_USE_PROPS
      else
        UNASSIGNED_PROPS
      end
    end

    @[AlwaysInline]
    private def self.dictionary(block : UInt16, cp : UInt32) : UInt64
      offset = block.to_u32 &+ (cp & 0xF)
      byte = offset &+ (offset >> 1)
      pair = STAGE2.unsafe_fetch(byte).to_u32 | (STAGE2.unsafe_fetch(byte &+ 1).to_u32 << 8)
      PROPS_DICT.unsafe_fetch((pair >> ((offset & 1) << 2)) & 0xFFF)
    end

    # Returns the index of the first element of sorted *slice* for which the
    # block is false.
    def self.partition_point(slice : Slice(T), & : T -> Bool) : Int32 forall T
      low = 0
      size = slice.size
      while size > 0
        half = size >> 1
        if yield slice.unsafe_fetch(low &+ half)
          low &+= half &+ 1
          size &-= half &+ 1
        else
          size = half
        end
      end
      low
    end

    # Returns the index of the element of sorted *slice* whose block value is *key*.
    def self.find(slice : Slice(T), key : K, & : T -> K) : Int32? forall T, K
      index = partition_point(slice) { |element| (yield element) < key }
      index if index < slice.size && (yield slice.unsafe_fetch(index)) == key
    end
  end
end
