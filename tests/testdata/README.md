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

## Full-size test set

`samplesheet_full.csv` is used by `-profile test_full`. It links to the complete assemblies and annotations at NCBI, and is meant for checks on an HPC before a release.
