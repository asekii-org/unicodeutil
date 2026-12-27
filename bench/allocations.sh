#!/bin/sh
# Shows what each operation allocates on 64 KiB of text, and from where.
#
# Usage: bench/allocations.sh [FILTER]
#   FILTER  only operations whose name contains it, such as "nfc" or "iterator"
#
# Needs `shards install`, ruby, and llvm-symbolizer or addr2line.
set -eu
cd "$(dirname "$0")/.."

resolver=lib/allocations_tracer/resolve.rb
if [ ! -f "$resolver" ]; then
  echo "allocations_tracer is missing: run 'shards install' first" >&2
  exit 1
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

crystal build bench/allocations.cr -o "$work/allocations"
if ! "$work/allocations" "${1:-}" 2>"$work/all.log"; then
  grep -vE '^(#|[mar] [0-9])' "$work/all.log" >&2 || true
  exit 1
fi

# Drops the allocations of the runtime and of the program itself.
sed -n '/^# alloc_log/p; /^# begin /,/^# end$/p' "$work/all.log" >"$work/marked.log"

# One row per operation and distinct result, naming the texts that share it.
awk '
  function flush_rows(  i) {
    for (i = 1; i <= rows; i++)
      printf "%8d  %10d  %-26s  %s\n", counts[i], sizes[i], operation, rows == 1 ? "every text" : texts[i]
    rows = 0
  }
  BEGIN { printf "%8s  %10s  %-26s  %s\n", "count", "bytes", "operation", "texts" }
  /^# begin / {
    split(substr($0, 9), parts, ": ")
    if (parts[1] != operation) { flush_rows(); operation = parts[1] }
    text = parts[2]; count = bytes = 0
    next
  }
  /^# end$/ {
    for (i = 1; i <= rows; i++)
      if (counts[i] == count && sizes[i] == bytes) { texts[i] = texts[i] " " text; next }
    rows++; counts[rows] = count; sizes[rows] = bytes; texts[rows] = text
    next
  }
  /^[mar] / { count++; bytes += $2 }
  END { flush_rows() }
' "$work/marked.log"
echo
ruby "$resolver" "$work/marked.log" "$work/allocations"
