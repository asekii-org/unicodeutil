require "../bench_helper"

private CELLS = ->(text : String) { UnicodeUtil::Cells.of(text) }

private CLUSTERS = ->(text : String) do
  total = 0
  UnicodeUtil::Cells.each_cluster(text) { |_, _, width| total &+= width }
  total
end

private PLACED = ->(text : String) do
  placer = UnicodeUtil::Cells::Placer.new
  total = 0
  text.each_char { |char| total &+= 1 if placer.put(char).start? }
  total
end

Bench.each("Terminal cells, 64 KiB", Bench::TEXTS, &CELLS)
Bench.each("Terminal cells, short strings", Bench::SHORT, &CELLS)
Bench.each("Terminal cells, runs", Bench::RUNS, &CELLS)
Bench.each("Terminal cell clusters, 64 KiB", Bench::TEXTS, &CLUSTERS)
Bench.each("Terminal cell placer, 64 KiB", Bench::TEXTS, &PLACED)
