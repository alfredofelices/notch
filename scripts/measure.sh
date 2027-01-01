#!/bin/bash
# Measures CPU and memory of a process and all its descendants.
#
#   scripts/measure.sh <pid> [seconds=50]
#
# Samples with top every 5 s and discards the first sample. CPU is a percentage of one core.
# Exits 1 when the mean CPU is above MAX_CPU or the peak memory is above MAX_MEM_MB (both
# optional). A child that starts and exits between two samples is not counted.
set -euo pipefail

usage() { echo "usage: $0 <pid> [seconds=50]" >&2; exit 2; }

[ $# -ge 1 ] && [ $# -le 2 ] || usage
pid="$1"
seconds="${2:-50}"
case "$pid" in ''|*[!0-9]*) usage ;; esac
case "$seconds" in ''|*[!0-9]*) usage ;; esac
[ "$seconds" -ge 5 ] || { echo "seconds must be at least 5" >&2; exit 2; }
for limit in "${MAX_CPU:-}" "${MAX_MEM_MB:-}"; do
    case "$limit" in *[!0-9.]*) echo "MAX_CPU and MAX_MEM_MB must be numbers" >&2; exit 2 ;; esac
done
ps -p "$pid" >/dev/null || { echo "no process with pid $pid" >&2; exit 2; }

export LC_ALL=C
samples=$((seconds / 5 + 1))

top -l "$samples" -s 5 -stats pid,ppid,cpu,mem | awk \
    -v root="$pid" -v expected="$((samples - 1))" \
    -v max_cpu="${MAX_CPU:-}" -v max_mem="${MAX_MEM_MB:-}" '
function megabytes(text,    value, unit) {
    sub(/[+-]$/, "", text)
    unit = substr(text, length(text), 1)
    value = text + 0
    if (unit == "B") return value / 1048576
    if (unit == "K") return value / 1024
    if (unit == "G") return value * 1024
    return value
}
function finish(    id, grew, cpu_sum, mem_sum) {
    if (sample >= 2) {
        if (!(root in parent)) { gone = 1; return }
        split("", tree)
        tree[root] = 1
        do {
            grew = 0
            for (id in parent)
                if (!(id in tree) && (parent[id] in tree)) { tree[id] = 1; grew = 1 }
        } while (grew)
        for (id in tree) { cpu_sum += cpu[id]; mem_sum += mem[id] }
        measured++
        total += cpu_sum
        if (cpu_sum > peak_cpu) peak_cpu = cpu_sum
        if (mem_sum > peak_mem) peak_mem = mem_sum
        printf "sample %d: cpu %.1f%%  mem %.1f MB\n", measured, cpu_sum, mem_sum
        fflush()
    }
}
/^Processes:/ {
    finish()
    sample++
    rows = 0
    split("", parent); split("", cpu); split("", mem)
    next
}
$1 == "PID" { rows = 1; next }
rows && NF >= 4 {
    id = $1
    sub(/[^0-9].*$/, "", id)
    parent[id] = $2
    cpu[id] = $3
    mem[id] = megabytes($4)
}
END {
    finish()
    if (gone || measured < expected) {
        print "process " root " exited during the measurement" > "/dev/stderr"
        exit 2
    }
    mean = total / measured
    printf "cpu mean %.2f%%  cpu max %.2f%%  peak mem %.1f MB  (%d samples)\n", mean, peak_cpu, peak_mem, measured
    if (max_cpu != "" && mean > max_cpu + 0) { print "FAIL: mean CPU above " max_cpu "%"; failed = 1 }
    if (max_mem != "" && peak_mem > max_mem + 0) { print "FAIL: peak memory above " max_mem " MB"; failed = 1 }
    exit failed
}'
