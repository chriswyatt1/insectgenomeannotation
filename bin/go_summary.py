#!/usr/bin/env python3

# Written by Chris Wyatt (@chriswyatt1) with AI assistance, released under the MIT license.
"""
Count the genes that have each GO term, and the genes that have any, in a table from eggNOG-mapper.

There should be one protein for each gene, so that genes with more transcripts don't count more.

Usage:
  go_summary.py --proteins proteins.fasta --annotations sample.emapper.annotations \\
      --obo go-basic.obo --name sample --terms terms.tsv --summary summary.tsv
"""

import argparse
import gzip
from collections import Counter


def open_text(path):
    """Open a text file, which can be gzipped."""
    return gzip.open(path, "rt") if path.endswith(".gz") else open(path)


def read_obo(path):
    """Return the name and namespace of each GO term. Terms that were merged get those of the new term."""
    terms = {}
    ids, fields = [], {}

    def save():
        for term in ids:
            terms[term] = (fields.get("name", ""), fields.get("namespace", ""))

    with open_text(path) as handle:
        for line in handle:
            if line.startswith("["):
                save()
                ids, fields = [], {}
            key, _, value = line.rstrip("\n").partition(": ")
            if key in ("id", "alt_id"):
                ids.append(value)
            elif key in ("name", "namespace"):
                fields[key] = value
    save()
    return terms


def read_annotations(path):
    """Yield the GO terms of each protein in a table from eggNOG-mapper."""
    with open(path) as handle:
        for line in handle:
            row = line.rstrip("\n").split("\t")
            if line.startswith("#query"):
                column = row.index("GOs")
            elif row[0] and not line.startswith("##"):
                yield set() if row[column] == "-" else set(row[column].split(","))


def percentage(number, total):
    return round(100 * number / total, 2) if total else 0


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--proteins", required=True, help="Proteins of the annotation, one for each gene, in FASTA format")
    parser.add_argument("--annotations", required=True, help="Table from eggNOG-mapper (.emapper.annotations)")
    parser.add_argument("--obo", required=True, help="Names of the GO terms, in OBO format")
    parser.add_argument("--name", required=True, help="Name of the annotation")
    parser.add_argument("--terms", required=True, help="Output file with the number of genes for each GO term")
    parser.add_argument("--summary", required=True, help="Output file with the number of genes that have GO terms")
    args = parser.parse_args()

    with open(args.proteins) as handle:
        genes = sum(line.startswith(">") for line in handle)
    names = read_obo(args.obo)
    proteins = list(read_annotations(args.annotations))
    counts = Counter(term for terms in proteins for term in terms)
    with_go = sum(bool(terms) for terms in proteins)

    with open(args.terms, "w") as output:
        print("annotation", "go_id", "name", "namespace", "genes", sep="\t", file=output)
        for term, number in sorted(counts.items(), key=lambda item: (-item[1], item[0])):
            print(args.name, term, *names.get(term, ("", "")), number, sep="\t", file=output)

    row = {
        "annotation": args.name,
        "genes": genes,
        "eggnog_genes": len(proteins),
        "eggnog_pct": percentage(len(proteins), genes),
        "go_genes": with_go,
        "go_pct": percentage(with_go, genes),
        "go_terms": len(counts),
    }
    with open(args.summary, "w") as output:
        print(*row.keys(), sep="\t", file=output)
        print(*row.values(), sep="\t", file=output)


if __name__ == "__main__":
    main()
