#!/usr/bin/env python3

# Written by Chris Wyatt (@chriswyatt1) with AI assistance, released under the MIT license.
"""
Write a Word document that shows what the pipeline did for each genome.

It is made from the results, and not from the settings, so it shows what really happened. The
numbers come from the tables of the MultiQC report. Steps that didn't run have no table, and are
left out.

Usage:
  run_summary.py --run run.json --data multiqc_data --methods methods_description_mqc.yaml \\
      --versions versions.yml --output run_summary.docx
"""

import argparse
import csv
import json
import os
import re
import textwrap
import zipfile
from html.parser import HTMLParser
from xml.sax.saxutils import escape

GREEN, AMBER, RED, GREY = "2E7D32", "B26A00", "C62828", "666666"

# ---------------------------------------------------------------------------------------------
# Word document
# ---------------------------------------------------------------------------------------------

XML = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
OFFICE = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
PACKAGE = "http://schemas.openxmlformats.org/package/2006"
WORD = "http://schemas.openxmlformats.org/wordprocessingml/2006/main"
CONTENT = "application/vnd.openxmlformats-officedocument.wordprocessingml"
PAGE_WIDTH = 9638  # Width of the text on an A4 page with 2 cm margins, in twentieths of a point


def heading_style(number, size, before):
    return (
        f'<w:style w:type="paragraph" w:styleId="Heading{number}"><w:name w:val="heading {number}"/><w:basedOn w:val="Normal"/>'
        f'<w:next w:val="Normal"/><w:qFormat/><w:pPr><w:keepNext/><w:spacing w:before="{before}" w:after="100"/>'
        f'<w:outlineLvl w:val="{number - 1}"/></w:pPr><w:rPr><w:b/><w:color w:val="1F3A5F"/><w:sz w:val="{size}"/></w:rPr></w:style>'
    )


STYLES = (
    f'{XML}<w:styles xmlns:w="{WORD}"><w:docDefaults><w:rPrDefault><w:rPr><w:rFonts w:ascii="Calibri" w:hAnsi="Calibri" w:cs="Calibri"/>'
    '<w:sz w:val="21"/><w:lang w:val="en-GB"/></w:rPr></w:rPrDefault><w:pPrDefault><w:pPr><w:spacing w:after="120" w:line="264" w:lineRule="auto"/>'
    '</w:pPr></w:pPrDefault></w:docDefaults><w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/><w:qFormat/></w:style>'
    '<w:style w:type="paragraph" w:styleId="Title"><w:name w:val="Title"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/><w:qFormat/>'
    '<w:pPr><w:spacing w:after="60"/></w:pPr><w:rPr><w:b/><w:color w:val="1F3A5F"/><w:sz w:val="44"/></w:rPr></w:style>'
    + heading_style(1, 30, 360)
    + heading_style(2, 25, 280)
    + heading_style(3, 22, 200)
    + '<w:style w:type="character" w:styleId="Hyperlink"><w:name w:val="Hyperlink"/><w:rPr><w:color w:val="0563C1"/><w:u w:val="single"/></w:rPr></w:style>'
    "</w:styles>"
)
NUMBERING = (
    f'{XML}<w:numbering xmlns:w="{WORD}"><w:abstractNum w:abstractNumId="0"><w:multiLevelType w:val="hybridMultilevel"/><w:lvl w:ilvl="0">'
    '<w:start w:val="1"/><w:numFmt w:val="bullet"/><w:lvlText w:val="•"/><w:lvlJc w:val="left"/><w:pPr><w:ind w:left="400" w:hanging="260"/></w:pPr>'
    '</w:lvl></w:abstractNum><w:num w:numId="1"><w:abstractNumId w:val="0"/></w:num></w:numbering>'
)
TYPES = (
    f'{XML}<Types xmlns="{PACKAGE}/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
    f'<Default Extension="xml" ContentType="application/xml"/><Override PartName="/word/document.xml" ContentType="{CONTENT}.document.main+xml"/>'
    f'<Override PartName="/word/styles.xml" ContentType="{CONTENT}.styles+xml"/><Override PartName="/word/numbering.xml" ContentType="{CONTENT}.numbering+xml"/>'
    '<Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/></Types>'
)
RELATIONSHIPS = (
    f'{XML}<Relationships xmlns="{PACKAGE}/relationships"><Relationship Id="rId1" Type="{OFFICE}/officeDocument" Target="word/document.xml"/>'
    f'<Relationship Id="rId2" Type="{PACKAGE}/relationships/metadata/core-properties" Target="docProps/core.xml"/></Relationships>'
)


