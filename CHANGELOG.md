# chriswyatt1/insectgenomeannotation: Changelog

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/)
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## v1.0.0dev - [unreleased<!-- TODO nf-core: replace with date on release -->]

Initial release of chriswyatt1/insectgenomeannotation, created with the [nf-core](https://nf-co.re/) template.

### `Added`

- Add nf-core template 4.2.2, without nf-core branding
- Read genome assemblies from the samplesheet, uncompress and index them, and add small and full-size test sets
- Check assemblies with QUAST and BUSCO, and supplied annotations with AGAT and BUSCO
- Report contamination with FCS-GX
- Find duplicated regions in assemblies, and add `compat_mode` to choose between two versions of some steps
- Find and mask repeats with HiTE, RepeatModeler or RepeatMasker, and remove proteins that come from transposable elements
- [#5](https://github.com/chriswyatt1/insectgenomeannotation/pull/5) Read RNA-seq libraries from a second samplesheet, and choose public RNA-seq runs for other genomes
- [#1](https://github.com/chriswyatt1/insectgenomeannotation/pull/1) Download, trim and map RNA-seq reads, and choose which libraries to use
- [#2](https://github.com/chriswyatt1/insectgenomeannotation/pull/2) Predict genes with BRAKER3
- [#3](https://github.com/chriswyatt1/insectgenomeannotation/pull/3) Use ProtHint for genomes without RNA-seq reads
- [#4](https://github.com/chriswyatt1/insectgenomeannotation/pull/4) Remove predicted genes in duplicated regions, and check the final annotation
- [#7](https://github.com/chriswyatt1/insectgenomeannotation/pull/7) Find the functions of predicted proteins with Swiss-Prot and InterProScan, and add them to the annotation
- [#9](https://github.com/chriswyatt1/insectgenomeannotation/pull/9) Find the GO terms of supplied and predicted proteins with eggNOG-mapper, and count them
- [#10](https://github.com/chriswyatt1/insectgenomeannotation/pull/10) Order the MultiQC report by pipeline step, add a table of duplicated regions, and list the tools that ran with their references in the methods text
- [#11](https://github.com/chriswyatt1/insectgenomeannotation/pull/11) Add a workflow figure and a list of the steps to the README
- [#14](https://github.com/chriswyatt1/insectgenomeannotation/pull/14) Count the RNA-seq reads that map to one place only, to decide whether a public run has enough reads, and show them in the report
- [#15](https://github.com/chriswyatt1/insectgenomeannotation/pull/15) Use up to five rounds of reserve RNA-seq runs (`--sra_reserve_rounds`) for genomes that still have too few good libraries
- [#19](https://github.com/chriswyatt1/insectgenomeannotation/pull/19) Show which genomes have less evidence for their genes than the others, and why, and use every RNA-seq library of genomes that have too few good ones
- [#20](https://github.com/chriswyatt1/insectgenomeannotation/pull/20) Carry on with the other genomes if genes can't be predicted for one, and show which genomes have no annotation and which step failed
- [#22](https://github.com/chriswyatt1/insectgenomeannotation/pull/22) Combine the GO terms from eggNOG-mapper and InterProScan, for supplied and predicted genes, and show which of them each term comes from
- [#23](https://github.com/chriswyatt1/insectgenomeannotation/pull/23) Add a Word document that shows what the pipeline did for each genome, and which genomes need care
- [#24](https://github.com/chriswyatt1/insectgenomeannotation/pull/24) Update the workflow figure, and show where each database is used
- [#25](https://github.com/chriswyatt1/insectgenomeannotation/pull/25) Explain the pipeline in the README by type of input, as in the workflow figure

### `Fixed`

- [#8](https://github.com/chriswyatt1/insectgenomeannotation/pull/8) Credit the annotation method to Alex-cdea, and say that the pipeline is in development
- [#12](https://github.com/chriswyatt1/insectgenomeannotation/pull/12) Try the BUSCO lineage download again if it fails, and run all tests when `conf/modules.config`, `conf/base.config` or the RNA-seq samplesheet schema changes
- [#17](https://github.com/chriswyatt1/insectgenomeannotation/pull/17) Keep the original sequence names in the results of BRAKER3 and the repeat tools, and work with genomes that have very long names or names with characters such as `|`
- [#21](https://github.com/chriswyatt1/insectgenomeannotation/pull/21) Stop and give instructions if the large databases of InterProScan or eggNOG are missing, instead of downloading them, unless `--download_databases` is used

### `Dependencies`

- [#13](https://github.com/chriswyatt1/insectgenomeannotation/pull/13) Update the nf-core MultiQC module and the `utils_nfcore_pipeline` and `utils_nextflow_pipeline` subworkflows
- [#16](https://github.com/chriswyatt1/insectgenomeannotation/pull/16) Update BRAKER3 from 3.0.7.5 to 3.1.5, which uses `odb12` lineages, and run it in CI
- [#26](https://github.com/chriswyatt1/insectgenomeannotation/pull/26) Update InterProScan from 5.59-91.0 to 5.78-109.0, in the container of the InterProScan team. This step doesn't support conda any more
- [#27](https://github.com/chriswyatt1/insectgenomeannotation/pull/27) Update the tools in the local modules: Python from 3.9.5 to 3.15.3, GenomicRanges from 1.54.1 to 1.64.0 with R 4.5.3, and AGAT from 1.6.1 to 1.7.0 where functions are added to the annotation

### `Deprecated`
