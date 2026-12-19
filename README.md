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

**chriswyatt1/insectgenomeannotation** is a bioinformatics pipeline that annotates insect genome assemblies. It takes genome assemblies, and optionally RNA-seq reads, and will check assembly quality, annotate and mask repeats, predict genes with BRAKER3, and assign functions and GO terms to the predicted proteins.

> [!IMPORTANT]
> The pipeline has all of its main steps, but they haven't all been tested on a full genome yet.

This is a custom pipeline. It is built with the [nf-core](https://nf-co.re) template and uses nf-core modules and standards, but it is not part of the nf-core collection.

![Workflow of the pipeline](docs/images/metro_map.svg)

Dark symbols are databases that you give, and light ones are downloaded if you don't give them. The [usage documentation](docs/usage.md#databases) says where to get each one, and which to start with.

1. Index each assembly ([SAMtools](https://www.htslib.org/)), and check its statistics ([QUAST](https://github.com/ablab/quast)) and completeness ([BUSCO](https://busco.ezlab.org/)).
2. Report contamination ([FCS-GX](https://github.com/ncbi/fcs)). Only if you give its database.
3. Find long regions that are present twice in an assembly ([minimap2](https://github.com/lh3/minimap2)), and check completeness with one copy hidden ([BUSCO](https://busco.ezlab.org/)).
4. Find transposable elements and soft-mask them ([HiTE](https://github.com/CSU-KangHu/HiTE), or [RepeatModeler](https://github.com/Dfam-consortium/RepeatModeler) and [RepeatMasker](https://www.repeatmasker.org/)).
5. Check any annotation supplied with an assembly ([AGAT](https://github.com/NBISweden/AGAT), [BUSCO](https://busco.ezlab.org/)), and remove the proteins of transposable elements from it ([BEDTools](https://github.com/arq5x/bedtools2)).
6. Choose public RNA-seq runs for each species ([Entrez Direct](https://www.ncbi.nlm.nih.gov/books/NBK179288/)), or use your own reads. Download ([SRA Toolkit](https://github.com/ncbi/sra-tools)), trim ([Trimmomatic](https://github.com/usadellab/Trimmomatic)), check ([FastQC](https://www.bioinformatics.babraham.ac.uk/projects/fastqc/)) and map them ([HISAT2](https://daehwankimlab.github.io/hisat2/)), and leave out libraries with too few mapped reads.
7. Predict genes from the RNA-seq alignments and proteins of related species ([BRAKER3](https://github.com/Gaius-Augustus/BRAKER)), or from proteins only ([ProtHint](https://github.com/gatech-genemark/ProtHint)) for genomes without RNA-seq. The results show which genomes have less evidence.
8. Remove predicted genes in the hidden copies of duplicated regions ([BEDTools](https://github.com/arq5x/bedtools2), [AGAT](https://github.com/NBISweden/AGAT)), and check the genes that are left ([AGAT](https://github.com/NBISweden/AGAT), [BUSCO](https://busco.ezlab.org/)).
9. Find the functions of the predicted proteins ([BLAST+](https://blast.ncbi.nlm.nih.gov/) against [Swiss-Prot](https://www.uniprot.org/), [InterProScan](https://github.com/ebi-pf-team/interproscan)), and add them to the annotation ([AGAT](https://github.com/NBISweden/AGAT)).
10. Find GO terms for the supplied and predicted proteins ([eggNOG-mapper](https://github.com/eggnogdb/eggnog-mapper) and InterProScan), and show which of them each term comes from.
11. Make one report for all assemblies ([MultiQC](https://multiqc.info/)), and a Word document that shows what happened to each genome.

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
