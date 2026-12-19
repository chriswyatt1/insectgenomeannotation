#!/usr/bin/env python3

# Written by Chris Wyatt (@chriswyatt1) with AI assistance, released under the MIT license.
"""
Give the sequences of a genome short names, and put the original names back in the results.

Some tools change or refuse sequence names that are long, or have characters such as '|' or ':'.

  shorten  If any name could cause problems, call the sequences seq1, seq2 and so on. If not,
           they keep their names. Writes the FASTA file, and a table with the columns 'short',
           'original' and 'description', which is the rest of the FASTA header.

  restore  Put the original names back in GFF, GTF, FASTA and RepeatMasker .out files. Stops if
           a file has a name that is not in the table, as it would not match the genome.

Usage:
  sequence_names.py shorten --fasta genome.fasta --outdir short --names names.tsv
  sequence_names.py restore --names names.tsv --outdir restored braker.gtf braker.gff3
"""

import argparse
import os
import re
import sys
from collections import Counter

# RepeatMasker allows up to 50 characters
SAFE_NAME = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]{0,49}")
FASTA = (".fa", ".fasta", ".fna", ".masked")
# The sequence name is the fifth column of a RepeatMasker .out file, after four numbers
REPEATMASKER_ROW = re.compile(r"(\s*\d+\s+[\d.]+\s+[\d.]+\s+[\d.]+\s+)(\S+)(.*)", re.DOTALL)


def output_path(path, outdir):
    """Return the path of a file with the same name in another folder. Never write over the input file."""
    os.makedirs(outdir, exist_ok=True)
    output = os.path.join(outdir, os.path.basename(path))
    if os.path.exists(output) and os.path.samefile(path, output):
        sys.exit(f"ERROR: {path} is already in {outdir}. Choose another folder for the new file")
    return output


def read_headers(path):
    """Return the name and description of each sequence."""
    headers = []
    with open(path) as handle:
        for line in handle:
            if line.startswith(">"):
                name, _, description = line[1:].strip().partition(" ")
                name, _, more = name.partition("\t")
                headers.append((name, " ".join(f"{more} {description}".split())))
    names = Counter(name for name, _ in headers)
    if "" in names:
        sys.exit(f"ERROR: {os.path.basename(path)} has a sequence without a name")
    repeated = [name for name, count in names.items() if count > 1]
    if repeated:
        sys.exit(
            f"ERROR: {os.path.basename(path)} has {len(repeated)} names that are used for more than one sequence. "
            f"The name is the part of the header before the first space: {', '.join(repeated[:5])}"
        )
    return headers


def shorten(args):
    headers = read_headers(args.fasta)
    rename = not all(SAFE_NAME.fullmatch(name) for name, _ in headers)
    short = [f"seq{i}" if rename else name for i, (name, _) in enumerate(headers, 1)]

    with open(args.names, "w") as table:
        print("short", "original", "description", sep="\t", file=table)
        for new, (name, description) in zip(short, headers):
            print(new, name, description, sep="\t", file=table)

    new_names = iter(short)
    with open(args.fasta) as fasta, open(output_path(args.fasta, args.outdir), "w") as output:
        for line in fasta:
            output.write(f">{next(new_names)}\n" if rename and line.startswith(">") else line)


def restore_line(line, kind, original, headers):
    """Return the line with the original name. 'original' raises a KeyError for names it doesn't have."""
    if kind == "fasta":
        if line.startswith(">"):
            return f">{headers[original[line[1:].split()[0]]]}\n"
    elif kind == "repeatmasker":
        row = REPEATMASKER_ROW.fullmatch(line)
        if row:
            return f"{row[1]}{original[row[2]]}{row[3]}"
    elif line.startswith("##sequence-region"):
        pragma, name, *positions = line.split()
        return " ".join([pragma, original[name], *positions]) + "\n"
    elif line.strip() and not line.startswith("#"):
        name, tab, rest = line.partition("\t")
        return f"{original[name]}{tab}{rest}"
    return line


def restore(args):
    original, headers = {}, {}
    with open(args.names) as table:
        next(table)
        for line in table:
            new, name, *description = line.rstrip("\n").split("\t")
            original[new] = name
            headers[name] = " ".join([name, *description]).rstrip()

    for path in args.files:
        kind = "fasta" if path.endswith(FASTA) else "repeatmasker" if path.endswith(".out") else "gff"
        unknown = set()
        with open(path) as handle, open(output_path(path, args.outdir), "w") as output:
            for line in handle:
                try:
                    output.write(restore_line(line, kind, original, headers))
                except KeyError as error:
                    unknown.add(error.args[0])
        if unknown:
            sys.exit(
                f"ERROR: {os.path.basename(path)} has {len(unknown)} sequence names that are not in the genome, "
                f"so its results would not match it: {', '.join(sorted(unknown)[:5])}"
            )


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)

    command = commands.add_parser("shorten", help="Give sequences short names, if any could cause problems")
    command.add_argument("--fasta", required=True, help="Genome, in FASTA format")
    command.add_argument("--outdir", required=True, help="Folder for the new FASTA file, which keeps its name")
    command.add_argument("--names", required=True, help="Table of short and original names to write")
    command.set_defaults(run=shorten)

    command = commands.add_parser("restore", help="Put the original names back")
    command.add_argument("--names", required=True, help="Table made by 'shorten'")
    command.add_argument("--outdir", required=True, help="Folder for the new files, which keep their names")
    command.add_argument("files", nargs="+", help="GFF, GTF, FASTA or RepeatMasker .out files")
    command.set_defaults(run=restore)

    args = parser.parse_args()
    args.run(args)


if __name__ == "__main__":
    main()
