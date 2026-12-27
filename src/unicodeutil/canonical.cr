module UnicodeUtil
  # Canonical mappings on code points (UAX #15).
  private module Canonical
    HANGUL_S = 0xAC00_u32
    HANGUL_L = 0x1100_u32
    HANGUL_V = 0x1161_u32
    HANGUL_T = 0x11A7_u32

    HANGUL_S_COUNT = 11172_u32
    HANGUL_L_COUNT =    19_u32
    HANGUL_V_COUNT =    21_u32
    HANGUL_T_COUNT =    28_u32
    HANGUL_N_COUNT =   588_u32

    # The first code points with a combining class and with a decomposition.
    FIRST_MARK       =    0x300_u32
    FIRST_COMPOSITE  =     0xC0_u32
    CODE_POINT_MASK  = 0x1FFFFF_u64
    MAX_PENDING      =            8
    INSERTION_CUTOFF =           32

    @[AlwaysInline]
    def self.combining_class(code : UInt32) : UInt8
      code < FIRST_MARK ? 0_u8 : mark_class(code)
    end

    # Kept out of line so that loops over `combining_class` stay small.
    @[NoInline]
    private def self.mark_class(code : UInt32) : UInt8
      index = Lookup.partition_point(CCC_RANGES) { |entry| (entry & 0x1FFFFF) <= code } &- 1
      return 0_u8 if index < 0

      entry = CCC_RANGES.unsafe_fetch(index)
      code <= (entry & 0x1FFFFF) &+ ((entry >> 21) & 7) ? (entry >> 24).to_u8! : 0_u8
    end

    # Returns the one-step mapping of *code*, with a zero second part for
    # singletons, or `nil` if *code* maps to itself.
    def self.decompose(code : UInt32) : {UInt32, UInt32}?
      return if code < FIRST_COMPOSITE

      syllable = code &- HANGUL_S
      return decompose_hangul(code, syllable) if syllable < HANGUL_S_COUNT

      if CJK_BMP_FIRST <= code <= CJK_BMP_LAST
        target = DECOMP_CJK_BMP.unsafe_fetch(code &- CJK_BMP_FIRST).to_u32!
        return target == 0 ? supplementary_singleton(code) : {target, 0_u32}
      end

      if CJK_SUPP_FIRST <= code <= CJK_SUPP_LAST
        entry = DECOMP_CJK_SUPP.to_unsafe + (code &- CJK_SUPP_FIRST) &* 3
        target = entry[0].to_u32! | (entry[1].to_u32! << 8) | (entry[2].to_u32! << 16)
        return target == 0 ? nil : {target, 0_u32}
      end

      code <= 0xFFFF ? decompose_bmp(code) : decompose_supplementary(code)
    end

    private def self.decompose_hangul(code : UInt32, syllable : UInt32) : {UInt32, UInt32}
      trailing = syllable % HANGUL_T_COUNT
      return {code &- trailing, HANGUL_T &+ trailing} unless trailing == 0

      {HANGUL_L &+ syllable // HANGUL_N_COUNT,
       HANGUL_V &+ (syllable % HANGUL_N_COUNT) // HANGUL_T_COUNT}
    end

    private def self.decompose_bmp(code : UInt32) : {UInt32, UInt32}?
      if index = Lookup.find(DECOMP_BMP2_KEYS, code, &.to_u32!)
        pair = DECOMP_BMP2_VALS.unsafe_fetch(index)
        {pair & 0xFFFF, pair >> 16}
      elsif index = Lookup.find(DECOMP_BMP1_KEYS, code, &.to_u32!)
        {DECOMP_BMP1_VALS.unsafe_fetch(index).to_u32!, 0_u32}
      end
    end

    private def self.decompose_supplementary(code : UInt32) : {UInt32, UInt32}?
      if index = Lookup.find(DECOMP_SUPP2, code) { |entry| (entry & CODE_POINT_MASK).to_u32! }
        entry = DECOMP_SUPP2.unsafe_fetch(index)
        {((entry >> 21) & CODE_POINT_MASK).to_u32!, (entry >> 42).to_u32!}
      else
        supplementary_singleton(code)
      end
    end

    private def self.supplementary_singleton(code : UInt32) : {UInt32, UInt32}?
      if index = Lookup.find(DECOMP_SUPP1, code) { |entry| (entry & CODE_POINT_MASK).to_u32! }
        {(DECOMP_SUPP1.unsafe_fetch(index) >> 21).to_u32!, 0_u32}
      end
    end

    # Returns the primary composite of *first* and *second*.
    def self.compose(first : UInt32, second : UInt32) : UInt32?
      return if second < FIRST_MARK

      vowel = second &- HANGUL_V
      if vowel < HANGUL_V_COUNT
        leading = first &- HANGUL_L
        return unless leading < HANGUL_L_COUNT
        return HANGUL_S &+ leading &* HANGUL_N_COUNT &+ vowel &* HANGUL_T_COUNT
      end

      trailing = second &- HANGUL_T
      if 0 < trailing < HANGUL_T_COUNT
        syllable = first &- HANGUL_S
        return unless syllable < HANGUL_S_COUNT && syllable % HANGUL_T_COUNT == 0
        return first &+ trailing
      end

      if first <= 0xFFFF && second <= 0xFFFF
        if index = Lookup.find(COMP_BMP_KEYS, (first << 16) | second, &.itself)
          COMP_BMP_VALS.unsafe_fetch(index).to_u32!
        end
      else
        key = (first.to_u64! << 21) | second
        if index = Lookup.find(COMP_SUPP, key) { |entry| entry >> 21 }
          (COMP_SUPP.unsafe_fetch(index) & CODE_POINT_MASK).to_u32!
        end
      end
    end

    # Yields each code point of the full decomposition of *code* with its
    # combining class.
    def self.expand(code : UInt32, & : UInt32, UInt8 ->) : Nil
      syllable = code &- HANGUL_S
      if syllable < HANGUL_S_COUNT
        trailing = syllable % HANGUL_T_COUNT
        jamo = StaticArray[
          HANGUL_L &+ syllable // HANGUL_N_COUNT,
          HANGUL_V &+ (syllable % HANGUL_N_COUNT) // HANGUL_T_COUNT,
          HANGUL_T &+ trailing,
        ]
        (trailing == 0 ? 2 : 3).times { |index| yield jamo.to_unsafe[index], 0_u8 }
        return
      end

      pending = uninitialized UInt32[MAX_PENDING]
      pending[0] = code
      count = 1
      while count > 0
        count &-= 1
        part = pending.to_unsafe[count]
        if pair = decompose(part)
          unless pair[1] == 0
            pending.to_unsafe[count] = pair[1]
            count &+= 1
          end
          pending.to_unsafe[count] = pair[0]
          count &+= 1
        else
          yield part, combining_class(part)
        end
      end
    end
  end

  # Returns the Canonical_Combining_Class of *char*.
  def self.canonical_combining_class(char : Char) : UInt8
    Canonical.combining_class(char.ord.to_u32!)
  end

  # Returns the canonical decomposition of *char*, one step deep.
  #
  # The second character is `nil` for singletons, and for characters that
  # decompose to themselves.
  #
  # ```
  # UnicodeUtil.canonical_decomposition('é') # => {'e', '\u0301'}
  # UnicodeUtil.canonical_decomposition('e') # => {'e', nil}
  # ```
  def self.canonical_decomposition(char : Char) : {Char, Char?}
    pair = Canonical.decompose(char.ord.to_u32!)
    return {char, nil} unless pair

    {pair[0].unsafe_chr, pair[1] == 0 ? nil : pair[1].unsafe_chr}
  end

  # Returns the primary composite of *first* and *second*, or `nil` if there is
  # none.
  #
  # ```
  # UnicodeUtil.compose('e', '\u0301') # => 'é'
  # ```
  def self.compose(first : Char, second : Char) : Char?
    Canonical.compose(first.ord.to_u32!, second.ord.to_u32!).try(&.unsafe_chr)
  end
end
