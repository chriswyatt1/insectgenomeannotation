#!/usr/bin/env python3

# Written by Chris Wyatt (@chriswyatt1) with AI assistance, released under the MIT license.
"""
Draw the workflow figure of chriswyatt1/insectgenomeannotation as an SVG metro map.

Change the stations and lines below when the steps of the pipeline change, then run:
  python3 docs/images/metro_map.py docs/images/metro_map.svg
"""
import sys
from xml.sax.saxutils import escape

out = sys.argv[1]

X0, DX = 100, 118
def c(i):
    return X0 + DX * i

# Lanes
A, R, RALT, N, P, S = 200, 305, 370, 500, 600, 740
MQC = (c(15.8), N)
EGG, GOS = c(12.2), c(13.3)

COL = {
    "assembly": "#2E86C1",
    "repeats": "#8E44AD",
    "rnaseq": "#27AE60",
    "proteins": "#E67E22",
    "supplied": "#B7950B",
    "predicted": "#C0392B",
}
LW = 9

lines = []     # (colour, points, dashed)
stations = []  # (x, y, title, subtitle, where, style)

def line(colour, pts, dashed=False):
    lines.append((COL[colour], pts, dashed))

def st(x, y, title, sub, where="above", style="solid"):
    stations.append((x, y, title, sub, where, style))

# Assembly checks
line("assembly", [(c(0), A), (MQC[0] - (MQC[1] - A), A), MQC])
st(c(0), A, "Assemblies", "FASTA", "above", "input")
st(c(1), A, "SAMtools", "index")
st(c(2), A, "QUAST", "statistics")
st(c(3), A, "BUSCO", "completeness")
st(c(4), A, "FCS-GX", "contamination", "above", "optional")
st(c(5), A, "minimap2", "duplicated regions")

# Repeats, from the indexed assembly to BRAKER3
bend = c(7) - (N - R)
line("repeats", [(c(1), A), (c(1) + (R - A), R), (bend, R), (c(7), N)])
line("repeats", [(c(2), R), (c(2) + (RALT - R), RALT), (c(4) + 40, RALT), (c(4) + 40 + (RALT - R), R)], dashed=True)
st(c(2), R, "SeqKit", "unmask", "above", "optional")
st(c(3), R, "HiTE", "find TEs")
st(c(4), R, "BEDTools", "soft-mask")
st(c(3), RALT, "RepeatModeler", "find repeats", "below", "optional")
st(c(4), RALT, "RepeatMasker", "soft-mask", "below", "optional")

# RNA-seq
line("rnaseq", [(c(0), N), (c(7), N)])
st(c(0), N, "RNA-seq", "FASTQ or SRA", "above", "input-optional")
st(c(1), N, "Entrez Direct", "public runs", "above", "optional")
st(c(2), N, "SRA Toolkit", "download", "above", "optional")
st(c(3), N, "Trimmomatic", "trim")
st(c(4), N, "FastQC", "quality")
st(c(5), N, "HISAT2", "map")

# Proteins of related species
line("proteins", [(c(0), P), (c(7) - (P - N), P), (c(7), N)])
st(c(0), P, "Proteins", "related species", "below", "input")
st(c(5), P, "ProtHint", "protein hints", "below", "optional")

# Predicted genes
line("predicted", [(c(7), N), MQC])
st(c(8), N, "BEDTools", "drop duplicates", "below")
st(c(9), N, "AGAT, BUSCO", "check genes", "below")
st(c(10.5), N, "BLAST+", "Swiss-Prot", "below")
st(c(11.8), N, "InterProScan", "domains, GO terms", "below")
go_from = c(9) + 60
line("predicted", [(go_from, N), (go_from + (S - 12 - N), S - 12), (MQC[0] - (S - 12 - MQC[1]) - 14, S - 12), (MQC[0] - 14, MQC[1] + 10)])

# Supplied annotation
line("supplied", [(c(0), S), (MQC[0] - (S - MQC[1]) + 14, S), (MQC[0] + 6, MQC[1] + 14)])
st(c(0), S, "Annotation", "GFF, optional", "above", "input-optional")
st(c(1), S, "AGAT", "gene models")
st(c(2), S, "BUSCO", "completeness")
st(c(3), S, "BEDTools", "remove TEs")
st(c(4), S, "InterProScan", "domains, GO terms")

W, H = int(MQC[0] + 130), 930

