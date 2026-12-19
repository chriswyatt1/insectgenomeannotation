# chriswyatt1/insectgenomeannotation: Output

## Introduction

This document describes the output produced by the pipeline. Most of the plots are taken from the MultiQC report, which summarises results at the end of the pipeline.

The directories listed below will be created in the results directory after the pipeline has finished. All paths are relative to the top-level results directory.

## Pipeline overview

The pipeline is built using [Nextflow](https://www.nextflow.io/) and processes data using the following steps:

- [Genome files](#genome-files) - Index and sequence lengths of each assembly
- [QUAST](#quast) - Assembly statistics
- [BUSCO](#busco) - Completeness of assemblies and annotations
- [AGAT](#agat) - Checks on the annotations supplied in the samplesheet
- [FCS-GX](#fcs-gx) - Contamination in the assemblies
- [Duplicated regions](#duplicated-regions) - Long regions that are present twice in an assembly
- [Repeats](#repeats) - Transposable elements and other repeats, and masked assemblies
- [RNA-seq](#rna-seq) - RNA-seq libraries used for each genome, and their quality
- [Gene prediction](#gene-prediction) - Genes predicted by BRAKER3
- [Final annotation](#final-annotation) - The annotation to use, and checks on it
- [Protein functions](#protein-functions) - Similar proteins, domains and GO terms
- [GO terms](#go-terms) - GO terms from eggNOG, for supplied and predicted genes
- [Run summary](#run-summary) - Word document that shows what happened to each genome
- [MultiQC](#multiqc) - Aggregate report describing results and QC from the whole pipeline
- [Pipeline information](#pipeline-information) - Report metrics generated during the workflow execution

### Genome files

<details markdown="1">
<summary>Output files</summary>

- `genome/`
  - `*.fai`: SAMtools index of the uncompressed assembly.
  - `*.sizes`: Name and length of each sequence in the assembly.

</details>

[SAMtools](http://www.htslib.org/) indexes each assembly after it has been uncompressed.

### QUAST

<details markdown="1">
<summary>Output files</summary>

- `quast/`
  - `<sample>/report.html`: Interactive report.
  - `<sample>/report.tsv`: The same statistics as a table. `<sample>.tsv` is a link to this file.

</details>

[QUAST](https://quast.sourceforge.net/) reports the size, N50, GC content and number of sequences of each assembly. It is run with `--large`, so it only counts sequences of at least 3,000 bp in most statistics.

Turn this off with `--skip_quast`.

### BUSCO

<details markdown="1">
<summary>Output files</summary>

- `busco/genome/`: Results for each assembly.
- `busco/genome_without_duplicates/`: Results for each assembly after hiding one copy of its [duplicated regions](#duplicated-regions). Only for assemblies that have them.
- `busco/proteins/`: Results for each annotation supplied in the samplesheet.
- `busco/predicted_proteins/`: Results for each [final annotation](#final-annotation).
- `busco/proteins_without_tes/`: The same, after removing [proteins that come from transposable elements](#repeats).
  - `short_summary.*.txt` and `short_summary.*.json`: Number of complete, fragmented and missing genes.
  - `<sample>-<lineage>-busco/*/run_*/full_table.tsv`: Result for each gene.
  - `<sample>-<lineage>-busco/*/run_*/busco_sequences.tar.gz`: Sequences of the genes that were found.

</details>

[BUSCO](https://busco.ezlab.org/) looks for genes that are expected to be present once in almost every species of the chosen lineage. Many missing genes mean that the assembly or annotation is incomplete. Many duplicated genes in an assembly can mean that it contains two copies of some regions.

Assemblies are searched with MetaEuk. For annotations, only the longest transcript of each gene is used, so that alternative transcripts don't count as duplicated genes.

Choose the lineage with `--busco_lineage`, and turn BUSCO off with `--skip_busco`.

### AGAT

<details markdown="1">
<summary>Output files</summary>

- `input_annotation/`
  - `*.stats.txt`: Number and length of genes, transcripts, exons and other features.
  - `*.longest.gff`: The annotation with only the longest transcript of each gene.
  - `*.proteins.fasta`: Protein sequences of those transcripts.
  - `*.proteins_without_tes.fasta`: The same, without proteins that come from [transposable elements](#repeats).
  - `*.proteins_without_tes.removed.tsv`: Proteins that were removed, with the reason.

</details>

[AGAT](https://github.com/NBISweden/AGAT) describes each annotation that is supplied in the samplesheet. This lets you compare it with the annotation made by the pipeline.

Turn this off with `--skip_input_gff_qc`.

### FCS-GX

<details markdown="1">
<summary>Output files</summary>

- `contamination/`
  - `fcsgx_contamination.tsv`: Percentage of each assembly that is contamination.
  - `*.fcs_gx_report.txt`: Sequences and regions that FCS-GX recommends removing, with the likely source.
  - `*.taxonomy.rpt`: Closest organisms for every sequence.
  - `*.summary.txt`: Summary of the run.

</details>

[FCS-GX](https://github.com/ncbi/fcs) finds sequences that come from other organisms, such as bacteria, by comparing the assembly with a large database of genomes. The pipeline only reports them. It doesn't remove anything from the assembly.

This step only runs if you set `--fcsgx_db`.

### Duplicated regions

<details markdown="1">
<summary>Output files</summary>

- `duplicated_regions/`
  - `*.duplicated_regions.tsv`: Each duplicated region, with the copy that is kept.
  - `*.duplicated_regions.bed`: The copies that are not kept. This file is empty if there are none.
  - `duplicated_regions_summary.tsv`: For each assembly, the number and total length of the copies that are not kept, and their percentage of the assembly.

</details>

Some assemblies contain two copies of a region that is only present once in the genome, often because the two parental chromosomes were assembled separately. The pipeline finds these by aligning each assembly with itself using [minimap2](https://github.com/lh3/minimap2), and keeps the copy on the longer sequence. Real gene duplications are usually much shorter than these regions.

The pipeline doesn't change your assembly. To show the effect of the duplicates, it runs BUSCO again with the extra copies hidden. This should give fewer duplicated genes, and no more missing ones.

Only regions longer than `--duplicate_min_length` are reported (300,000 bp by default). Turn this step off with `--skip_duplicates`.

### Repeats

<details markdown="1">
<summary>Output files</summary>

- `repeats/`
  - `*.softmasked.fa`: Assembly with transposable elements in lower case. This is used for gene prediction.
  - `*.transposable_elements.gff`: Position of each transposable element.
  - `*.gff`: Position of every repeat that was found.
  - `*.tbl`: Summary of the repeats in each assembly.
  - `repeats_summary.tsv`: Percentage of each assembly in each type of repeat.
  - `*.library.fa` or `*.repeatmodeler.fa`: Repeats that were found in the assembly, as a library for RepeatMasker. Not made with `--te_tool repeatmasker`.

</details>

Transposable elements contain genes of their own, so they are masked before gene prediction. `--te_tool` chooses how to find them:

| `--te_tool`      | How it finds repeats                                                                                                   | What is masked                                                                |
| ---------------- | ---------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------- |
| `hite` (default) | [HiTE](https://github.com/CSU-KangHu/HiTE) looks for new repeats.                                                      | Transposable elements over 1,000 bp. Change this with `--te_mask_min_length`. |
| `repeatmodeler`  | [RepeatModeler](https://www.repeatmasker.org/RepeatModeler/) looks for new repeats, and RepeatMasker finds every copy. | Every repeat, except simple repeats and low complexity regions.               |
| `repeatmasker`   | [RepeatMasker](https://www.repeatmasker.org/) only looks for the repeats in `--te_library`.                            | Every repeat, except simple repeats and low complexity regions.               |

If the samplesheet has an annotation for an assembly, the pipeline also removes proteins that come from transposable elements. A protein is removed if its transcript and a transposable element cover at least 85% of each other, on the same strand. BUSCO then checks that no conserved genes were lost. Turn this off with `--skip_te_proteins`.

Turn the whole step off with `--skip_repeats`.

### RNA-seq

<details markdown="1">
<summary>Output files</summary>

- `rnaseq/`
  - `*.public_runs.tsv`: Public RNA-seq runs chosen for each genome, best first. `role` is `annotation` for the first choices, or `reserve`, and `round` is the round of reserve runs (0 for the first choices).
  - `rnaseq_libraries.tsv`: Number of mapped reads of each library, how many of them map to one place only, whether that is enough, and whether the library is used.
  - `fastqc/`: Quality of the trimmed reads.
  - `hisat2/`: Alignment summaries. The alignments themselves are not saved, as they are very large.

</details>

Reads are trimmed with [Trimmomatic](http://www.usadellab.org/cms/?page=trimmomatic), checked with [FastQC](https://www.bioinformatics.babraham.ac.uk/projects/fastqc/) and mapped with [HISAT2](https://daehwankimlab.github.io/hisat2/). See the [usage documentation](usage.md#rna-seq-reads) for how libraries are chosen.

### Gene prediction

<details markdown="1">
<summary>Output files</summary>

- `gene_prediction/evidence.tsv`: [The evidence for each genome](usage.md#genomes-with-less-evidence), why some have less, and whether the genome was annotated.
- `gene_prediction/<sample>/`
  - `braker.gff3` and `braker.gtf`: Predicted genes.
  - `braker.aa`: Proteins of the predicted genes.
  - `braker.codingseq`: Coding sequences of the predicted genes.
  - `hintsfile.gff`: Evidence from RNA-seq reads and proteins.
  - `braker.log`: Log of the run.
  - `what-to-cite.txt`: Papers to cite for the tools that BRAKER3 used.

</details>

[BRAKER3](https://github.com/Gaius-Augustus/BRAKER) predicts protein-coding genes. These are the direct results of BRAKER3. Use the [final annotation](#final-annotation) instead for most purposes. If the genome has [unusual sequence names](usage.md#sequence-names), `braker.log` has the short names that were used while BRAKER3 ran, and the other files have the original names.

### Final annotation

<details markdown="1">
<summary>Output files</summary>

- `annotation/`
  - `*.annotation.gff`: **The final annotation.**
  - `*.annotation.functions.gff`: The final annotation with the [functions of the proteins](#protein-functions).
  - `*.predicted_proteins.fasta`: Protein of the longest transcript of each gene.
  - `*.longest.gff`: The annotation with only the longest transcript of each gene.
  - `*.stats.txt`: Number and length of genes, transcripts, exons and other features.
  - `*.removed_genes.txt`: Genes that were removed because they are in a duplicated region. Only made for assemblies with [duplicated regions](#duplicated-regions).

</details>

If an assembly has [duplicated regions](#duplicated-regions), genes that are at least 90% inside the extra copy are removed, so that they are not counted twice.

The final annotation gets the same checks as annotations that you supply: statistics from [AGAT](#agat), completeness from [BUSCO](#busco), and the number of single-exon and overlapping genes. The report shows them side by side. Turn these checks off with `--skip_annotation_qc`.

### Protein functions

<details markdown="1">
<summary>Output files</summary>

- `protein_functions/`
  - `*.proteins.fasta`: Protein of every transcript in the final annotation.
  - `*.swissprot.tsv`: Similar proteins in Swiss-Prot, as a [table from BLAST](https://www.ncbi.nlm.nih.gov/books/NBK279684/) without column names.
  - `*.interproscan.tsv`: Domains, families and GO terms, as a [table from InterProScan](https://interproscan-docs.readthedocs.io/en/latest/OutputFormats.html) without column names.
- `annotation/`
  - `*.annotation.functions.gff`: The final annotation with these functions.

</details>

Each transcript in the GFF file gets the gene name (`Name`), description (`product`) and accession (`uniprot_id`) of the best match in Swiss-Prot. Domains and families are in `Dbxref`, and GO terms in `Ontology_term`. Transcripts without a match in Swiss-Prot are called `hypothetical protein`.

A similar protein often has a similar function, but not always. Treat these as predictions, especially for matches with a low identity. The species of the best match is in `os`.

The report shows how many genes have a match. Turn this off with `--skip_swissprot` and `--skip_interproscan`.

### GO terms

<details markdown="1">
<summary>Output files</summary>

- `go_terms/`
  - `*.gene_go_terms.tsv`: **GO terms of each gene, and whether they come from eggNOG, InterProScan or both.**
  - `go_terms.tsv`: Number of genes that have each GO term, for every annotation.
  - `*.emapper.annotations`: GO terms and other functions of each protein, as a [table from eggNOG-mapper](https://github.com/eggnogdb/eggnog-mapper/wiki/eggNOG-mapper-v2.1.5-to-v2.1.13#output-files).
  - `*.emapper.seed_orthologs`: The closest match of each protein in eggNOG.
- `protein_functions/`
  - `*.supplied.interproscan.tsv`: Results of InterProScan for supplied annotations.

</details>

[eggNOG-mapper](https://github.com/eggnogdb/eggnog-mapper) finds GO terms from the orthologs of each protein, and [InterProScan](https://www.ebi.ac.uk/interpro/) from its domains and families. File names have `supplied` for annotations from the samplesheet, and `predicted` for those made by the pipeline.

`*.gene_go_terms.tsv` has one line for each gene, with these columns:

| Column              | Description                                                                                               |
| ------------------- | --------------------------------------------------------------------------------------------------------- |
| `gene`              | ID of the gene.                                                                                           |
| `protein`           | Protein that was searched, from the longest transcript of the gene.                                       |
| `source`            | Where the GO terms of the gene come from: `both`, `eggNOG`, `InterProScan`, or `none` if it has no terms. |
| `both`              | GO terms that both tools found.                                                                           |
| `eggnog_only`       | GO terms that only eggNOG-mapper found.                                                                   |
| `interproscan_only` | GO terms that only InterProScan found.                                                                    |

This file has the most specific terms that each tool found. If one tool finds a general term, such as _nucleic acid binding_, and the other a more specific one below it, such as _RNA binding_, then the general term is in `both`, and the specific one is only from the second tool.

`go_terms.tsv` has these columns:

| Column                    | Description                                                                                              |
| ------------------------- | -------------------------------------------------------------------------------------------------------- |
| `annotation`              | Name of the sample, followed by `supplied` or `predicted`.                                               |
| `go_id`                   | GO term. Old IDs of terms that were merged are replaced by the current ID.                               |
| `name`                    | Name of the term in the Gene Ontology. Empty if the term isn't there any more.                           |
| `namespace`               | `biological_process`, `molecular_function` or `cellular_component`.                                      |
| `genes`                   | Number of genes that have this term. Each gene counts once, using the protein of its longest transcript. |
| `genes_both`              | Number of genes that have this term from both tools.                                                     |
| `genes_eggnog_only`       | Number of genes that have this term only from eggNOG.                                                    |
| `genes_interproscan_only` | Number of genes that have this term only from InterProScan.                                              |

These numbers include the more general terms above each GO term (`is_a` and `part_of` in the Gene Ontology), so the terms with the most genes are usually very general.

The GO terms from eggNOG are not added to the annotation file. The ones in `*.annotation.functions.gff` come from InterProScan, for every transcript.

### Run summary

<details markdown="1">
<summary>Output files</summary>

- `run_summary/`
  - `run_summary.docx`: Word document that shows what the pipeline did for each genome.

</details>

This document is made from the results and not from the settings, so it shows what really happened. It has:

- the genomes that need care first: those without an annotation, and those with [less evidence](usage.md#genomes-with-less-evidence) than the others
- an overview of all genomes, and what happened to each one in every step that ran
- the steps that were turned off
- the methods text and references, the command, the parameters that were changed, and the software versions

Your home folder is written as `~`, as its name is often a user name. Check the command and the parameters for other folder names before you share the document. The numbers come from the MultiQC report, so with your own `--multiqc_config` some can be missing. Turn this off with `--skip_run_summary`.

### MultiQC

<details markdown="1">
<summary>Output files</summary>

- `multiqc/`
  - `multiqc_report.html`: a standalone HTML file that can be viewed in your web browser.
  - `multiqc_data/`: directory containing parsed statistics from the different tools used in the pipeline.
  - `multiqc_plots/`: directory containing static images from the report in various formats.

</details>

[MultiQC](http://multiqc.info) makes one HTML report with the results of every genome. Its sections follow the order of the pipeline, and only steps that ran have a section:

| Section                      | Shows                                                                                |
| ---------------------------- | ------------------------------------------------------------------------------------ |
| QUAST                        | Size and contiguity of each assembly                                                 |
| BUSCO                        | Completeness of assemblies and annotations, with and without duplicated regions      |
| Contamination                | Percentage of each assembly that FCS-GX would remove                                 |
| Duplicated regions           | Number and length of the hidden copies                                               |
| Repeats                      | Percentage of each assembly in each type of repeat                                   |
| FastQC                       | Quality of the RNA-seq reads                                                         |
| Trimmomatic                  | Reads removed by trimming                                                            |
| HISAT2                       | Reads that map to the genome                                                         |
| Samtools                     | Mapped reads in each library                                                         |
| RNA-seq libraries            | Libraries used for gene prediction, and those left out                               |
| Evidence for gene prediction | What the genes of each genome are based on, and why some genomes have less evidence  |
| Gene structure               | Number of genes, and genes with one exon or that overlap others, for each annotation |
| Protein functions            | Predicted genes with a match in Swiss-Prot or InterPro                               |
| GO terms                     | Genes with GO terms from eggNOG, for supplied and predicted annotations              |
| Methods                      | A description of the steps that ran, with the tools to cite and their references     |
| Software versions            | Version of each tool                                                                 |
| Workflow summary             | Parameters of the run                                                                |

Names in the report are those in the samplesheet. Annotations supplied in the samplesheet are shown as `<sample>.supplied`, or `<sample>.supplied_without_tes` after removing the proteins of transposable elements, and annotations made by the pipeline as `<sample>.predicted`. Assemblies with one copy of each duplicated region hidden are shown as `<sample>.without_duplicates`. The tables in the report are also in `multiqc_data/`.

The methods text can be a starting point for the methods section of a paper. It lists only the main steps, so check it against the parameters you used.

### Pipeline information

<details markdown="1">
<summary>Output files</summary>

- `pipeline_info/`
  - Reports generated by Nextflow: `execution_report.html`, `execution_timeline.html`, `execution_trace.txt` and `pipeline_dag.dot`/`pipeline_dag.svg`.
  - Reformatted samplesheet files used as input to the pipeline: `samplesheet.valid.csv`.
  - Parameters used by the pipeline run: `params.json`.

</details>

[Nextflow](https://docs.seqera.io/platform-cloud/reports/overview) provides excellent functionality for generating various reports relevant to the running and execution of the pipeline. This will allow you to troubleshoot errors with the running of the pipeline, and also provide you with other information such as launch commands, run times and resource usage.
