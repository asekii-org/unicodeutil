module UnicodeUtil
  # Returns the Script_Extensions property of *char* as a read-only slice.
  #
  # A character without explicit extensions yields its `.script` alone.
  def self.script_extensions(char : Char) : Slice(Script)
    cp = char.ord.to_u32!
    index = Lookup.partition_point(SCRIPT_EXT_META) { |meta| (meta & 0x1FFFFF) <= cp } &- 1
    if index >= 0
      meta = SCRIPT_EXT_META.unsafe_fetch(index)
      if cp &- (meta & 0x1FFFFF) <= (meta >> 21) & 0x3F
        return scripts(SCRIPT_EXT_POOL, SCRIPT_EXT_OFF.unsafe_fetch(index), (meta >> 27) & 0x1F)
      end
    end
    scripts(SCRIPT_SINGLE, script(char).value, 1)
  end

  # Returns `true` if the Script_Extensions property of *char* contains *script*.
  def self.script_extension?(char : Char, script : Script) : Bool
    script_extensions(char).includes?(script)
  end

  private def self.scripts(pool : Bytes, offset : Int, count : Int) : Slice(Script)
    Slice.new((pool.to_unsafe + offset).as(Script*), count.to_i32!, read_only: true)
  end
end
