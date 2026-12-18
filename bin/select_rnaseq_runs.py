#!/usr/bin/env python3

# Written by Chris Wyatt (@chriswyatt1) with AI assistance, released under the MIT license.
# Based on 1_database_prep_clustering.sh by Alex-cdea
# (https://github.com/Alex-cdea/Gene_annotation_source_drives_artefacts_in_comparative_genomics)
"""
Choose public RNA-seq runs to use for annotating the genome of a species.

The input is the 'runinfo' table of the NCBI Sequence Read Archive (SRA) for the genus.
Runs from the species are used if there are any, and runs from the rest of the genus if not.
The best runs are used for annotation, and the next best are kept in reserve, in rounds of
--reserve runs. Each round is only used if the runs before it don't have enough reads.

There are two modes:

  standard  Only use RNA-seq from short-read sequencing machines, with at least
            --min-reads reads. Choose paired-end runs first, then the longest reads.

  original  Use any type of library and sequencing machine, in the same order as the
            original script.

Output:
  <prefix>.tsv  chosen runs, best first. 'role' is 'annotation' or 'reserve', and 'round' is 0 for
                annotation runs and 1 or more for reserve runs

Usage:
  select_rnaseq_runs.py --runinfo runinfo.csv --species "Apis mellifera" --prefix sample
"""

import argparse
import csv
import re

SHORT_READ_PLATFORMS = {"ILLUMINA", "DNBSEQ", "BGISEQ", "ELEMENT"}
COLUMNS = ["Run", "LibraryLayout", "avgLength", "spots", "Platform", "LibraryStrategy", "ScientificName", "BioSample"]


def number(text):
    """Return a whole number, or 0 if the column is empty."""
    try:
        return int(float(text))
    except ValueError:
        return 0


def reads(run):
    """Return the number of reads in a run, counting both reads of a pair."""
    return number(run["spots"]) * (2 if run["LibraryLayout"] == "PAIRED" else 1)


def select_standard(path, species, min_reads):
    """Return the suitable runs of the species, or of its genus, best first."""
    with open(path, newline="") as handle:
        # The header is repeated in long tables, and there can be empty lines
        runs = [run for run in csv.DictReader(handle) if run["Run"] and run["Run"] != "Run"]
    runs = [
        run
        for run in runs
        if run["LibraryStrategy"] == "RNA-Seq"
        and run["LibrarySource"] == "TRANSCRIPTOMIC"
        and run["Platform"] in SHORT_READ_PLATFORMS
        and reads(run) >= min_reads
    ]
    words = species.split()
    for level in (words[:2], words[:1]):
        chosen = [run for run in runs if run["ScientificName"].split()[: len(level)] == level]
        if chosen:
            break
    return sorted(chosen, key=lambda run: (run["LibraryLayout"] != "PAIRED", -number(run["avgLength"]), run["Run"]))


def sort_fields(line):
    """Split a line into the same fields as 'sort'. Each field starts with the spaces and tabs before it."""
    return re.findall(r"[ \t]*[^ \t]+", line)


def select_original(path, species):
    """
    Return the same runs as the original script:

      awk -F, '$29 ~ SPECIES' | grep -v "METATRANSCRIPTOMIC\\|VIRAL RNA" | tr ',' '\\t' | sort -k16,16 -k7,7nr
    """
    with open(path) as handle:
        lines = [line.rstrip("\n") for line in handle]
    words = species.split()
    chosen = []
    for name in (" ".join(words[:2]), words[0]):
        for line in lines:
            fields = line.split(",")
            if len(fields) > 28 and name in fields[28] and not re.search("METATRANSCRIPTOMIC|VIRAL RNA", line):
                chosen.append(line.replace(",", "\t"))
        if chosen:
            break

    def key(line):
        fields = sort_fields(line)
        text = fields[15] if len(fields) > 15 else ""
        match = re.match(r"\s*(-?\d*\.?\d+)", fields[6]) if len(fields) > 6 else None
        return (text.encode(), -float(match.group(1)) if match else 0, line.encode())

    with open(path, newline="") as handle:
        runs = {run["Run"]: run for run in csv.DictReader(handle)}
    return [runs[line.split("\t")[0]] for line in sorted(chosen, key=key)]


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--runinfo", required=True, help="SRA runinfo table, in CSV format")
    parser.add_argument("--species", required=True, help="Scientific name of the species")
    parser.add_argument("--runs", type=int, default=3, help="Number of runs to use for annotation (default: 3)")
    parser.add_argument("--reserve", type=int, default=7, help="Number of runs in each round of reserve runs (default: 7)")
    parser.add_argument("--rounds", type=int, default=1, help="Number of rounds of reserve runs (default: 1)")
    parser.add_argument("--min-reads", type=int, default=0, help="Skip runs with fewer reads. Only for 'standard' (default: 0)")
    parser.add_argument("--mode", choices=["standard", "original"], default="standard", help="See above (default: standard)")
    parser.add_argument("--prefix", required=True, help="Prefix of the output file")
    args = parser.parse_args()

    if args.mode == "standard":
        runs = select_standard(args.runinfo, args.species, args.min_reads)
    else:
        runs = select_original(args.runinfo, args.species)

    with open(f"{args.prefix}.tsv", "w") as output:
        print("role", *COLUMNS, "round", sep="\t", file=output)
        for i, run in enumerate(runs[: args.runs + args.reserve * args.rounds]):
            if i < args.runs:
                role, round_number = "annotation", 0
            else:
                role, round_number = "reserve", (i - args.runs) // args.reserve + 1
            print(role, *(run[column] for column in COLUMNS), round_number, sep="\t", file=output)


if __name__ == "__main__":
    main()
