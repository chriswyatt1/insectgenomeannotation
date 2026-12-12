#!/usr/bin/env python3

# Written by Chris Wyatt (@chriswyatt1) with AI assistance, released under the MIT license.
# Based on 3_find_duplicates.sh by Alex-cdea
# (https://github.com/Alex-cdea/Gene_annotation_source_drives_artefacts_in_comparative_genomics)
"""
Find long regions that are present twice in a genome assembly.

The input is a PAF file made by aligning the assembly with itself
(minimap2 -P -D). Each duplicate is usually in the file twice: once with the
first copy as the query, and once with the second.

There are two modes:

  standard  For each alignment, keep the copy on the longer sequence and mark the
            other one as a duplicate. If both are on sequences of the same length,
            keep the one that comes first by name and position.

  original  Take every second alignment in the file, and mark its target as a
            duplicate, as in the original script.

Output files:
  <prefix>.bed  regions marked as duplicates, 0-based
  <prefix>.tsv  each duplicate with the copy that is kept, 1-based

Usage:
  duplicated_regions.py --paf self.paf --min-length 300000 --mode standard --prefix sample
"""

import argparse
import sys


def read_paf(handle):
    """Yield one dictionary for each alignment in a PAF file."""
    for number, line in enumerate(handle, 1):
        if not line.strip():
            continue
        f = line.rstrip("\n").split("\t")
        if len(f) < 12:
            sys.exit(f"ERROR: line {number} of the PAF file has {len(f)} columns, but should have at least 12")
        yield {
            "query": (f[0], int(f[2]), int(f[3])),
            "target": (f[5], int(f[7]), int(f[8])),
            "query_length": int(f[1]),
            "target_length": int(f[6]),
        }


def is_separate(aln):
    """Return False if a region is aligned to itself, or to a region that overlaps it."""
    q_name, q_start, q_end = aln["query"]
    t_name, t_start, t_end = aln["target"]
    return q_name != t_name or q_start > t_end or q_end < t_start


def is_long(aln, min_length):
    """Return True if both copies are longer than min_length."""
    return all(end - start > min_length for _, start, end in (aln["query"], aln["target"]))


def find_standard(alignments, min_length):
    """Return (duplicate, kept) for each alignment, choosing the same copy whichever one is the query."""
    pairs = []
    for aln in alignments:
        if not is_separate(aln) or not is_long(aln, min_length):
            continue
        copies = [(-aln["query_length"], aln["query"]), (-aln["target_length"], aln["target"])]
        kept, duplicate = sorted(copies)
        pairs.append((duplicate[1], kept[1]))
    return sorted(set(pairs))


def find_original(alignments, min_length):
    """Return (duplicate, kept) in the same way as the original script."""
    candidates = []
    for aln in alignments:
        _, q_start, q_end = aln["query"]
        _, t_start, t_end = aln["target"]
        # Skip alignments that share a start or an end position
        if q_start == t_start or q_end == t_end:
            continue
        if is_separate(aln):
            candidates.append(aln)
    return [(aln["target"], aln["query"]) for aln in candidates[1::2] if is_long(aln, min_length)]


def merge(regions):
    """Merge overlapping regions."""
    merged = []
    for name, start, end in sorted(regions):
        if merged and merged[-1][0] == name and start <= merged[-1][2]:
            merged[-1][2] = max(merged[-1][2], end)
        else:
            merged.append([name, start, end])
    return merged


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--paf", required=True, help="Alignment of the assembly with itself, in PAF format")
    parser.add_argument("--min-length", type=int, default=300000, help="Only use copies longer than this (default: 300000)")
    parser.add_argument("--mode", choices=["standard", "original"], default="standard", help="See above (default: standard)")
    parser.add_argument("--prefix", required=True, help="Prefix of the output files")
    args = parser.parse_args()

    with open(args.paf) as handle:
        find = find_standard if args.mode == "standard" else find_original
        pairs = find(read_paf(handle), args.min_length)

    with open(f"{args.prefix}.bed", "w") as bed:
        for name, start, end in merge(duplicate for duplicate, _ in pairs):
            print(name, start, end, sep="\t", file=bed)

    with open(f"{args.prefix}.tsv", "w") as tsv:
        print("duplicate", "duplicate_start", "duplicate_end", "kept", "kept_start", "kept_end", sep="\t", file=tsv)
        for (d_name, d_start, d_end), (k_name, k_start, k_end) in pairs:
            print(d_name, d_start + 1, d_end, k_name, k_start + 1, k_end, sep="\t", file=tsv)


if __name__ == "__main__":
    main()
