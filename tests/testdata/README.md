# Test data

## Small test set

`samplesheet.csv` is used by `-profile test` and by the CI tests. It has 150 kb from each of two bee genomes, so that tests are quick.

| File                    | Species             | RefSeq assembly   | Region                        |
| ----------------------- | ------------------- | ----------------- | ----------------------------- |
| `apis_mellifera.fna.gz` | _Apis mellifera_    | `GCF_003254395.2` | `NC_037641.1:5594732-5744731` |
| `bombus_terrestris.fna` | _Bombus terrestris_ | `GCF_910591885.1` | `NC_063271.1:7056361-7206360` |

The regions were chosen because they contain conserved genes. With `eukaryota_odb12`, BUSCO finds 2 of its 129 genes in the _Apis mellifera_ region and 3 in the _Bombus terrestris_ region.

`apis_mellifera.gff.gz` has the 18 RefSeq genes that lie completely inside the region, with coordinates counted from its start.

The two samples are deliberately different. _Apis mellifera_ has gzipped files and an annotation, and _Bombus terrestris_ has an uncompressed genome and no annotation.

## Genome with duplicated regions

`duplicated_regions.fna.gz` is made from pieces of the two regions above. It has three duplicates of 30 kb, where the second copy (marked `'`) has 1% of its bases changed at random.

| Sequence   | Contents                     |
| ---------- | ---------------------------- |
| `contig_1` | A, B, C, A'                  |
| `contig_2` | B', 10 kb that is not copied |
| `contig_3` | C'                           |

## Repeat library

`repeat_library.fa` has two made-up repeats, which are pieces of the test regions with 2% of their bases changed at random:

- `test_repeat_1` is the _Apis mellifera_ transcript `rna-XM_026440069.1`. Its protein should be removed as if it came from a transposable element.
- `test_repeat_2` is 1,500 bp of the _Bombus terrestris_ region, starting at position 100,001.

## RNA-seq reads

`apis_rnaseq_1.fastq.gz` and `apis_rnaseq_2.fastq.gz` are 4,000 simulated read pairs of 2 x 100 bp, from the _Apis mellifera_ transcripts in `apis_mellifera.gff.gz`. They are stranded, with the first read on the opposite strand to the gene. `samplesheet_rnaseq.csv` links them to the genome.

## Proteins

`proteins.fasta.gz` has the proteins of the 17 protein-coding genes in `apis_mellifera.gff.gz`. It is only used to check that gene prediction is connected, and is much too small for BRAKER3.

`swissprot.fasta` has eight proteins from Swiss-Prot (release 2026_04) that are similar to those of genes in `apis_mellifera.gff.gz`. [UniProt](https://www.uniprot.org/help/license) makes them available under the [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) licence.

## eggNOG database

`eggnog/` is a very small database in the format of eggNOG 5.0.2, for eggNOG-mapper. It doesn't have any data from eggNOG. Its proteins are those in `swissprot.fasta`, with the GO terms and evidence codes that they had in UniProt in December 2026. Each protein is in its own made-up orthologous group (`TEST1` to `TEST8`).

- `eggnog.db`: GO terms and descriptions, as an SQLite database.
- `eggnog_proteins.dmnd`: The proteins, as a DIAMOND database.

`go.obo` has the names of these GO terms, from the [Gene Ontology](https://geneontology.org/docs/go-citation-policy/) (release 2026-07-26, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)).

## Full-size test set

`samplesheet_full.csv` is used by `-profile test_full`. It links to the complete assemblies and annotations at NCBI, and is meant for checks on an HPC before a release.