def clean(text):
    """Escape text for XML, without the control characters that XML doesn't allow."""
    return escape(re.sub(r"[\x00-\x08\x0b\x0c\x0e-\x1f]", "", str(text)))


class Document:
    """A Word document with headings, paragraphs, lists, tables and links."""

    def __init__(self, title, home=None):
        """The home folder is written as '~', as its name is often the name of the user."""
        self.title, self.home, self.body, self.links = title, home, [], []
        self.paragraph(title, "Title")

    def run(self, text, bold=False, italic=False, colour=None, code=False, link=None):
        """Return some text with one format. Word calls this a run."""
        if self.home:
            text = re.sub(rf"{re.escape(self.home)}(?=/|\b)", "~", str(text))
        style = '<w:rStyle w:val="Hyperlink"/>' if link else ""
        style += '<w:rFonts w:ascii="Consolas" w:hAnsi="Consolas" w:cs="Consolas"/>' if code else ""
        style += ("<w:b/>" if bold else "") + ("<w:i/>" if italic else "") + (f'<w:color w:val="{colour}"/>' if colour else "")
        style += '<w:sz w:val="18"/>' if code else ""
        result = f'<w:r><w:rPr>{style}</w:rPr><w:t xml:space="preserve">{clean(text)}</w:t></w:r>'
        if link:
            self.links.append(link)
            result = f'<w:hyperlink r:id="link{len(self.links)}">{result}</w:hyperlink>'
        return result

    def block(self, content, style=None, bullet=False, after=None):
        """Return a paragraph. The content is text, or a list of runs."""
        runs = "".join(content) if isinstance(content, list) else self.run(content)
        layout = f'<w:pStyle w:val="{style}"/>' if style else ""
        layout += '<w:numPr><w:ilvl w:val="0"/><w:numId w:val="1"/></w:numPr>' if bullet else ""
        layout += f'<w:spacing w:after="{after}"/>' if after is not None else ""
        return f"<w:p><w:pPr>{layout}</w:pPr>{runs}</w:p>"

    def paragraph(self, content, style=None, **options):
        self.body.append(self.block(content, style, **options))

    def heading(self, text, level=1):
        self.paragraph(text, f"Heading{level}")

    def bullets(self, items):
        for item in items:
            self.paragraph(item, bullet=True, after=60)

    def table(self, header, rows, widths):
        """Add a table. The widths are parts of the page. A cell is text, or a list of runs."""
        widths = [round(PAGE_WIDTH * width / sum(widths)) for width in widths]
        edges = "".join(f'<w:{edge} w:val="single" w:sz="4" w:space="0" w:color="BFC7D1"/>' for edge in ("top", "left", "bottom", "right", "insideH", "insideV"))
        xml = [
            f'<w:tbl><w:tblPr><w:tblW w:w="{sum(widths)}" w:type="dxa"/><w:tblBorders>{edges}</w:tblBorders><w:tblLayout w:type="fixed"/>'
            '<w:tblCellMar><w:top w:w="50" w:type="dxa"/><w:left w:w="90" w:type="dxa"/><w:bottom w:w="50" w:type="dxa"/><w:right w:w="90" w:type="dxa"/></w:tblCellMar></w:tblPr>'
            f'<w:tblGrid>{"".join(f"""<w:gridCol w:w="{width}"/>""" for width in widths)}</w:tblGrid>'
        ]
        for number, row in enumerate([header, *rows]):
            xml.append(f'<w:tr><w:trPr><w:cantSplit/>{"<w:tblHeader/>" if number == 0 else ""}</w:trPr>')
            for width, cell in zip(widths, row):
                shade = '<w:shd w:val="clear" w:color="auto" w:fill="E6ECF3"/>' if number == 0 else ""
                content = [self.run(cell, bold=True)] if number == 0 else cell
                xml.append(f'<w:tc><w:tcPr><w:tcW w:w="{width}" w:type="dxa"/>{shade}</w:tcPr>{self.block(content, after=0)}</w:tc>')
            xml.append("</w:tr>")
        self.body.append("".join(xml) + "</w:tbl>")
        self.paragraph("", after=60)

    def save(self, path, date):
        page = '<w:sectPr><w:pgSz w:w="11906" w:h="16838"/><w:pgMar w:top="1134" w:right="1134" w:bottom="1134" w:left="1134" w:header="567" w:footer="567" w:gutter="0"/></w:sectPr>'
        links = "".join(
            f'<Relationship Id="link{i}" Type="{OFFICE}/hyperlink" Target="{escape(link, {chr(34): "&quot;"})}" TargetMode="External"/>' for i, link in enumerate(self.links, 1)
        )
        parts = {
            "[Content_Types].xml": TYPES,
            "_rels/.rels": RELATIONSHIPS,
            "word/document.xml": f'{XML}<w:document xmlns:w="{WORD}" xmlns:r="{OFFICE}"><w:body>{"".join(self.body)}{page}</w:body></w:document>',
            "word/styles.xml": STYLES,
            "word/numbering.xml": NUMBERING,
            "word/_rels/document.xml.rels": f'{XML}<Relationships xmlns="{PACKAGE}/relationships"><Relationship Id="rId1" Type="{OFFICE}/styles" Target="styles.xml"/>'
            f'<Relationship Id="rId2" Type="{OFFICE}/numbering" Target="numbering.xml"/>{links}</Relationships>',
            "docProps/core.xml": f'{XML}<cp:coreProperties xmlns:cp="{PACKAGE}/metadata/core-properties" xmlns:dc="http://purl.org/dc/elements/1.1/" '
            'xmlns:dcterms="http://purl.org/dc/terms/" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">'
            f'<dc:title>{clean(self.title)}</dc:title><dcterms:created xsi:type="dcterms:W3CDTF">{clean(date)}</dcterms:created></cp:coreProperties>',
        }
        with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as docx:
            for name, content in parts.items():
                # The same date for every part, so that the same results always make the same file
                docx.writestr(zipfile.ZipInfo(name, (1980, 1, 1, 0, 0, 0)), content, zipfile.ZIP_DEFLATED)


