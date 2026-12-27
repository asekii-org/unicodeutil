require "./cells_helper"

describe UnicodeUtil::Cells::Policy do
  it "defaults to graphemes, escape sequences and narrow ambiguous code points" do
    policy = UnicodeUtil::Cells::Policy.new
    policy.ambiguous.should eq(1)
    policy.graphemes?.should be_true
    policy.escapes?.should be_true
  end

  it "turns escape sequences off" do
    UnicodeUtil::Cells::Policy.new(escapes: false).escapes?.should be_false
  end

  it "rejects other ambiguous widths" do
    expect_raises(ArgumentError, "ambiguous width must be 1 or 2, not 3") { UnicodeUtil::Cells::Policy.new(ambiguous: 3) }
    expect_raises(ArgumentError) { UnicodeUtil::Cells::Policy.new(ambiguous: 0) }
  end
end