svg = []
svg.append(f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}" font-family="Helvetica, Arial, sans-serif">')
svg.append(f'<rect x="0" y="0" width="{W}" height="{H}" rx="16" fill="#ffffff"/>')
svg.append(f'<text x="{c(0) - 40}" y="62" font-size="30" font-weight="bold" fill="#222">insectgenomeannotation</text>')
svg.append(f'<text x="{c(0) - 40}" y="92" font-size="17" fill="#555">Workflow of the pipeline. Most steps can be turned off with a parameter.</text>')

def path(pts):
    return "M " + " L ".join(f"{x:.1f},{y:.1f}" for x, y in pts)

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
    if where == "above":
        ty, sy = y - 42, y - 24
    else:
        ty, sy = y + 36, y + 54
    svg.append(f'<text x="{x}" y="{ty}" font-size="16" font-weight="bold" text-anchor="middle" fill="#222">{escape(title)}</text>')
    svg.append(f'<text x="{x}" y="{sy}" font-size="14" text-anchor="middle" fill="#555">{escape(sub)}</text>')

# Shared stations of the supplied and predicted lines
for x, title, sub in [(EGG, "eggNOG-mapper", "GO terms"), (GOS, "GO summary", "combine terms")]:
    svg.append(f'<rect x="{x - 13}" y="{S - 12 - 14}" width="26" height="{12 + 28}" rx="13" fill="#fff" stroke="#222" stroke-width="3.5"/>')
    svg.append(f'<text x="{x}" y="{S + 40}" font-size="16" font-weight="bold" text-anchor="middle" fill="#222">{escape(title)}</text>')
    svg.append(f'<text x="{x}" y="{S + 58}" font-size="14" text-anchor="middle" fill="#555">{escape(sub)}</text>')

# BRAKER3, where the repeats, RNA-seq and protein lines meet
bx = c(7)
svg.append(f'<circle cx="{bx}" cy="{N}" r="18" fill="#fff" stroke="#222" stroke-width="4"/>')
svg.append(f'<text x="{bx + 24}" y="{N - 42}" font-size="16" font-weight="bold" fill="#222">BRAKER3</text>')
svg.append(f'<text x="{bx + 24}" y="{N - 24}" font-size="14" fill="#555">predict genes</text>')

# MultiQC
mx, my = MQC
svg.append(f'<circle cx="{mx}" cy="{my}" r="26" fill="#fff" stroke="#222" stroke-width="4.5"/>')
svg.append(f'<text x="{mx + 36}" y="{my - 2}" font-size="16" font-weight="bold" fill="#222">MultiQC</text>')
svg.append(f'<text x="{mx + 36}" y="{my + 16}" font-size="14" fill="#555">report</text>')

# Legend
ly = 842
items = [
    ("assembly", "Assembly checks"),
    ("repeats", "Repeats"),
    ("rnaseq", "RNA-seq"),
    ("proteins", "Proteins"),
    ("predicted", "Predicted genes"),
    ("supplied", "Supplied annotation"),
]
x = c(0) - 40
for key, label in items:
    svg.append(f'<line x1="{x}" y1="{ly}" x2="{x + 44}" y2="{ly}" stroke="{COL[key]}" stroke-width="{LW}" stroke-linecap="round"/>')
    svg.append(f'<text x="{x + 56}" y="{ly + 5}" font-size="15" fill="#222">{label}</text>')
    x += 56 + 9 * len(label) + 40
ly2 = ly + 42
x = c(0) - 40
svg.append(f'<rect x="{x}" y="{ly2 - 11}" width="22" height="22" rx="4" fill="#fff" stroke="#222" stroke-width="3"/>')
svg.append(f'<text x="{x + 32}" y="{ly2 + 5}" font-size="15" fill="#222">Input</text>')
x += 100
svg.append(f'<circle cx="{x + 11}" cy="{ly2}" r="10" fill="#fff" stroke="#222" stroke-width="3"/>')
svg.append(f'<text x="{x + 32}" y="{ly2 + 5}" font-size="15" fill="#222">Step</text>')
x += 100
svg.append(f'<circle cx="{x + 11}" cy="{ly2}" r="10" fill="#fff" stroke="#222" stroke-width="3" stroke-dasharray="4,3"/>')
svg.append(f'<text x="{x + 32}" y="{ly2 + 5}" font-size="15" fill="#222">Optional step, or depends on the parameters</text>')
x += 420
svg.append(f'<line x1="{x}" y1="{ly2}" x2="{x + 44}" y2="{ly2}" stroke="#8E44AD" stroke-width="{LW}" stroke-dasharray="14,9" stroke-linecap="round"/>')
svg.append(f'<text x="{x + 56}" y="{ly2 + 5}" font-size="15" fill="#222">Alternative route</text>')

svg.append("</svg>")
open(out, "w").write("\n".join(svg) + "\n")
