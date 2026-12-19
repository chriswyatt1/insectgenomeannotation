#!/usr/bin/env python3

# Written by Chris Wyatt (@chriswyatt1) with AI assistance, released under the MIT license.
"""
Combine the GO terms that eggNOG-mapper and InterProScan find for each gene, and show which of
the two each term comes from.

The tools write GO terms in different ways. eggNOG-mapper also lists the more general terms above
each one, and InterProScan doesn't. Both can use old IDs of terms that were merged. To compare
them, old IDs are replaced by the current ones, and the general terms are added for both, using
the 'is_a' and 'part_of' links in the Gene Ontology.

There should be one protein for each gene, with 'gene=<gene ID>' after its name, as written by
AGAT. Both tools are compared for the same protein. InterProScan results of other proteins are
ignored.

Output:
  --terms    number of genes with each GO term, from both tools or from only one
  --genes    one line for each gene: which tools found GO terms, and the terms, without the more
             general terms above them
  --summary  number of genes with GO terms, from both tools or from only one

Usage:
  go_summary.py --proteins proteins.fasta --eggnog sample.emapper.annotations \\
      --interproscan sample.interproscan.tsv --obo go-basic.obo --name sample \\
      --terms terms.tsv --genes genes.tsv --summary summary.tsv
"""

import argparse
import gzip
import re
from collections import Counter

GO_ID = re.compile(r"GO:\d{7}")


def open_text(path):
    """Open a text file, which can be gzipped."""
    return gzip.open(path, "rt") if path.endswith(".gz") else open(path)


class Ontology:
    """Names of the GO terms, and the more general terms above each one."""

    def __init__(self, path):
        self.names, self.current, self.parents, self.found = {}, {}, {}, {}
        term = {}
        with open_text(path) as handle:
            for line in handle:
                if line.startswith("["):
                    self.add(term)
                    term = {}
                key, _, value = line.rstrip("\n").partition(": ")
                if key in ("id", "name", "namespace"):
                    term[key] = value
                elif key == "alt_id":
                    term.setdefault("old_ids", []).append(value)
                elif key == "is_a" or (key == "relationship" and value.startswith("part_of ")):
                    term.setdefault("parents", set()).update(GO_ID.findall(value)[:1])
        self.add(term)

    def add(self, term):
        if "id" in term:
            self.names[term["id"]] = (term.get("name", ""), term.get("namespace", ""))
            self.parents[term["id"]] = term.get("parents", set())
            for old_id in term.get("old_ids", []):
                self.current[old_id] = term["id"]

    def above(self, term):
        """Return every more general term above a term."""
        if term not in self.found:
            above = set()
            to_check = list(self.parents.get(term, ()))
            while to_check:
                parent = to_check.pop()
                if parent not in above:
                    above.add(parent)
                    to_check.extend(self.parents.get(parent, ()))
            self.found[term] = above
        return self.found[term]

    def complete(self, terms):
        """Replace old IDs, and add the more general terms."""
        terms = {self.current.get(term, term) for term in terms}
        return terms.union(*(self.above(term) for term in terms))

    def most_specific(self, terms):
        """Leave out terms that are above another one."""
        return terms.difference(*(self.above(term) for term in terms))


def read_proteins(path):
    """Return the gene of each protein, in the order of the file."""
    genes = {}
    with open(path) as handle:
        for line in handle:
            if line.startswith(">"):
                protein, *description = line[1:].split()
                attributes = dict(pair.split("=", 1) for pair in description if "=" in pair)
                genes[protein] = attributes.get("gene", protein)
    return genes


def read_eggnog(path):
    """Return the GO terms of each protein that has a match in eggNOG. Some have a match but no GO terms."""
    terms = {}
    with open(path) as handle:
        for line in handle:
            row = line.rstrip("\n").split("\t")
            if line.startswith("#query"):
                column = row.index("GOs")
            elif row[0] and not line.startswith("##"):
                terms[row[0]] = set(GO_ID.findall(row[column]))
    return terms