class MethodsReader(HTMLParser):
    """Add the HTML of the methods text to a document."""

    def __init__(self, document):
        super().__init__()
        self.document, self.runs, self.tags, self.link = document, [], [], None

    def finish(self, **options):
        if self.runs:
            self.document.paragraph(self.runs, **options)
        self.runs = []

    def handle_starttag(self, tag, attributes):
        self.tags.append(tag)
        if tag == "a":
            self.link = dict(attributes).get("href")
        elif tag in ("p", "li", "pre", "ul", "div", "h4", "h5"):
            self.finish()

    def handle_endtag(self, tag):
        if tag in self.tags:
            self.tags.reverse()
            self.tags.remove(tag)
            self.tags.reverse()
        if tag == "a":
            self.link = None
        elif tag in ("h4", "h5"):
            self.finish(style="Heading3")
        elif tag == "li":
            self.finish(bullet=True, after=60)
        elif tag in ("p", "pre"):
            self.finish()

    def handle_data(self, data):
        text = data if "pre" in self.tags else re.sub(r"\s+", " ", data)
        if text.strip() or (text and self.runs):
            self.runs.append(self.document.run(text, italic="em" in self.tags, bold="b" in self.tags, code="pre" in self.tags, link=self.link))


# ---------------------------------------------------------------------------------------------
# Results
# ---------------------------------------------------------------------------------------------


