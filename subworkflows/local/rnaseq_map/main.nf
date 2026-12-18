//
// Download, trim and map RNA-seq reads
//

include { FASTQ_DOWNLOAD_PREFETCH_FASTERQDUMP_SRATOOLS } from '../../nf-core/fastq_download_prefetch_fasterqdump_sratools/main'
include { TRIMMOMATIC                                  } from '../../../modules/nf-core/trimmomatic/main'
include { FASTQC                                       } from '../../../modules/nf-core/fastqc/main'
include { FASTQ_ALIGN_HISAT2                           } from '../../nf-core/fastq_align_hisat2/main'

workflow RNASEQ_MAP {

    take:
    ch_fastq // channel: [ val(meta), [ path(reads) ] ]; meta has id, genome and single_end
    ch_runs  // channel: [ val(meta), val(accession) ]; runs to download
    ch_index // channel: [ val(genome), path(index) ]; HISAT2 index of each genome

    main:

    //
    // SUBWORKFLOW: Download public runs
    //
    FASTQ_DOWNLOAD_PREFETCH_FASTERQDUMP_SRATOOLS ( ch_runs, [] )

    //
    // MODULE: Remove adapters and bases with a low quality
    //
    TRIMMOMATIC ( ch_fastq.mix(FASTQ_DOWNLOAD_PREFETCH_FASTERQDUMP_SRATOOLS.out.reads) )

    //
    // MODULE: Quality of the trimmed reads
    //
    FASTQC ( TRIMMOMATIC.out.trimmed_reads )

    //
    // SUBWORKFLOW: Map each library to its own genome, then sort and count the reads
    //
    def ch_align = TRIMMOMATIC.out.trimmed_reads
        .map { meta, reads -> [ meta.genome, meta, reads ] }
        .combine(ch_index, by: 0)
        .multiMap { genome, meta, reads, index ->
            reads: [ meta, reads ]
            index: [ [ id: genome ], index ]
        }

    FASTQ_ALIGN_HISAT2 (
        ch_align.reads,
        ch_align.index,
        [ [:], [] ],
        [ [:], [], [] ],
        false
    )

    emit:
    bam           = FASTQ_ALIGN_HISAT2.out.bam      // channel: [ val(meta), path(bam) ]
    flagstat      = FASTQ_ALIGN_HISAT2.out.flagstat // channel: [ val(meta), path(flagstat) ]
    summary       = FASTQ_ALIGN_HISAT2.out.summary  // channel: [ val(meta), path(log) ]
    multiqc_files = channel.empty()                 // channel: path(file)
        .mix(TRIMMOMATIC.out.out_log.map { _meta, log -> log })
        .mix(FASTQC.out.zip.map { _meta, zip -> zip }.flatten()) // paired-end libraries have two files
        .mix(FASTQ_ALIGN_HISAT2.out.summary.map { _meta, log -> log })
        .mix(FASTQ_ALIGN_HISAT2.out.flagstat.map { _meta, flagstat -> flagstat })
}
