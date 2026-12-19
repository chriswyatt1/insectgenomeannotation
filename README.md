# chriswyatt1/insectgenomeannotation

[![Open in GitHub Codespaces](https://img.shields.io/badge/Open_In_GitHub_Codespaces-black?labelColor=grey&logo=github)](https://github.com/codespaces/new/chriswyatt1/insectgenomeannotation)
[![GitHub Actions CI Status](https://github.com/chriswyatt1/insectgenomeannotation/actions/workflows/nf-test.yml/badge.svg)](https://github.com/chriswyatt1/insectgenomeannotation/actions/workflows/nf-test.yml)
[![GitHub Actions Linting Status](https://github.com/chriswyatt1/insectgenomeannotation/actions/workflows/linting.yml/badge.svg)](https://github.com/chriswyatt1/insectgenomeannotation/actions/workflows/linting.yml)
[![nf-test](https://img.shields.io/badge/unit_tests-nf--test-337ab7.svg)](https://www.nf-test.com)

[![Nextflow](https://img.shields.io/badge/version-%E2%89%A525.10.4-green?style=flat&logo=nextflow&logoColor=white&color=%230DC09D&link=https%3A%2F%2Fnextflow.io)](https://www.nextflow.io/)
[![nf-core template version](https://img.shields.io/badge/nf--core_template-4.2.2-green?style=flat&logo=nfcore&logoColor=white&color=%2324B064&link=https%3A%2F%2Fnf-co.re)](https://github.com/nf-core/tools/releases/tag/4.2.2)
[![run with conda](http://img.shields.io/badge/run%20with-conda-3EB049?labelColor=000000&logo=anaconda)](https://docs.conda.io/en/latest/)
[![run with docker](https://img.shields.io/badge/run%20with-docker-0db7ed?labelColor=000000&logo=docker)](https://www.docker.com/)
[![run with singularity](https://img.shields.io/badge/run%20with-singularity-1d355c.svg?labelColor=000000)](https://sylabs.io/docs/)
[![Launch on Seqera Platform](https://img.shields.io/badge/Launch%20%F0%9F%9A%80-Seqera%20Platform-%234256e7)](https://cloud.seqera.io/launch?pipeline=https://github.com/chriswyatt1/insectgenomeannotation)

> [!WARNING]
> **In development.** There is no release yet. The results have not been checked on full genomes, and anything can still change. Please don't rely on this pipeline for research yet.

**The annotation method is the work of [Alex-cdea](https://github.com/Alex-cdea).** This pipeline adapts part of the [scripts](https://github.com/Alex-cdea/Gene_annotation_source_drives_artefacts_in_comparative_genomics) that Alex wrote for the manuscript _Gene annotation source drives artefacts in comparative genomics_. [Chris Wyatt](https://github.com/chriswyatt1) did the adaptation to Nextflow. See [Credits](#credits).

## Introduction

**chriswyatt1/insectgenomeannotation** is a bioinformatics pipeline that annotates insect genomes. From a genome assembly, it finds the repeats, predicts the genes, and finds their likely functions and GO terms. It does this in the same way for every genome, so that they can be compared, and shows which genomes had less evidence than the others. If a genome already has an annotation, it is checked in the same way as the new one.

> [!IMPORTANT]
> The pipeline has all of its main steps, but they haven't all been tested on a full genome yet.

This is a custom pipeline. It is built with the [nf-core](https://nf-co.re) template and uses nf-core modules and standards, but it is not part of the nf-core collection.

### What you give it

| Input                                                | Needed?                            | What it is used for                                                      |
| ---------------------------------------------------- | ---------------------------------- | ------------------------------------------------------------------------ |
| [Genome assemblies](#genome-assemblies)              | Yes                                | Everything                                                               |
| [Proteins of related species](#proteins-and-rna-seq) | Yes, to predict genes              | Evidence for genes                                                       |
| [RNA-seq reads](#proteins-and-rna-seq)               | No, but the best results need them | Evidence for genes. If you have none, the pipeline looks for public ones |
| [An existing annotation](#an-existing-annotation)    | No                                 | Checked in the same way as the new genes, so that you can compare them   |

### What it does

Each line on this map is one of the inputs, or what is made from them. Dark symbols are databases that you give, and light ones are downloaded if you don't give them. The [usage documentation](docs/usage.md#databases) says where to get each one, and which to start with.

![Workflow of the pipeline](docs/images/metro_map.svg)

#### Genome assemblies

Checks (blue line):

- Size and contiguity ([QUAST](https://github.com/ablab/quast)), and completeness ([BUSCO](https://busco.ezlab.org/))
- Contamination ([FCS-GX](https://github.com/ncbi/fcs)), if you give its database
- Long regions that are present twice ([minimap2](https://github.com/lh3/minimap2)). The extra copies are hidden, and the completeness is checked again

Repeats (purple line):

- Find transposable elements with [HiTE](https://github.com/CSU-KangHu/HiTE), or with [RepeatModeler](https://github.com/Dfam-consortium/RepeatModeler) and [RepeatMasker](https://www.repeatmasker.org/)
- Soft-mask them, so that they aren't predicted as genes

#### Proteins and RNA-seq

These are the evidence for genes. Genomes don't all have the same evidence, so the results show what each one had.

RNA-seq (green line):

- Use your own reads, or choose public runs of the species ([Entrez Direct](https://www.ncbi.nlm.nih.gov/books/NBK179288/), [SRA Toolkit](https://github.com/ncbi/sra-tools))
- Trim ([Trimmomatic](https://github.com/usadellab/Trimmomatic)), check ([FastQC](https://www.bioinformatics.babraham.ac.uk/projects/fastqc/)) and map them ([HISAT2](https://daehwankimlab.github.io/hisat2/))
- Keep the runs with enough reads, and try more runs if there are too few

Proteins (orange line):

- Used together with the RNA-seq, or on their own for genomes without any ([ProtHint](https://github.com/gatech-genemark/ProtHint))

#### Predicted genes

Where the lines meet, [BRAKER3](https://github.com/Gaius-Augustus/BRAKER) predicts the genes from the masked genome and the evidence. Then (red line):

- Remove genes in the extra copies of duplicated regions ([BEDTools](https://github.com/arq5x/bedtools2), [AGAT](https://github.com/NBISweden/AGAT)), and check the rest ([AGAT](https://github.com/NBISweden/AGAT), [BUSCO](https://busco.ezlab.org/))
- Find similar proteins in [Swiss-Prot](https://www.uniprot.org/) ([BLAST+](https://blast.ncbi.nlm.nih.gov/)), and domains and families ([InterProScan](https://github.com/ebi-pf-team/interproscan)), and add them to the annotation
- Find GO terms with [eggNOG-mapper](https://github.com/eggnogdb/eggnog-mapper) and InterProScan, and show for each gene which of them found what

#### An existing annotation

If you give one for a genome (dark yellow line):

- Check its genes and completeness ([AGAT](https://github.com/NBISweden/AGAT), [BUSCO](https://busco.ezlab.org/))
- Remove the proteins of transposable elements ([BEDTools](https://github.com/arq5x/bedtools2))
- Find GO terms with the same tools as for predicted genes

### What you get

- **The new annotation** of each genome, with the functions of its genes
- **GO terms** of every gene, and where each one comes from
- **A report** that compares all genomes and annotations ([MultiQC](https://multiqc.info/))
- **A Word document** that shows what happened to each genome, and which ones need care

The [output documentation](docs/output.md) describes every file.

Most steps can be turned off. See the [usage documentation](docs/usage.md) for the parameters.

## Usage

> [!NOTE]
> If you are new to Nextflow and nf-core, please refer to [this page](https://nf-co.re/docs/get_started/environment_setup/overview) on how to set-up Nextflow. Make sure to [test your setup](https://nf-co.re/docs/get_started/run-your-first-pipeline) with `-profile test` before running the workflow on actual data.

First, prepare a samplesheet that lists your genome assemblies:

`samplesheet.csv`:

```csv
sample,fasta,species,taxid,gff
apis_mellifera,apis_mellifera.fna.gz,Apis mellifera,7460,apis_mellifera.gff.gz
bombus_terrestris,bombus_terrestris.fna.gz,Bombus terrestris,30195,
```

Each row is one assembly. Only `sample` and `fasta` are required. See the [usage documentation](docs/usage.md#samplesheet-input) for details.

Now, you can run the pipeline using:

```bash
nextflow run chriswyatt1/insectgenomeannotation \
   -profile <docker/singularity/.../institute> \
   --input samplesheet.csv \
   --protein_db proteins.fasta.gz \
   --outdir <OUTDIR>
```

`--protein_db` is a file of proteins from related species. See the [usage documentation](docs/usage.md#gene-prediction) for where to get one.

> [!WARNING]
> Please provide pipeline parameters via the CLI or Nextflow `-params-file` option. Custom config files including those provided by the `-c` Nextflow option can be used to provide any configuration _**except for parameters**_; see [docs](https://nf-co.re/docs/running/run-pipelines#using-parameter-files).

## Credits

- **Annotation method and original scripts:** [Alex-cdea](https://github.com/Alex-cdea), for the manuscript [_Gene annotation source drives artefacts in comparative genomics_](https://github.com/Alex-cdea/Gene_annotation_source_drives_artefacts_in_comparative_genomics).
- **Adaptation to Nextflow:** [Chris Wyatt](https://github.com/chriswyatt1).

If you use this pipeline, please credit Alex's work as well as the pipeline. Some modules come from [nf-core/genomeqc](https://github.com/nf-core/genomeqc) and its contributors.

## Contributions and Support

If you would like to contribute to this pipeline, please see the [contributing guidelines](docs/CONTRIBUTING.md).

## Citations

<!-- TODO nf-core: Add citation for pipeline after first release. Uncomment lines below and update Zenodo doi and badge at the top of this file. -->
<!-- If you use chriswyatt1/insectgenomeannotation for your analysis, please cite it using the following doi: [10.5281/zenodo.XXXXXX](https://doi.org/10.5281/zenodo.XXXXXX) -->

An extensive list of references for the tools used by the pipeline can be found in the [`CITATIONS.md`](CITATIONS.md) file.

This pipeline uses code and infrastructure developed and maintained by the [nf-core](https://nf-co.re) community, reused here under the [MIT license](https://github.com/nf-core/tools/blob/main/LICENSE).

> **The nf-core framework for community-curated bioinformatics pipelines.**
>
> Philip Ewels, Alexander Peltzer, Sven Fillinger, Harshil Patel, Johannes Alneberg, Andreas Wilm, Maxime Ulysse Garcia, Paolo Di Tommaso & Sven Nahnsen.
>
> _Nat Biotechnol._ 2020 Feb 13. doi: [10.1038/s41587-020-0439-x](https://dx.doi.org/10.1038/s41587-020-0439-x).