class Results:
    """The tables of the MultiQC report. A table is empty if its step didn't run."""

    def __init__(self, folder):
        self.tables = {}
        for name in os.listdir(folder):
            if name.startswith("multiqc_") and name.endswith(".txt"):
                with open(os.path.join(folder, name), newline="", encoding="utf-8") as handle:
                    rows = csv.DictReader(handle, delimiter="\t", quoting=csv.QUOTE_NONE)
                    if rows.fieldnames and rows.fieldnames[0] == "Sample":
                        self.tables[re.sub(r"^multiqc_|(_table|_plot)?\.txt$", "", name)] = {row["Sample"]: row for row in rows}

    def get(self, table, sample):
        return self.tables.get(table, {}).get(sample)


def read_versions(path):
    """Return each tool and its version. The file has the name of a step, and then its tools on lines that start with spaces."""
    found = set()
    with open(path, encoding="utf-8") as handle:
        for line in handle:
            tool, _, version = line.strip().partition(": ")
            if line.startswith(" ") and version:
                found.add((tool, version.strip("'\"")))
    return sorted(found, key=lambda entry: (entry[0].lower(), entry[1]))


def number(value, decimals=0):
    """Write a number with commas. MultiQC writes whole numbers as 12.0."""
    try:
        return f"{float(value):,.{decimals}f}"
    except (TypeError, ValueError):
        return str(value or "")


def count(value, one, many=None):
    return f"{number(value)} {one if float(value) == 1 else many or one + 's'}"


def busco(row):
    share = 100 * float(row["complete"]) / float(row["total"]) if float(row["total"]) else 0
    return (
        f"{share:.1f}% complete ({number(row['complete'])} of the {count(row['total'], 'gene')} of {row['lineage_dataset']}, "
        f"{number(row['complete_duplicated'])} of them duplicated), {number(row['fragmented'])} fragmented and {number(row['missing'])} missing"
    )


def describe_annotation(results, name):
    """Return what is known about an annotation, one sentence for each step that ran."""
    sentences = []
    row = results.get("gene_structure", name)
    if row:
        sentences.append(f"{count(row['genes'], 'gene')}, of which {number(row['coding_genes'])} code for proteins")
        sentences.append(f"{number(row['single_exon_pct'], 1)}% have only one exon, and {number(row['overlapping_genes'])} overlap another gene")
    row = results.get("busco", name)
    if row:
        sentences.append(f"BUSCO: {busco(row)}")
    row = results.get("busco", f"{name}_without_tes")
    if row:
        sentences.append(f"BUSCO without proteins of transposable elements: {busco(row)}")
    return ". ".join(sentences) + "." if sentences else ""


def describe_go(row, interproscan):
    """Return the number of genes with GO terms. They are only split by tool if both ran. 'interproscan' is True if it did."""
    text = f"{number(row['go_genes'])} of {count(row['genes'], 'gene')} have GO terms ({number(row['go_pct'], 1)}%)"
    if not (interproscan and "eggnog_genes" in row):
        return f"{text}, from {'InterProScan' if interproscan else 'eggNOG'}."
    return f"{text}: {number(row['both_genes'])} from both eggNOG and InterProScan, {number(row['eggnog_only_genes'])} only from eggNOG and {number(row['interproscan_only_genes'])} only from InterProScan."


