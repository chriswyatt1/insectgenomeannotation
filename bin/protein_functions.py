#!/usr/bin/env python3

# Written by Chris Wyatt (@chriswyatt1) with AI assistance, released under the MIT license.
"""
Count the genes of an annotation that have a similar protein in Swiss-Prot, an InterPro
domain or family, or GO terms.

The names of the proteins should be followed by 'gene=<gene ID>', as written by AGAT. A gene
is counted once, even if several of its transcripts have a match.

Usage:
  protein_functions.py --proteins proteins.fasta --blast swissprot.tsv \\
      --interproscan interproscan.tsv --name sample --output sample.tsv
"""

import argparse


def read_genes(path):
    """Return the gene of each protein in a FASTA file."""
    genes = {}
    with open(path) as handle:
        for line in handle:
            if line.startswith(">"):
                name, *description = line[1:].split()
                attributes = dict(pair.split("=", 1) for pair in description if "=" in pair)
                genes[name] = attributes.get("gene", name)
    return genes


def read_table(path):
    """Yield the columns of each line in a table."""
    with open(path) as handle:
        for line in handle:
            if line.strip():
                yield line.rstrip("\n").split("\t")


def has_value(row, column):
    """Return True if a column of an InterProScan table is there and isn't empty."""
    return len(row) > column and row[column] not in ("", "-")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--proteins", required=True, help="Proteins of the annotation, in FASTA format")
    parser.add_argument("--blast", help="Matches in Swiss-Prot, as a table from BLAST (-outfmt 6)")
    parser.add_argument("--interproscan", help="Table from InterProScan (TSV)")
    parser.add_argument("--name", required=True, help="Name of the annotation")
    parser.add_argument("--output", required=True, help="Output file")
    args = parser.parse_args()

    genes = read_genes(args.proteins)
    total = len(set(genes.values()))
    found = {}
    if args.blast:
        found["swissprot"] = {genes[row[0]] for row in read_table(args.blast)}
    if args.interproscan:
        rows = list(read_table(args.interproscan))
        found["interpro"] = {genes[row[0]] for row in rows if has_value(row, 11)}
        found["go"] = {genes[row[0]] for row in rows if has_value(row, 13)}

    row = {"annotation": args.name, "genes": total}
    for source, names in found.items():
        row[f"{source}_genes"] = len(names)
        row[f"{source}_pct"] = round(100 * len(names) / total, 2) if total else 0
    row["no_function_genes"] = total - len(set().union(*found.values()))

    with open(args.output, "w") as output:
        print(*row.keys(), sep="\t", file=output)
        print(*row.values(), sep="\t", file=output)


if __name__ == "__main__":
    main()
