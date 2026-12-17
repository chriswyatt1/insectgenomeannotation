//
// Map the RNA-seq libraries of each genome, and choose which ones to use for gene prediction
//

include { HISAT2_BUILD                   } from '../../../modules/nf-core/hisat2/build/main'
include { RNASEQ_ROUND as RNASEQ_ROUND_0 } from '../rnaseq_round/main'
include { RNASEQ_ROUND as RNASEQ_ROUND_1 } from '../rnaseq_round/main'
include { RNASEQ_ROUND as RNASEQ_ROUND_2 } from '../rnaseq_round/main'
include { RNASEQ_ROUND as RNASEQ_ROUND_3 } from '../rnaseq_round/main'
include { RNASEQ_ROUND as RNASEQ_ROUND_4 } from '../rnaseq_round/main'
include { RNASEQ_ROUND as RNASEQ_ROUND_5 } from '../rnaseq_round/main'

workflow RNASEQ_EVIDENCE {

    take:
    ch_fasta        // channel: [ val(meta), path(fasta) ]
    ch_fastq        // channel: [ val(meta), [ path(reads) ] ]; meta has id, genome, single_end, role, round and own
    ch_runs         // channel: [ val(meta), val(accession) ]; runs to download. meta.round is 0 for the first choice, and 1 to 5 for reserve runs
    val_runs        // integer: use the next round of reserve runs if fewer libraries than this have enough reads
    val_min_reads   // integer: number of uniquely mapped reads that a public run needs
    val_compat_mode // string:  'standard' or 'original'

    main:

    //
    // MODULE: Index the genomes that have RNA-seq libraries
    //
    HISAT2_BUILD (
        ch_fasta
            .map { meta, fasta -> [ meta.id, meta, fasta ] }
            .join(ch_fastq.mix(ch_runs).map { meta, _reads -> meta.genome }.unique().map { genome -> [ genome ] })
            .map { _genome, meta, fasta -> [ meta, fasta, [], [] ] },
        []
    )
    def ch_index = HISAT2_BUILD.out.index.map { meta, index -> [ meta.id, index ] }

    //
    // SUBWORKFLOW: Map the first choice of libraries: the user's own, and the best public runs
    //
    RNASEQ_ROUND_0 (
        ch_fastq,
        ch_runs.filter { meta, _accession -> meta.round == 0 },
        channel.empty(),
        ch_index,
        val_runs,
        val_min_reads,
        val_compat_mode
    )

    //
    // SUBWORKFLOW: Up to five rounds of reserve runs. A round is only mapped for genomes that still have too few good
    // libraries, and starts when the round before it has finished for every genome
    //
    RNASEQ_ROUND_1 ( channel.empty(), ch_runs.filter { meta, _accession -> meta.round == 1 }, RNASEQ_ROUND_0.out.good, ch_index, val_runs, val_min_reads, val_compat_mode )
    RNASEQ_ROUND_2 ( channel.empty(), ch_runs.filter { meta, _accession -> meta.round == 2 }, RNASEQ_ROUND_1.out.good, ch_index, val_runs, val_min_reads, val_compat_mode )
    RNASEQ_ROUND_3 ( channel.empty(), ch_runs.filter { meta, _accession -> meta.round == 3 }, RNASEQ_ROUND_2.out.good, ch_index, val_runs, val_min_reads, val_compat_mode )
    RNASEQ_ROUND_4 ( channel.empty(), ch_runs.filter { meta, _accession -> meta.round == 4 }, RNASEQ_ROUND_3.out.good, ch_index, val_runs, val_min_reads, val_compat_mode )
    RNASEQ_ROUND_5 ( channel.empty(), ch_runs.filter { meta, _accession -> meta.round == 5 }, RNASEQ_ROUND_4.out.good, ch_index, val_runs, val_min_reads, val_compat_mode )

    def ch_libraries = RNASEQ_ROUND_0.out.libraries.mix(
        RNASEQ_ROUND_1.out.libraries,
        RNASEQ_ROUND_2.out.libraries,
        RNASEQ_ROUND_3.out.libraries,
        RNASEQ_ROUND_4.out.libraries,
        RNASEQ_ROUND_5.out.libraries
    )

    emit:
    bam           = ch_libraries // channel: [ val(genome), [ path(bam) ] ]; only genomes with good libraries
        .filter { _meta, _bam, library -> library.used }
        .map { meta, bam, _library -> [ meta.genome, bam ] }
        .groupTuple(sort: { a, b -> a.name <=> b.name })
    libraries     = ch_libraries.map { meta, _bam, library -> [ meta, library ] } // channel: [ val(meta), val(library) ]; library has reads, unique_reads and used
    multiqc_files = RNASEQ_ROUND_0.out.multiqc_files.mix( // channel: path(file)
        RNASEQ_ROUND_1.out.multiqc_files,
        RNASEQ_ROUND_2.out.multiqc_files,
        RNASEQ_ROUND_3.out.multiqc_files,
        RNASEQ_ROUND_4.out.multiqc_files,
        RNASEQ_ROUND_5.out.multiqc_files
    )
}
