#!/usr/bin/env python3

# Written by Chris Wyatt (@chriswyatt1) with AI assistance, released under the MIT license.
"""
Draw the workflow figure of chriswyatt1/insectgenomeannotation as an SVG metro map.

Change the stations, lines and databases below when the steps of the pipeline change, then run:
  python3 docs/images/metro_map.py docs/images/metro_map.svg
"""

import sys
from xml.sax.saxutils import escape

out = sys.argv[1]

X0, DX = 100, 118


def c(i):
    """Position of a column."""
    return X0 + DX * i


# Height of each line
A, R, RALT, N, P, S = 200, 375, 440, 590, 725, 870
MQC = (c(16.4), N)
EGG, GOS = c(12.3), c(13.4)

COL = {
    "assembly": "#2E86C1",
    "repeats": "#8E44AD",
    "rnaseq": "#27AE60",
    "proteins": "#E67E22",
    "supplied": "#B7950B",
    "predicted": "#C0392B",
    "report": "#7F8C8D",
}
LW = 9
# Databases that the user gives are dark, and those that the pipeline downloads are light
DB_DARK, DB_LIGHT, DB_EDGE = "#0B6E6E", "#BFE3E0", "#0B4F4F"

lines = []  # (colour, points, dashed)
stations = []  # (x, y, title, subtitle, where, style)
databases = []  # (x, y, name, size, given, where the text is, stations that use it)


def line(colour, pts, dashed=False):
    lines.append((COL[colour], pts, dashed))


def st(x, y, title, sub, where="above", style="solid"):
    stations.append((x, y, title, sub, where, style))


def db(x, y, name, size, given, where, *used_by):
    databases.append((x, y, name, size, given, where, used_by))


# Assembly checks
line("assembly", [(c(0), A), (MQC[0] - (MQC[1] - A), A), MQC])
st(c(0), A, "Assemblies", "FASTA", "above", "input")
st(c(1), A, "SAMtools", "index")
st(c(2), A, "QUAST", "statistics")
st(c(3), A, "BUSCO", "completeness")
st(c(4), A, "FCS-GX", "contamination", "above", "optional")
st(c(5), A, "minimap2", "duplicated regions")
db(c(3), A + 52, "BUSCO lineage", "280 MB", False, "below", (c(3), A))
db(c(4), A + 52, "FCS-GX", "500 GB", True, "below", (c(4), A))

# Repeats, from the indexed assembly to BRAKER3
bend = c(7) - (N - R)
line("repeats", [(c(1), A), (c(1) + (R - A), R), (bend, R), (c(7), N)])
line("repeats", [(c(3), R), (c(3) + (RALT - R), RALT), (bend + (RALT - R) - 4, RALT)], dashed=True)
st(c(3), R, "SeqKit", "unmask", "above", "optional")
st(c(4), R, "HiTE", "find TEs")
st(c(5), R, "BEDTools", "soft-mask")
st(c(4), RALT, "RepeatModeler", "find repeats", "below", "optional")
st(c(5), RALT, "RepeatMasker", "soft-mask", "below", "optional")
db(c(5) + 86, RALT + 40, "Known repeats", "optional", True, "below", (c(5), RALT))

# RNA-seq
line("rnaseq", [(c(0), N), (c(7), N)])
st(c(0), N, "RNA-seq", "FASTQ or SRA", "above", "input-optional")
st(c(1), N, "Entrez Direct", "public runs", "above", "optional")
st(c(2), N, "SRA Toolkit", "download", "above", "optional")
st(c(3), N, "Trimmomatic", "trim")
st(c(4), N, "FastQC", "quality")
st(c(5), N, "HISAT2", "map, choose libraries")
db(c(1.5), N + 52, "NCBI SRA", "up to 38 runs", False, "below", (c(1), N), (c(2), N))

# Proteins of related species
line("proteins", [(c(0), P), (c(7) - (P - N), P), (c(7), N)])
st(c(5), P, "ProtHint", "if there is no RNA-seq", "below", "optional")
db(c(0), P, "Proteins", "such as OrthoDB, 4.7 GB", True, "below")

