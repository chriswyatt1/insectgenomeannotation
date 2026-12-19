# chriswyatt1/insectgenomeannotation: Usage

> _Documentation of pipeline parameters is generated automatically from the pipeline schema and can no longer be found in markdown files._

## Introduction

This pipeline is an adaptation to Nextflow of the annotation method and [scripts](https://github.com/Alex-cdea/Gene_annotation_source_drives_artefacts_in_comparative_genomics) of [Alex-cdea](https://github.com/Alex-cdea).

The pipeline annotates one or more insect genome assemblies. You list the assemblies in a samplesheet, and each row is annotated separately.

The pipeline is in early development. It currently checks the quality of the assemblies and of any annotations you supply, masks repeats, maps RNA-seq reads, predicts genes, checks them and finds the functions of their proteins.

## Samplesheet input

You will need to create a samplesheet that lists the genome assemblies you would like to annotate. Use this parameter to specify its location. It has to be a comma-separated file with a header row, as shown below.

```bash
--input '[path to samplesheet file]'
```

```csv title="samplesheet.csv"
sample,fasta,species,taxid,gff
apis_mellifera,/data/apis_mellifera.fna.gz,Apis mellifera,7460,/data/apis_mellifera.gff.gz
bombus_terrestris,/data/bombus_terrestris.fna,Bombus terrestris,30195,
```

| Column    | Required | Description                                                                                                                                       |
| --------- | :------: | ------------------------------------------------------------------------------------------------------------------------------------------------- |
| `sample`  |   Yes    | Name for the assembly, used in output file names. Each name can only be used once. Use only letters, numbers, `_`, `-` and `.`.                   |
| `fasta`   |   Yes    | Genome assembly in FASTA format, with the extension `.fa`, `.fna` or `.fasta`. It can be gzipped (`.gz`).                                         |
| `species` |    No    | Scientific name, such as `Apis mellifera`. It will be used to find public RNA-seq data.                                                           |
| `taxid`   |    No    | [NCBI taxonomy ID](https://www.ncbi.nlm.nih.gov/taxonomy) of the species, such as `7460`. It will be used to check for contamination.             |
| `gff`     |    No    | Existing annotation of the assembly, with the extension `.gff` or `.gff3`. It can be gzipped (`.gz`). Its quality will be checked for comparison. |

Files can be full paths or URLs. Relative paths start from the folder that contains the samplesheet.

An [example samplesheet](../assets/samplesheet.csv) has been provided with the pipeline.

### Sequence names

The name of a sequence is the part of its FASTA header before the first space. Each name can only be used once in a genome, and the annotation needs to use the same names.

Any style of name works, such as those from NCBI, Ensembl or an assembler. Some tools change or refuse names that have characters other than letters, numbers, `_`, `-` and `.`, or more than 50 characters. If a genome has any of these, the pipeline gives its sequences short names (`seq1`, `seq2` and so on) while it finds repeats and predicts genes, and puts the original names back in the results. If a result has a name that is not in the genome, the pipeline stops.

## Databases

The [workflow figure](images/metro_map.svg) shows which steps use a database. Download the large ones once, and use the same copy for every run. Your cluster may already have them, so ask before you download them again.

| Database                                                                     | Used for                       | Size                   | If you don't give it                    | To start with                                                                     |
| ---------------------------------------------------------------------------- | ------------------------------ | ---------------------- | --------------------------------------- | --------------------------------------------------------------------------------- |
| [Proteins of related species](#proteins) (`--protein_db`)                    | Predicting genes               | 4.7 GB                 | The pipeline stops                      | Arthropod proteins from OrthoDB 12                                                |
| [BUSCO lineage](#genome-quality-checks) (`--busco_db`)                       | Checking completeness          | 30 to 500 MB           | Downloaded in every run                 | `insecta_odb12`, or the order of your species, such as `hymenoptera_odb12`        |
| [Swiss-Prot](#swiss-prot-and-interproscan-databases) (`--swissprot_db`)      | Functions of proteins          | 90 MB                  | Downloaded in every run                 | All of Swiss-Prot                                                                 |
| [InterProScan](#swiss-prot-and-interproscan-databases) (`--interproscan_db`) | Domains, families and GO terms | 52 GB (7 GB download)  | The pipeline stops, and says what to do | All its databases, or Pfam only (`--interproscan_applications Pfam`) to save time |
| [eggNOG](#eggnog-database) (`--eggnog_db`)                                   | GO terms                       | 48 GB (12 GB download) | The pipeline stops, and says what to do | Version 5.0.2, which is the only one that works                                   |
| [FCS-GX](#contamination) (`--fcsgx_db`)                                      | Finding contamination          | 500 GB                 | This step is left out                   | Leave it out, unless your genome could be contaminated                            |

For a first run without the two that the pipeline stops for, add `--skip_interproscan --skip_eggnog`. You can add them later with `-resume`, without running the other steps again.

To let the pipeline download InterProScan and eggNOG, add `--download_databases`. It downloads them in every run, unless you [keep them](#keeping-downloaded-databases).

## Genome quality checks

BUSCO needs a lineage, which is a set of genes expected in your species. The default is `insecta_odb12`. Choose a closer one if you can, as it will have more genes and give a more precise result, for example:

| Species               | `--busco_lineage`   |
| --------------------- | ------------------- |
| Ants, bees and wasps  | `hymenoptera_odb12` |
| Flies and mosquitoes  | `diptera_odb12`     |
| Butterflies and moths | `lepidoptera_odb12` |
| Beetles               | `coleoptera_odb12`  |

All assemblies in a run use the same lineage. The pipeline downloads it once. If your compute nodes have no internet access, download it first and give its folder to the pipeline:

```bash
busco --download hymenoptera_odb12
nextflow run chriswyatt1/insectgenomeannotation --busco_lineage hymenoptera_odb12 --busco_db busco_downloads ...
```

### Contamination

The contamination check is off by default, because the FCS-GX database is about 500 GB and needs to be in memory to run at a reasonable speed. To turn it on:

1. Download the database once, following the [FCS-GX instructions](https://github.com/ncbi/fcs/wiki/FCS-GX-quickstart).
2. Run the pipeline with `--fcsgx_db /path/to/gxdb`.
3. If your compute nodes have more than 512 GB of memory, add `--fcsgx_ramdisk /dev/shm/gxdb` to copy the database into memory first.

Fill in `taxid` in the samplesheet so that FCS-GX knows which sequences belong to your species. Without it, the pipeline tells FCS-GX that the genome is from an insect.

## Repeats

By default, [HiTE](https://github.com/CSU-KangHu/HiTE) looks for new transposable elements in each assembly. This can take many hours for a large genome. HiTE doesn't support conda, so use Docker, Singularity or Apptainer, or choose another tool with `--te_tool`.

You can add repeats that are already known with `--te_library`, such as curated families from [Dfam](https://www.dfam.org). This is a FASTA file with names in the RepeatMasker format, such as `>Mariner-1#DNA/TcMar-Mariner`. If you already have a good library for your species, `--te_tool repeatmasker` uses it without looking for new repeats, which is much faster.

## RNA-seq reads

RNA-seq reads show which parts of a genome are transcribed, which makes gene prediction more accurate. The pipeline can use your own reads, public reads, or both.

### Your own reads

List your reads in a second samplesheet:

```bash
--rnaseq_input '[path to samplesheet file]'
```

```csv title="samplesheet_rnaseq.csv"
sample,fastq_1,fastq_2,accession
apis_mellifera,/data/brain_1.fastq.gz,/data/brain_2.fastq.gz,
apis_mellifera,/data/old_library.fastq.gz,,
bombus_terrestris,,,SRR1234567
```

| Column      | Description                                                                                                            |
| ----------- | ---------------------------------------------------------------------------------------------------------------------- |
| `sample`    | Name of the genome in the main samplesheet.                                                                            |
| `fastq_1`   | FASTQ file of the reads, or of the first reads for paired-end libraries. Must be gzipped.                              |
| `fastq_2`   | FASTQ file of the second reads. Leave empty for single-end libraries.                                                  |
| `accession` | Accession of a public run, such as `SRR1234567`. Use this instead of `fastq_1` and `fastq_2` to choose a run yourself. |

> [!IMPORTANT]
> Only use short reads, such as Illumina. Long-read RNA-seq from PacBio or Oxford Nanopore is not supported yet. The pipeline stops if an `accession` is a long-read run, but it can't check this for FASTQ files.

Each row is one library, and a genome can have any number of them. The pipeline looks up each `accession` at NCBI, and stops if it doesn't exist. Relative paths start from the folder that contains this samplesheet. An [example](../assets/samplesheet_rnaseq.csv) has been provided with the pipeline.

### Public reads

For genomes that are not in `--rnaseq_input`, the pipeline looks for public RNA-seq runs in the NCBI Sequence Read Archive. This needs the `species` column in the main samplesheet. If there are none for the species, it uses other species in the same genus.

It chooses Illumina and other short-read RNA-seq runs with at least 5 million reads (`--min_mapped_reads`). Paired-end runs come first, then those with the longest reads. It uses the best three (`--sra_runs`), and keeps up to five rounds (`--sra_reserve_rounds`) of the next seven runs (`--sra_reserve_runs`) in reserve.

- To add public runs to your own reads, use `--add_public_rnaseq`.
- To turn off the search, use `--skip_sra_search`.

### Which libraries are used

Reads are trimmed with Trimmomatic and mapped to their genome with HISAT2.

- **Public runs** need at least 5 million reads that map to one place only (`--min_mapped_reads`). Reads that map to several places, such as those from repeats, don't count. If fewer than three runs (`--sra_runs`) have enough, the pipeline also downloads the next round of reserve runs, and repeats this until there are enough or the rounds run out. If there are still too few, it uses every run with reads that map to one place, as a little RNA-seq is better than none.
- **Your own libraries** are always used, unless none of their reads map to one place. Check the number of mapped reads in the report.

A public run that can't be downloaded doesn't stop the pipeline.

## Gene prediction

[BRAKER3](https://github.com/Gaius-Augustus/BRAKER) predicts genes from the soft-masked genome, RNA-seq alignments and proteins. Genomes without RNA-seq reads only use proteins. To ignore RNA-seq reads for every genome, use `--evidence prot`.

This step can take days for a large genome. BRAKER3 doesn't support conda, so use Docker, Singularity or Apptainer. Turn it off with `--skip_gene_prediction`.

> [!WARNING]
> BRAKER3 uses ProtHint and other GeneMark software, which have [their own licence](https://github.com/gatech-genemark/ProtHint/blob/master/LICENSE). ProtHint can only be used for non-commercial research by non-profit institutions. Check that you are allowed to use it. The MIT licence of this pipeline doesn't cover the tools that it runs.

### Genomes with less evidence

Every genome is annotated, even if there is little or no RNA-seq for it. Genes that are predicted from less evidence are likely to be less complete and less accurate, so be careful when you compare these genomes with the others: the differences can come from the evidence rather than from the biology.

The report, the methods text and `gene_prediction/evidence.tsv` show the evidence for each genome:

| Evidence                                                                                   | Meaning                                                                                                   |
| ------------------------------------------------------------------------------------------ | --------------------------------------------------------------------------------------------------------- |
| RNA-seq and proteins                                                                       | The genome has enough good libraries: three public runs (`--sra_runs`), or one library if you chose them. |
| Little RNA-seq and proteins                                                                | There are fewer good libraries than that, so every library is used.                                       |
| RNA-seq of another species and proteins, or little RNA-seq of another species and proteins | There are no public runs for the species, so they are from the same genus.                                |
| Proteins only                                                                              | There is no RNA-seq, or none of its reads map to one place.                                               |

To give every genome the same evidence, use `--evidence prot`, which ignores RNA-seq for all of them.

### Genomes without an annotation

If ProtHint or BRAKER3 fails for a genome, the pipeline carries on with the others. The report and `gene_prediction/evidence.tsv` show which genomes have no annotation and which step failed, and the pipeline says so again at the end. It only stops if this happens for every genome.

To find the reason, search `.nextflow.log` for the name of the step and the genome, such as `BRAKER3 (apis_mellifera)`. It has the folder of the task, with the error in `.command.err`. BRAKER3 often fails if a genome is small or in many short pieces, or if there is too little evidence to train it. To try again once you have fixed the problem, run the same command with `-resume`.

### Proteins

You need to provide proteins from related species with `--protein_db`. BRAKER3 works best with a large set that has many species for each gene family. A good choice is the set of arthropod proteins from OrthoDB, [prepared by the BRAKER authors](https://bioinf.uni-greifswald.de/bioinf/partitioned_odb12/) (4.7 GB):

```bash
wget https://bioinf.uni-greifswald.de/bioinf/partitioned_odb12/Arthropoda.fa.gz
nextflow run chriswyatt1/insectgenomeannotation --protein_db Arthropoda.fa.gz ...
```

The original scripts compare two sets of proteins: one from the same order as the species, and one from all other insects. To do the same, run the pipeline once with each set.

For genomes without RNA-seq reads, the pipeline first aligns the proteins with [ProtHint](https://github.com/gatech-genemark/ProtHint). It uses more sensitive settings than BRAKER3 does by itself, because the proteins are the only evidence.

### Conserved genes

BRAKER3 uses BUSCO genes to find more conserved genes, and to choose the best of its gene sets. Choose the lineage with `--braker_busco_lineage`. This version of BRAKER3 only works with `odb12` lineages, so it is separate from `--busco_lineage`, which also takes others. The default is `insecta_odb12`.

BRAKER3 downloads this lineage while it runs. If your compute nodes have no internet access, use `--skip_braker_busco`.

> [!NOTE]
> Because BRAKER3 uses these genes, BUSCO scores of the predicted genes will look better than they would otherwise. For an independent check, use `--skip_braker_busco`.

## Protein functions

The pipeline looks for the functions of the predicted proteins in two ways:

- **Swiss-Prot** has proteins with known functions, checked by experts. [BLAST](https://blast.ncbi.nlm.nih.gov/doc/blast-help/) finds the most similar one for each protein. Turn this off with `--skip_swissprot`.
- **[InterProScan](https://www.ebi.ac.uk/interpro/)** finds domains and families, and the GO terms that belong to them. These are also used for the [GO terms](#go-terms). Turn this off with `--skip_interproscan`.

The results are added to the annotation, in a separate file. Every transcript is searched, not only the longest one of each gene.

### Swiss-Prot and InterProScan databases

**Swiss-Prot** is small (90 MB), but changes about every eight weeks. Keep a copy to use the same release for every run:

```bash
wget https://ftp.uniprot.org/pub/databases/uniprot/current_release/knowledgebase/complete/uniprot_sprot.fasta.gz
nextflow run chriswyatt1/insectgenomeannotation --swissprot_db uniprot_sprot.fasta.gz ...
```

You can use any other FASTA file with names in the UniProt format, such as the Swiss-Prot proteins of some species only.

**InterProScan** needs a download of 7 GB, which takes about 52 GB and 87,000 files after unpacking and indexing. Check that your quota allows this. The data must be from version 5.78-109.0, the same as the version of InterProScan in this pipeline:

```bash
wget --continue https://ftp.ebi.ac.uk/pub/software/unix/iprscan/5/5.78-109.0/interproscan-5.78-109.0-64-bit.tar.gz
tar -xzf interproscan-5.78-109.0-64-bit.tar.gz
cd interproscan-5.78-109.0
python3 setup.py interproscan.properties
cd ..
nextflow run chriswyatt1/insectgenomeannotation --interproscan_db interproscan-5.78-109.0/data ...
```

The InterProScan step doesn't support conda, because Bioconda doesn't have this version. Use Docker, Singularity or Apptainer, or leave it out with `--skip_interproscan`.

### Speed

InterProScan is slow and only uses one CPU, so the pipeline runs it on batches of 1,000 proteins at the same time. Change the size with `--interproscan_batch_size`. To search fewer databases, list them with `--interproscan_applications`, such as `--interproscan_applications Pfam,PANTHER`.

## GO terms

GO terms come from two tools, which are combined:

- **[eggNOG-mapper](https://github.com/eggnogdb/eggnog-mapper)** finds the closest match of each protein in [eggNOG](http://eggnog5.embl.de), and takes the GO terms and other functions of its orthologs. By default, it doesn't use GO terms that are only electronic annotations. Turn this off with `--skip_eggnog`.
- **[InterProScan](https://www.ebi.ac.uk/interpro/)** finds domains and families, and takes the GO terms that InterPro and PANTHER give to them. Turn this off with `--skip_interproscan`.

The results show for each gene, and for each of its GO terms, whether it comes from [eggNOG, InterProScan or both](output.md#go-terms). Terms that both tools find are more certain, as the tools work in different ways.

This runs on the protein of the longest transcript of each gene, for both kinds of annotation:

- **Supplied annotations**, without the proteins that come from transposable elements. These need the checks on supplied annotations, so there are no GO terms with `--skip_input_gff_qc`.
- **Predicted genes**, after removing those in duplicated regions. These need the checks on predicted genes, so there are no GO terms with `--skip_annotation_qc`.

Both go through the same steps and tools, so you can compare them. For supplied annotations, this means that InterProScan runs for them too, which can take many hours. To leave this out, use `--skip_interproscan`, or `--skip_go_summary` to only run it for predicted genes.

The pipeline also counts the genes that have each GO term. The names of the terms, and the links between them, come from the current release of the [Gene Ontology](https://geneontology.org), or from your own copy with `--go_obo`. Turn this off with `--skip_go_summary`.

### eggNOG database

The database is a download of 12 GB, which unpacks to about 48 GB:

```bash
mkdir eggnog_5.0.2
cd eggnog_5.0.2
for file in eggnog_proteins.dmnd.gz eggnog.taxa.tar.gz eggnog.db.gz; do
    wget --continue https://eggnog5.embl.de/download/emapperdb-5.0.2/$file
done
gunzip eggnog_proteins.dmnd.gz eggnog.db.gz
tar -xzf eggnog.taxa.tar.gz
cd ..
nextflow run chriswyatt1/insectgenomeannotation --eggnog_db eggnog_5.0.2 ...
```

You can also use a copy that you already have for eggNOG-mapper 2. Data for eggNOG-mapper 3 doesn't work with this pipeline.

### Memory

If a task has more than 40 GB of memory, eggNOG-mapper loads the whole database into it, which is much faster. This is what happens with the default settings, which ask for 72 GB. With less memory, it reads the database from the disk instead.

## Keeping downloaded databases

The InterProScan and eggNOG databases are large. Instead of downloading them yourself, you can let the pipeline download them once and keep them for later runs. Save this as `databases.config`, with a folder of your choice, and add `-c databases.config --download_databases` to every run. It only downloads them if they aren't in these folders:

```groovy
process {
    withName: 'INTERPROSCAN_DOWNLOAD' {
        storeDir = '/path/to/databases/interproscan_5.78-109.0'
    }
    withName: 'EGGNOG_DOWNLOAD' {
        storeDir = '/path/to/databases/eggnog_5.0.2'
    }
}
```

## Two versions of some steps

This pipeline is based on [scripts](https://github.com/Alex-cdea/Gene_annotation_source_drives_artefacts_in_comparative_genomics) that were written for a manuscript. Some steps have two versions. To compare your results with the original scripts, use `--compat_mode original`.

| Step                             | `standard` (default)                                                                                                                                          | `original`                                                                                                            |
| -------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------- |
| Duplicated regions               | Keeps the copy on the longer sequence.                                                                                                                        | Takes every second alignment, and keeps the first region in it.                                                       |
| Masking                          | Removes any masking that the assembly already has, so only repeats found by the pipeline are masked.                                                          | Keeps the masking that the assembly already has, and adds the repeats found by the pipeline.                          |
| DNA sequences among the proteins | Removes sequences where at least 95% of the letters are A, C, G, T or N.                                                                                      | Removes sequences where about half of the letters or more are A, C, G or T.                                           |
| Choosing RNA-seq runs            | Only uses short-read RNA-seq. Paired-end runs come first, then the longest reads.                                                                             | Uses any type of library, in the order that the scripts sort them.                                                    |
| RNA-seq libraries with few reads | Public runs need `--min_mapped_reads` uniquely mapped reads. Rounds of reserve runs are used while too few have enough, and then every run with mapped reads. | Uses every library that was mapped. One round of reserve runs is used if there are fewer than `--sra_runs` libraries. |
| Strand of the RNA-seq reads      | Treats libraries as unstranded.                                                                                                                               | Treats libraries as stranded (`RF`).                                                                                  |

## Running the pipeline

The typical command for running the pipeline is as follows:

```bash
nextflow run chriswyatt1/insectgenomeannotation --input ./samplesheet.csv --outdir ./results  -profile docker
```

This will launch the pipeline with the `docker` configuration profile. See below for more information about profiles.

Note that the pipeline will create the following files in your working directory:

```bash
work                # Directory containing the nextflow working files
<OUTDIR>            # Finished results in specified location (defined with --outdir)
.nextflow_log       # Log file from Nextflow
# Other nextflow hidden files, eg. history of pipeline runs and old logs.
```

If you wish to repeatedly use the same parameters for multiple runs, rather than specifying each flag in the command, you can specify these in a params file.

Pipeline settings can be provided in a `yaml` or `json` file via `-params-file <file>`.

> [!WARNING]
> Do not use `-c <file>` to specify parameters as this will result in errors. Custom config files specified with `-c` must only be used for [tuning process resource specifications](https://nf-co.re/docs/running/run-pipelines#configuring-pipelines), other infrastructural tweaks (such as output directories), or module arguments (args).

The above pipeline run specified with a params file in yaml format:

```bash
nextflow run chriswyatt1/insectgenomeannotation -profile docker -params-file params.yaml
```

with:

```yaml title="params.yaml"
input: './samplesheet.csv'
outdir: './results/'
<...>
```

You can also generate such `YAML`/`JSON` files via [nf-core/launch](https://nf-co.re/launch).

### Updating the pipeline

When you run the above command, Nextflow automatically pulls the pipeline code from GitHub and stores it as a cached version. When running the pipeline after this, it will always use the cached version if available - even if the pipeline has been updated since. To make sure that you're running the latest version of the pipeline, make sure that you regularly update the cached version of the pipeline:

```bash
nextflow pull chriswyatt1/insectgenomeannotation
```

### Reproducibility

It is a good idea to specify the pipeline version when running the pipeline on your data. This ensures that a specific version of the pipeline code and software are used when you run your pipeline. If you keep using the same tag, you'll be running the same version of the pipeline, even if there have been changes to the code since.

First, go to the [chriswyatt1/insectgenomeannotation releases page](https://github.com/chriswyatt1/insectgenomeannotation/releases) and find the latest pipeline version - numeric only (eg. `1.3.1`). Then specify this when running the pipeline with `-r` (one hyphen) - eg. `-r 1.3.1`. Of course, you can switch to another version by changing the number after the `-r` flag.

This version number will be logged in reports when you run the pipeline, so that you'll know what you used when you look back in the future. For example, at the bottom of the MultiQC reports.

To further assist in reproducibility, you can use share and reuse [parameter files](#running-the-pipeline) to repeat pipeline runs with the same settings without having to write out a command with every single parameter.

> [!TIP]
> If you wish to share such profile (such as upload as supplementary material for academic publications), make sure to NOT include cluster specific paths to files, nor institutional specific profiles.

## Core Nextflow arguments

> [!NOTE]
> These options are part of Nextflow and use a _single_ hyphen (pipeline parameters use a double-hyphen)

### `-profile`

Use this parameter to choose a configuration profile. Profiles can give configuration presets for different compute environments.

Several generic profiles are bundled with the pipeline which instruct the pipeline to use software packaged using different methods (Docker, Singularity, Podman, Shifter, Charliecloud, Apptainer, Conda) - see below.

> [!IMPORTANT]
> We highly recommend the use of Docker or Singularity containers for full pipeline reproducibility, however when this is not possible, Conda is also supported.

The pipeline also dynamically loads configurations from [https://github.com/nf-core/configs](https://github.com/nf-core/configs) when it runs, making multiple config profiles for various institutional clusters available at run time. For more information and to check if your system is supported, please see the [nf-core/configs documentation](https://github.com/nf-core/configs#documentation).

Note that multiple profiles can be loaded, for example: `-profile test,docker` - the order of arguments is important!
They are loaded in sequence, so later profiles can overwrite earlier profiles.

If `-profile` is not specified, the pipeline will run locally and expect all software to be installed and available on the `PATH`. This is _not_ recommended, since it can lead to different results on different machines dependent on the computer environment.

- `test`
  - A profile with a complete configuration for automated testing
  - Includes links to test data so needs no other parameters
- `docker`
  - A generic configuration profile to be used with [Docker](https://docker.com/)
- `singularity`
  - A generic configuration profile to be used with [Singularity](https://sylabs.io/docs/)
- `podman`
  - A generic configuration profile to be used with [Podman](https://podman.io/)
- `shifter`
  - A generic configuration profile to be used with [Shifter](https://nersc.gitlab.io/development/shifter/how-to-use/)
- `charliecloud`
  - A generic configuration profile to be used with [Charliecloud](https://charliecloud.io/)
- `apptainer`
  - A generic configuration profile to be used with [Apptainer](https://apptainer.org/)
- `wave`
  - A generic configuration profile to enable [Wave](https://seqera.io/wave/) containers. Use together with one of the above (requires Nextflow `24.03.0-edge` or later).
- `conda`
  - A generic configuration profile to be used with [Conda](https://conda.io/docs/). Please only use Conda as a last resort i.e. when it's not possible to run the pipeline with Docker, Singularity, Podman, Shifter, Charliecloud, or Apptainer.

### `-resume`

Specify this when restarting a pipeline. Nextflow will use cached results from any pipeline steps where the inputs are the same, continuing from where it got to previously. For input to be considered the same, not only the names must be identical but the files' contents as well. For more info about this parameter, see [this blog post](https://www.nextflow.io/blog/2019/demystifying-nextflow-resume.html).

You can also supply a run name to resume a specific run: `-resume [run-name]`. Use the `nextflow log` command to show previous run names.

### `-c`

Specify the path to a specific config file (this is a core Nextflow command). See the [nf-core website documentation](https://nf-co.re/usage/configuration) for more information.

## Custom configuration

### Resource requests

Whilst the default requirements set within the pipeline will hopefully work for most people and with most input data, you may find that you want to customise the compute resources that the pipeline requests. Each step in the pipeline has a default set of requirements for number of CPUs, memory and time. For most of the pipeline steps, if the job exits with any of the error codes specified [here](https://github.com/nf-core/rnaseq/blob/4c27ef5610c87db00c3c5a3eed10b1d161abf575/conf/base.config#L18) it will automatically be resubmitted with higher resources request (2 x original, then 3 x original). If it still fails after the third attempt then the pipeline execution is stopped.

To change the resource requests, please see the [max resources](https://nf-co.re/docs/running/configuration/nextflow-for-your-system#set-max-resources) and [customise process resources](https://nf-co.re/docs/running/configuration/nextflow-for-your-system#customize-process-resources) section of the nf-core website.

### Custom Containers

In some cases, you may wish to change the container or conda environment used by a pipeline steps for a particular tool. By default, nf-core pipelines use containers and software from the [biocontainers](https://biocontainers.pro/) or [bioconda](https://bioconda.github.io/) projects. However, in some cases the pipeline specified version maybe out of date.

To use a different container from the default container or conda environment specified in a pipeline, please see the [updating tool versions](https://nf-co.re/docs/running/configuration/nextflow-for-your-system#update-tool-versions) section of the nf-core website.

### Custom Tool Arguments

A pipeline might not always support every possible argument or option of a particular tool used in pipeline. Fortunately, nf-core pipelines provide some freedom to users to insert additional parameters that the pipeline does not include by default.

To learn how to provide additional arguments to a particular tool of the pipeline, please see the [customising tool arguments](https://nf-co.re/docs/running/configuration/nextflow-for-your-system#modifying-tool-arguments) section of the nf-core website.

### nf-core/configs

In most cases, you will only need to create a custom config as a one-off but if you and others within your organisation are likely to be running nf-core pipelines regularly and need to use the same settings regularly it may be a good idea to request that your custom config file is uploaded to the `nf-core/configs` git repository. Before you do this please can you test that the config file works with your pipeline of choice using the `-c` parameter. You can then create a pull request to the `nf-core/configs` repository with the addition of your config file, associated documentation file (see examples in [`nf-core/configs/docs`](https://github.com/nf-core/configs/tree/master/docs)), and amending [`nfcore_custom.config`](https://github.com/nf-core/configs/blob/master/nfcore_custom.config) to include your custom profile.

See the main [Nextflow documentation](https://www.nextflow.io/docs/latest/config.html) for more information about creating your own configuration files.

If you have any questions or issues with this pipeline, please open an [issue](https://github.com/chriswyatt1/insectgenomeannotation/issues).

## Running in the background

Nextflow handles job submissions and supervises the running jobs. The Nextflow process must run until the pipeline is finished.

The Nextflow `-bg` flag launches Nextflow in the background, detached from your terminal so that the workflow does not stop if you log out of your session. The logs are saved to a file.

Alternatively, you can use `screen` / `tmux` or similar tool to create a detached session which you can log back into at a later time.
Some HPC setups also allow you to run nextflow within a cluster job submitted your job scheduler (from where it submits more jobs).

## Nextflow memory requirements

In some cases, the Nextflow Java virtual machines can start to request a large amount of memory.
We recommend adding the following line to your environment to limit this (typically in `~/.bashrc` or `~./bash_profile`):

```bash
NXF_OPTS='-Xms1g -Xmx4g'
```