def genome_steps(results, genome, predicted, interproscan):
    """Return the steps that ran for a genome, and what happened in each."""
    name, steps = genome["genome"], []

    row = results.get("quast", name)
    if row:
        steps.append(("Assembly", f"{number(row['Total length'])} bp in {count(row['# contigs'], 'sequence')}. N50: {number(row['N50'])} bp. GC: {number(row['GC (%)'], 1)}%."))
    row = results.get("busco", name)
    if row:
        steps.append(("Completeness of the assembly", f"{busco(row)}."))
    row = results.get("fcsgx_contamination", name)
    if row:
        steps.append(("Contamination", f"{number(row['contaminant_pct'], 2)}% of the assembly ({number(row['contaminant_bp'])} bp). It has not been removed."))
    row = results.get("duplicated_regions", name)
    if row:
        hidden = f"{count(row['regions'], 'region')} hidden, with {number(row['hidden_bp'])} bp ({number(row['hidden_pct'], 2)}% of the assembly)."
        steps.append(("Duplicated regions", hidden if float(row["regions"]) else "None found."))
    row = results.get("repeats_summary", name)
    if row:
        kinds = sorted(((float(value), key) for key, value in row.items() if key not in ("Sample", "Non_Repeat")), reverse=True)
        most = ", ".join(f"{key.replace('_', ' ')} {value:.1f}%" for value, key in kinds[:3] if value > 0)
        steps.append(("Repeats", f"{100 - float(row['Non_Repeat']):.1f}% of the assembly" + (f", mostly {most}." if most else ".")))
    text = describe_annotation(results, f"{name}.supplied")
    if text:
        steps.append(("Supplied annotation", text))

    libraries = [row for row in results.tables.get("rnaseq_libraries", {}).values() if row["genome"] == name]
    if libraries:
        used = [row for row in libraries if row["used"] == "yes"]
        steps.append(("RNA-seq", f"{count(len(libraries), 'library', 'libraries')} mapped, and {number(len(used))} used. {number(sum(float(row['unique_reads']) for row in used))} reads of these map to one place."))
    if predicted:
        steps.append(("Evidence for genes", genome["label"] + (f": {genome['note']}." if genome["note"] else ".")))
        if genome.get("failed_step"):
            steps.append(("Predicted genes", f"FAILED. {genome['failed_step']} stopped with an error, so this genome has no annotation."))
        else:
            steps.append(("Predicted genes", describe_annotation(results, f"{name}.predicted") or "Done."))
    row = results.get("protein_functions", name)
    if row:
        found = [f"{number(row[f'{key}_pct'], 1)}% {text}" for key, text in (("swissprot", "are similar to a protein in Swiss-Prot"), ("interpro", "have a domain or family in InterPro")) if f"{key}_pct" in row]
        steps.append(("Functions of predicted genes", f"Of {count(row['genes'], 'gene')}, {' and '.join(found)}."))
    for kind in ("supplied", "predicted"):
        row = results.get("go_summary", f"{name}.{kind}")
        if row:
            steps.append((f"GO terms of {kind} genes", describe_go(row, interproscan)))
    return steps, libraries