# Predicted genes
line("predicted", [(c(7), N), MQC])
st(c(8.3), N, "BEDTools", "drop duplicates", "below")
st(c(9.5), N, "AGAT, BUSCO", "check genes", "below")
st(c(11), N, "BLAST+", "similar proteins", "below")
st(c(12.4), N, "InterProScan", "domains, GO terms", "below")
go_from = c(9.5) + 46
line(
    "predicted",
    [(go_from, N), (go_from + (S - 12 - N), S - 12), (MQC[0] - (S - 12 - MQC[1]) - 14, S - 12), (MQC[0] - 14, MQC[1] + 10)],
)
db(c(7) + 14, N + 92, "BUSCO lineage", "280 MB", False, "right", (c(7), N))
db(c(9.5), N - 52, "BUSCO lineage", "280 MB", False, "above", (c(9.5), N))
db(c(11), N - 52, "Swiss-Prot", "90 MB", False, "above", (c(11), N))
db(c(12.4), N - 52, "InterPro", "52 GB", True, "above", (c(12.4), N))

# Supplied annotation
line("supplied", [(c(0), S), (MQC[0] - (S - MQC[1]) + 14, S), (MQC[0] + 6, MQC[1] + 14)])
st(c(0), S, "Annotation", "GFF, optional", "above", "input-optional")
st(c(1), S, "AGAT", "gene models")
st(c(2), S, "BUSCO", "completeness")
st(c(3), S, "BEDTools", "remove TEs")
st(c(4), S, "InterProScan", "domains, GO terms")
db(c(2), S + 52, "BUSCO lineage", "280 MB", False, "below", (c(2), S))
db(c(4), S + 52, "InterPro", "52 GB", True, "below", (c(4), S))
db(EGG, S - 78, "eggNOG", "48 GB", True, "above", (EGG, S - 12))
db(GOS, S - 78, "Gene Ontology", "30 MB", False, "above", (GOS, S - 12))

# Report
WORD = MQC[0] + 130
line("report", [MQC, (WORD, N)])
st(WORD, N, "Run summary", "Word document", "above")

W, H = int(WORD + 90), 1115

svg = []
svg.append(f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}" font-family="Helvetica, Arial, sans-serif">')
svg.append(f'<rect x="0" y="0" width="{W}" height="{H}" rx="16" fill="#ffffff"/>')


def text(x, y, content, size=14, bold=False, colour="#555", anchor="middle"):
    weight = ' font-weight="bold"' if bold else ""
    svg.append(f'<text x="{x:.0f}" y="{y:.0f}" font-size="{size}"{weight} text-anchor="{anchor}" fill="{colour}">{escape(content)}</text>')


def label(x, y, title, sub, anchor="middle"):
    """Name of a station, with what it does below."""
    text(x, y, title, 16, True, "#222", anchor)
    text(x, y + 18, sub, anchor=anchor)


def cylinder(x, y, given, width=30, height=28):
    """Symbol of a database, around its centre."""
    fill, r, top, bottom = DB_DARK if given else DB_LIGHT, width / 2, y - height / 2 + 5, y + height / 2 - 5
    svg.append(
        f'<path d="M {x - r},{top} V {bottom} A {r},5 0 0 0 {x + r},{bottom} V {top}" fill="{fill}" stroke="{DB_EDGE}" stroke-width="2"/>'
        f'<ellipse cx="{x}" cy="{top}" rx="{r}" ry="5" fill="{"#3F9B98" if given else "#E9F6F5"}" stroke="{DB_EDGE}" stroke-width="2"/>'
    )


def path(pts):
    return "M " + " L ".join(f"{x:.1f},{y:.1f}" for x, y in pts)


text(c(0) - 40, 62, "insectgenomeannotation", 30, True, "#222", "start")
text(c(0) - 40, 92, "Workflow of the pipeline. Most steps can be turned off with a parameter.", 17, anchor="start")

for x, y, _name, _size, _given, _where, used_by in databases:
    for to_x, to_y in used_by:
        svg.append(f'<path d="{path([(x, y), (to_x, to_y)])}" fill="none" stroke="{DB_EDGE}" stroke-width="2.5" stroke-dasharray="2,5" stroke-linecap="round"/>')

for colour, pts, dashed in lines:
    dash = ' stroke-dasharray="14,9"' if dashed else ""
    svg.append(f'<path d="{path(pts)}" fill="none" stroke="{colour}" stroke-width="{LW}" stroke-linejoin="round" stroke-linecap="round"{dash}/>')


