require "./cells/codepoint"
require "./cells/policy"
require "./cells/placer"
require "./cells/engine"

# Measures the terminal cells that code points and text take, by kitty's algorithm for splitting
# text into cells. Escape sequences take no cells.
#
# A cluster takes at most 2 cells here, whereas `UnicodeUtil.display_width` adds up the columns of
# its characters. Each ill-formed UTF-8 sequence counts as one U+FFFD, as terminals decode it, not
# each of its bytes.
#
# ```
# UnicodeUtil::Cells.of('漢')                             # => 2
# UnicodeUtil::Cells.of("e\u{0301}")                     # => 1
# UnicodeUtil::Cells.of("\u{1F469}\u{200D}\u{1F4BB} ok") # => 5
# UnicodeUtil::Cells.of("\e[1mbold\e[0m")                # => 4
# UnicodeUtil::Cells.each_cluster("a\u{1F44D}\u{1F3FD}") { |offset, size, width| p({offset, size, width}) }
# # {0, 1, 1}
# # {1, 8, 2}
# ```
module UnicodeUtil::Cells
  # Returns the cells *codepoint* takes on its own: 0, 1 or 2. C0 controls and invalid code points
  # take 0.
  def self.of(codepoint : Codepoint, policy : Policy = Policy.new) : Int32
    cp = ord(codepoint)
    return 0 if cp.to_u32! < 0x20
    props = UnicodeUtil.properties(cp)
    props.invalid? ? 0 : policy.cells(props)
  end

  # Returns the cells *text* takes, the sum of its clusters' widths. Ill-formed UTF-8 counts as
  # U+FFFD.
  def self.of(text : String, policy : Policy = Policy.new) : Int32
    of(text.to_slice, policy)
  end

  # :ditto:
  def self.of(bytes : Bytes, policy : Policy = Policy.new) : Int32
    engine = Engine.new(policy)
    engine.feed(bytes.to_unsafe, bytes.size, true) { }
    engine.total
  end

  # Returns the cells *codepoints* take, the sum of their clusters' widths.
  def self.of(codepoints : Enumerable(Char) | Enumerable(Int32) | Enumerable(UInt32), policy : Policy = Policy.new) : Int32
    engine = Engine.new(policy)
    codepoints.each { |codepoint| engine.put(ord(codepoint), 0) { } }
    engine.total
  end

  # Yields the byte offset, byte size and width (0, 1 or 2) of each cluster of *text*: the code points
  # a terminal puts in one cell, or a C0 control, or zero-width code points with no cell to join, or
  # a run of escape sequences. The clusters cover *text* without gaps.
  def self.each_cluster(text : String, policy : Policy = Policy.new, & : Int32, Int32, Int32 ->) : Nil
    each_cluster(text.to_slice, policy) { |offset, size, width| yield offset, size, width }
  end

  # :ditto:
  def self.each_cluster(bytes : Bytes, policy : Policy = Policy.new, & : Int32, Int32, Int32 ->) : Nil
    Engine.walk(bytes, policy) { |offset, size, width| yield offset, size, width }
  end

  # Yields the index, length and width of each cluster of *codepoints*, counted in code points.
  def self.each_cluster(codepoints : Enumerable(Char) | Enumerable(Int32) | Enumerable(UInt32), policy : Policy = Policy.new, & : Int32, Int32, Int32 ->) : Nil
    engine = Engine.new(policy)
    index = 0
    codepoints.each do |codepoint|
      engine.put(ord(codepoint), index) { |offset, size, width| yield offset, size, width }
      index &+= 1
    end
    engine.finish(index) { |offset, size, width| yield offset, size, width }
  end

  # Returns the index at which the cluster before *index* starts, 0 when there is none.
  #
  # Inside a cluster that is the start of this cluster.
  #
  # ```
  # UnicodeUtil::Cells.cluster_before(['a', 'e', '\u{0301}'], 3) # => 1
  # ```
  def self.cluster_before(codepoints : Enumerable(Char) | Enumerable(Int32) | Enumerable(UInt32), index : Int32, policy : Policy = Policy.new) : Int32
    start = 0
    each_cluster(codepoints, policy) do |offset, _, _|
      return start if offset >= index
      start = offset
    end
    start
  end

  # Returns the index at which the cluster at *index* ends, the number of code points when there is
  # none.
  #
  # ```
  # UnicodeUtil::Cells.cluster_after(['a', 'e', '\u{0301}'], 1) # => 3
  # ```
  def self.cluster_after(codepoints : Enumerable(Char) | Enumerable(Int32) | Enumerable(UInt32), index : Int32, policy : Policy = Policy.new) : Int32
    stop = 0
    each_cluster(codepoints, policy) do |offset, size, _|
      stop = offset + size
      return stop if stop > index
    end
    stop
  end
end
