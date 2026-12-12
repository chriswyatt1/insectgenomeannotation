#!/usr/bin/env python3

# Written by Chris Wyatt (@chriswyatt1) with AI assistance, released under the MIT license.
# Based on 4_TE_protein_filtration.sh by Alex-cdea
# (https://github.com/Alex-cdea/Gene_annotation_source_drives_artefacts_in_comparative_genomics)
"""
Remove proteins that come from transposable elements (TEs), and DNA sequences that
are in the protein file.

A protein is kept if its transcript is in the GFF file. This should be the annotation
after removing every transcript that matches a TE, for example with 'bedtools intersect -v'.

There are two ways to recognise DNA sequences:

  standard  At least 95% of the letters are A, C, G, T or N.

  original  About half of the letters or more are A, C, G or T, as in the original script.

Output files:
  <prefix>.fasta        proteins that are kept
  <prefix>.removed.tsv  proteins that are removed, with the reason

Usage:
  filter_te_proteins.py --gff without_tes.gff --proteins proteins.fasta --mode standard --prefix sample
"""

import argparse

TRANSCRIPT_TYPES = {"gene", "transcript", "mRNA"}
SEQKIT_LINE_WIDTH = 60


def read_ids(path):
    """Return the IDs of the genes and transcripts in a GFF file."""
    ids = set()
    with open(path) as handle:
        for line in handle:
            fields = line.rstrip("\n").split("\t")
            if line.startswith("#") or len(fields) < 9 or fields[2] not in TRANSCRIPT_TYPES:
                continue
            for attribute in fields[8].split(";"):
                key, _, value = attribute.strip().partition("=")
                if key == "ID":
                    ids.add(value)
    return ids


def read_fasta(path):
    """Yield (header, sequence) for each sequence in a FASTA file."""
    header, sequence = None, []
    with open(path) as handle:
        for line in handle:
            line = line.rstrip("\n")
            if line.startswith(">"):
                if header is not None:
                    yield header, "".join(sequence)
                header, sequence = line[1:], []
            else:
                sequence.append(line.strip())
    if header is not None:
        yield header, "".join(sequence)


def is_dna_standard(sequence):
    """Return True if nearly all letters are nucleotides."""
    letters = sequence.upper().rstrip("*")
    return bool(letters) and sum(letters.count(base) for base in "ACGTN") >= 0.95 * len(letters)


def is_dna_original(sequence):
    """Return True if about half of the letters or more are A, C, G or T, with the same threshold as the original script."""
    lines = -(-len(sequence) // SEQKIT_LINE_WIDTH)
    return 2 * sum(sequence.count(base) for base in "ATCG") > len(sequence) + lines - 10


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--gff", required=True, help="Annotation without the transcripts that match a TE")
    parser.add_argument("--proteins", required=True, help="Proteins, named by transcript ID")
    parser.add_argument("--mode", choices=["standard", "original"], default="standard", help="See above (default: standard)")
    parser.add_argument("--prefix", required=True, help="Prefix of the output files")
    args = parser.parse_args()

    keep = read_ids(args.gff)
    is_dna = is_dna_standard if args.mode == "standard" else is_dna_original

    with open(f"{args.prefix}.fasta", "w") as fasta, open(f"{args.prefix}.removed.tsv", "w") as removed:
        print("protein", "reason", sep="\t", file=removed)
        for header, sequence in read_fasta(args.proteins):
            name = header.split()[0]
            if name not in keep:
                print(name, "transposable element", sep="\t", file=removed)
            elif is_dna(sequence):
                print(name, "DNA sequence", sep="\t", file=removed)
            else:
                print(f">{header}", file=fasta)
                for i in range(0, len(sequence), SEQKIT_LINE_WIDTH):
                    print(sequence[i : i + SEQKIT_LINE_WIDTH], file=fasta)


if __name__ == "__main__":
    main()