def station(x, y, style):
    if style.startswith("input"):
        dash = ' stroke-dasharray="5,3"' if style == "input-optional" else ""
        return f'<rect x="{x - 13}" y="{y - 13}" width="26" height="26" rx="5" fill="#fff" stroke="#222" stroke-width="3.5"{dash}/>'
    dash = ' stroke-dasharray="4,3"' if style == "optional" else ""
    return f'<circle cx="{x}" cy="{y}" r="11" fill="#fff" stroke="#222" stroke-width="3.5"{dash}/>'


for x, y, title, sub, where, style in stations:
    svg.append(station(x, y, style))
    label(x, y - 42 if where == "above" else y + 36, title, sub)

# Shared stations of the supplied and predicted lines
for x, title, sub in [(EGG, "eggNOG-mapper", "GO terms"), (GOS, "GO summary", "combine terms")]:
    svg.append(f'<rect x="{x - 13}" y="{S - 12 - 14}" width="26" height="{12 + 28}" rx="13" fill="#fff" stroke="#222" stroke-width="3.5"/>')
    label(x, S + 40, title, sub)

# BRAKER3, where the repeats, RNA-seq and protein lines meet
svg.append(f'<circle cx="{c(7)}" cy="{N}" r="18" fill="#fff" stroke="#222" stroke-width="4"/>')
label(c(7) + 24, N - 42, "BRAKER3", "predict genes", "start")

# MultiQC
svg.append(f'<circle cx="{MQC[0]}" cy="{MQC[1]}" r="26" fill="#fff" stroke="#222" stroke-width="4.5"/>')
label(MQC[0] + 4, N - 60, "MultiQC", "report")

for x, y, name, size, given, where, _used_by in databases:
    cylinder(x, y, given)
    text_y = {"above": y - 38, "below": y + 33, "right": y - 2}[where]
    text_x, anchor = (x + 24, "start") if where == "right" else (x, "middle")
    text(text_x, text_y, name, 14, True, DB_EDGE, anchor)
    text(text_x, text_y + 16, size, 13, anchor=anchor)

# Legend
ly = 1020
x = c(0) - 40
for key, name in [
    ("assembly", "Assembly checks"),
    ("repeats", "Repeats"),
    ("rnaseq", "RNA-seq"),
    ("proteins", "Proteins"),
    ("predicted", "Predicted genes"),
    ("supplied", "Supplied annotation"),
    ("report", "Reports"),
]:
    svg.append(f'<line x1="{x}" y1="{ly}" x2="{x + 44}" y2="{ly}" stroke="{COL[key]}" stroke-width="{LW}" stroke-linecap="round"/>')
    text(x + 56, ly + 5, name, 15, colour="#222", anchor="start")
    x += 56 + 9 * len(name) + 40

ly += 46
x = c(0) - 40
svg.append(f'<rect x="{x}" y="{ly - 11}" width="22" height="22" rx="4" fill="#fff" stroke="#222" stroke-width="3"/>')
text(x + 32, ly + 5, "Input", 15, colour="#222", anchor="start")
x += 100
svg.append(f'<circle cx="{x + 11}" cy="{ly}" r="10" fill="#fff" stroke="#222" stroke-width="3"/>')
text(x + 32, ly + 5, "Step", 15, colour="#222", anchor="start")
x += 100
svg.append(f'<circle cx="{x + 11}" cy="{ly}" r="10" fill="#fff" stroke="#222" stroke-width="3" stroke-dasharray="4,3"/>')
text(x + 32, ly + 5, "Optional step, or depends on the parameters", 15, colour="#222", anchor="start")
x += 360
svg.append(f'<line x1="{x}" y1="{ly}" x2="{x + 44}" y2="{ly}" stroke="{COL["repeats"]}" stroke-width="{LW}" stroke-dasharray="14,9" stroke-linecap="round"/>')
text(x + 56, ly + 5, "Alternative route", 15, colour="#222", anchor="start")
x += 210
cylinder(x + 15, ly, True)
text(x + 40, ly + 5, "Database that you give", 15, colour="#222", anchor="start")
x += 230
cylinder(x + 15, ly, False)
text(x + 40, ly + 5, "Database that is downloaded if you don't give it", 15, colour="#222", anchor="start")

svg.append("</svg>")
with open(out, "w") as handle:
    handle.write("\n".join(svg) + "\n")