def warnings(genomes, predicted):
    """Return the genomes that need care, as their name, a problem and its colour. The worst come first."""
    found = []
    if predicted:
        for genome in genomes:
            if genome.get("failed_step"):
                found.append((0, genome["genome"], f"has no annotation, because {genome['failed_step']} failed.", RED))
            elif not genome["full"]:
                found.append((1, genome["genome"], f"has less evidence for its genes: {genome['label'].lower().replace('rna-seq', 'RNA-seq')} ({genome['note']}).", AMBER))
    return [entry[1:] for entry in sorted(found, key=lambda entry: entry[:2])]


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--run", required=True, help="Details of the run and its genomes, in JSON format")
    parser.add_argument("--data", required=True, help="Folder with the data of the MultiQC report (multiqc_data)")
    parser.add_argument("--methods", required=True, help="Methods text for the MultiQC report, in YAML format")
    parser.add_argument("--versions", required=True, help="Software versions of each step, in YAML format")
    parser.add_argument("--output", required=True, help="Word document to write (.docx)")
    args = parser.parse_args()

    with open(args.run, encoding="utf-8") as handle:
        run = json.load(handle)
    results = Results(args.data)
    genomes, predicted = run["genomes"], run["genes_predicted"]
    interproscan = not any(entry["option"] == "--skip_interproscan" for entry in run["not_run"])

    doc = Document("What this run did", run["home"])
    doc.paragraph([doc.run(f"{run['pipeline']} {run['version']}, {run['started'][:10]}", colour=GREY)])
    doc.paragraph("This document shows what the pipeline did for each genome. It is made from the results and not from the settings, so a step is only here if it ran.")

    doc.heading("Check these first")
    found = warnings(genomes, predicted)
    if found:
        doc.bullets([[doc.run(name, bold=True, colour=colour), doc.run(f" {problem}")] for name, problem, colour in found])
        doc.paragraph("Genes that are predicted from less evidence are likely to be less complete and less accurate. Differences between these genomes and the others can come from the evidence rather than from the biology.")
    elif predicted:
        doc.paragraph("Every genome was annotated, with the same kind of evidence.")
    else:
        doc.paragraph("No genes were predicted in this run.")
    if run["in_development"]:
        doc.paragraph("The pipeline is in development. Check the results carefully.")

    doc.heading("Overview")
    rows = []
    for genome in genomes:
        name = genome["genome"]
        assembly, proteins, genes = results.get("busco", name), results.get("busco", f"{name}.predicted"), results.get("gene_structure", f"{name}.predicted")
        percent = lambda row: f"{100 * float(row['complete']) / float(row['total']):.1f}%" if row and float(row["total"]) else "–"
        row = [[doc.run(name, bold=True)], percent(assembly)]
        if predicted:
            failed, colour = genome.get("failed_step"), GREEN if genome["full"] else AMBER if genome["libraries"] else RED
            row += [[doc.run("No" if failed else "Yes", bold=True, colour=RED if failed else GREEN)], [doc.run(genome["label"], colour=colour)]]
            row += [number(genes["genes"]) if genes else "–", percent(proteins)]
        rows.append(row)
    header = ["Genome", "Assembly: complete BUSCO genes"] + (["Annotated", "Evidence", "Predicted genes", "Predicted genes: complete BUSCO genes"] if predicted else [])
    doc.table(header, rows, [22, 16, 13, 25, 12, 16] if predicted else [50, 50])

    doc.heading("Each genome")
    for genome in genomes:
        steps, libraries = genome_steps(results, genome, predicted, interproscan)
        doc.heading(genome["genome"], 2)
        if not steps:
            doc.paragraph("No steps with a result ran for this genome.")
            continue
        doc.table(["Step", "What happened"], [[[doc.run(step, bold=True)], [doc.run(text, colour=RED if text.startswith("FAILED") else None)]] for step, text in steps], [27, 73])
        if libraries:
            doc.paragraph("RNA-seq libraries:", after=60)
            doc.table(
                ["Library", "Mapped reads", "Map to one place", "Enough reads", "Used"],
                [[row["Sample"], number(row["mapped_reads"]), number(row["unique_reads"]), row["enough_reads"], row["used"]] for row in libraries],
                [40, 18, 18, 13, 11],
            )

    if run["not_run"]:
        doc.heading("Steps that were turned off")
        doc.bullets([[doc.run(entry["step"]), doc.run(f" ({entry['option']})", colour=GREY)] for entry in run["not_run"]])

    doc.heading("Methods text")
    with open(args.methods, encoding="utf-8") as handle:
        reader = MethodsReader(doc)
        reader.feed(textwrap.dedent(handle.read().split("\ndata: |\n", 1)[1]))
        reader.finish()

    doc.heading("How to repeat this run")
    details = [("Pipeline", f"{run['pipeline']} {run['version']}"), ("Commit", run["commit"]), ("Nextflow", run["nextflow"]), ("Profile", run["profile"]), ("Containers", run["containers"]), ("Started", run["started"].replace("T", " ")[:16] + " UTC")]
    doc.table(["Detail", "Value"], [[[doc.run(key, bold=True)], value] for key, value in details if value], [27, 73])
    doc.paragraph("Command:", after=60)
    doc.paragraph([doc.run(run["command"], code=True)])
    if run["parameters"]:
        doc.heading("Parameters that were changed from their defaults", 3)
        doc.table(["Parameter", "Value"], [[[doc.run(key, code=True)], [doc.run(value, code=True)]] for key, value in run["parameters"].items()], [35, 65])

    versions = read_versions(args.versions)
    if versions:
        doc.heading("Software", 3)
        doc.table(["Software", "Version"], [list(entry) for entry in versions], [60, 40])

    doc.save(args.output, run["started"])


if __name__ == "__main__":
    main()
