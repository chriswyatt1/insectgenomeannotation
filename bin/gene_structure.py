#!/usr/bin/env python3

# Written by Chris Wyatt (@chriswyatt1) with AI assistance, released under the MIT license.
# Based on monoexon_report.sh by Alex-cdea
# (https://github.com/Alex-cdea/Gene_annotation_source_drives_artefacts_in_comparative_genomics)
"""
Count the genes in an annotation that have one exon, and those that overlap other genes.

Many single-exon or overlapping genes can be a sign of a poor annotation. The input
should have one transcript for each gene. Exons are counted from the coding sequence (CDS),
so that untranslated regions make no difference.

Usage:
  gene_structure.py --gff longest.gff --overlaps overlap_counts.tsv --name sample --output sample.tsv
"""

import argparse
from collections import Counter


def read_gff(path):
    """Return the number of genes, and the number of CDS parts of each transcript."""
    genes, cds = 0, Counter()
    with open(path) as handle:
        for line in handle:
            fields = line.rstrip("\n").split("\t")
            if line.startswith("#") or len(fields) < 9:
                continue
            if fields[2] == "gene":
                genes += 1
            elif fields[2] == "CDS":
                attributes = dict(pair.strip().split("=", 1) for pair in fields[8].split(";") if "=" in pair)
                for parent in attributes.get("Parent", "").split(","):
                    cds[parent] += 1
    return genes, cds


def read_overlaps(path):
    """Return the statistics made by gene_overlaps.R."""
    with open(path) as handle:
        next(handle)
        return {name: int(count) for name, count in (line.rstrip("\n").split("\t") for line in handle)}


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--gff", required=True, help="Annotation with one transcript for each gene")
    parser.add_argument("--overlaps", required=True, help="Counts of overlapping genes, from gene_overlaps.R")
    parser.add_argument("--name", required=True, help="Name of the annotation")
    parser.add_argument("--output", required=True, help="Output file")
    args = parser.parse_args()

    genes, cds = read_gff(args.gff)
    overlaps = read_overlaps(args.overlaps)
    single = sum(1 for parts in cds.values() if parts == 1)
    row = {
        "annotation": args.name,
        "genes": genes,
        "coding_genes": len(cds),
        "single_exon_genes": single,
        "single_exon_pct": round(100 * single / len(cds), 2) if cds else 0,
        "overlapping_genes": overlaps["Total number of overlapping genes"],
        "within_gene_same_strand": overlaps["Number of genes fully contained in same strand direction"],
        "within_gene_opposite_strand": overlaps["Number of genes fully contained in opposite strand direction"],
    }
    with open(args.output, "w") as output:
        print(*row.keys(), sep="\t", file=output)
        print(*row.values(), sep="\t", file=output)


if __name__ == "__main__":
    main()