def read_interproscan(path):
    """Return the GO terms of each protein. Each protein has a line for every match, and GO terms are in column 14."""
    terms = {}
    with open(path) as handle:
        for line in handle:
            row = line.rstrip("\n").split("\t")
            if len(row) > 13:
                terms.setdefault(row[0], set()).update(GO_ID.findall(row[13]))
    return terms


def percentage(number, total):
    return round(100 * number / total, 2) if total else 0


def write_table(path, columns, rows):
    with open(path, "w") as output:
        for row in (columns, *rows):
            print(*row, sep="\t", file=output)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--proteins", required=True, help="Proteins of the annotation, one for each gene, in FASTA format")
    parser.add_argument("--eggnog", help="Table from eggNOG-mapper (.emapper.annotations)")
    parser.add_argument("--interproscan", help="Table from InterProScan, made with --goterms (TSV)")
    parser.add_argument("--obo", required=True, help="Gene Ontology, in OBO format")
    parser.add_argument("--name", required=True, help="Name of the annotation")
    parser.add_argument("--terms", required=True, help="Output file with the number of genes for each GO term")
    parser.add_argument("--genes", required=True, help="Output file with the GO terms of each gene, and where they come from")
    parser.add_argument("--summary", required=True, help="Output file with the number of genes that have GO terms")
    args = parser.parse_args()

    ontology = Ontology(args.obo)
    proteins = read_proteins(args.proteins)
    eggnog = read_eggnog(args.eggnog) if args.eggnog else {}
    interproscan = read_interproscan(args.interproscan) if args.interproscan else {}

    counts = {source: Counter() for source in ("both", "eggNOG", "InterProScan")}
    sources = Counter()
    gene_rows = []
    for protein, gene in proteins.items():
        from_eggnog = ontology.complete(eggnog.get(protein, set()))
        from_interproscan = ontology.complete(interproscan.get(protein, set()))
        terms = {
            "both": from_eggnog & from_interproscan,
            "eggNOG": from_eggnog - from_interproscan,
            "InterProScan": from_interproscan - from_eggnog,
        }
        for source, found in terms.items():
            counts[source].update(found)

        if from_eggnog and from_interproscan:
            source = "both"
        else:
            source = "eggNOG" if from_eggnog else "InterProScan" if from_interproscan else "none"
        sources[source] += 1
        # The most specific terms of each tool. One of these can be above a term that only the other tool found
        specific = ontology.most_specific(from_eggnog) | ontology.most_specific(from_interproscan)
        gene_rows.append((gene, protein, source, *(",".join(sorted(found & specific)) for found in terms.values())))

    totals = sum(counts.values(), Counter())
    write_table(
        args.terms,
        ("annotation", "go_id", "name", "namespace", "genes", "genes_both", "genes_eggnog_only", "genes_interproscan_only"),
        (
            (args.name, term, *ontology.names.get(term, ("", "")), number, *(found[term] for found in counts.values()))
            for term, number in sorted(totals.items(), key=lambda item: (-item[1], item[0]))
        ),
    )
    write_table(args.genes, ("gene", "protein", "source", "both", "eggnog_only", "interproscan_only"), gene_rows)

    genes = len(proteins)
    with_go = genes - sources["none"]
    row = {"annotation": args.name, "genes": genes}
    if args.eggnog:
        matches = sum(protein in eggnog for protein in proteins)
        row.update(eggnog_genes=matches, eggnog_pct=percentage(matches, genes))
    row.update(
        go_genes=with_go,
        go_pct=percentage(with_go, genes),
        both_genes=sources["both"],
        eggnog_only_genes=sources["eggNOG"],
        interproscan_only_genes=sources["InterProScan"],
        go_terms=len(totals),
    )
    write_table(args.summary, row.keys(), [row.values()])


if __name__ == "__main__":
    main()
