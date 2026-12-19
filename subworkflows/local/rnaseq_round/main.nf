//
// Download, trim and map one round of RNA-seq libraries, and decide which ones are good enough to use
//

include { FASTQ_DOWNLOAD_PREFETCH_FASTERQDUMP_SRATOOLS } from '../../nf-core/fastq_download_prefetch_fasterqdump_sratools/main'
include { TRIMMOMATIC                                  } from '../../../modules/nf-core/trimmomatic/main'
include { FASTQC                                       } from '../../../modules/nf-core/fastqc/main'
include { FASTQ_ALIGN_HISAT2                           } from '../../nf-core/fastq_align_hisat2/main'

workflow RNASEQ_ROUND {

    take:
    ch_fastq        // channel: [ val(meta), [ path(reads) ] ]; the user's own reads, always mapped
    ch_runs         // channel: [ val(meta), val(accession) ]; runs of this round. The user's own runs are always mapped
    ch_good         // channel: [ val(genome), val(count) ]; good libraries of each genome from earlier rounds
    ch_index        // channel: [ val(genome), path(index) ]; HISAT2 index of each genome
    val_runs        // integer: only map public runs for genomes with fewer good libraries than this
    val_min_reads   // integer: number of uniquely mapped reads that a public run needs
    val_compat_mode // string:  'standard' or 'original'

    main:

    //
    // Public runs are only needed for genomes with too few good libraries, or none.
    // This waits until the earlier rounds have finished for every genome
    //
    def ch_to_map = ch_runs
        .map { meta, accession -> [ meta.genome, [ meta, accession ] ] }
        .groupTuple()
        .join(ch_good, remainder: true)
        .filter { _genome, runs, _good -> runs }
        .flatMap { _genome, runs, good -> runs.findAll { run -> run[0].own || (good ?: 0) < val_runs } }

    //
    // SUBWORKFLOW: Download public runs
    //
    FASTQ_DOWNLOAD_PREFETCH_FASTERQDUMP_SRATOOLS ( ch_to_map, [] )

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

    def ch_libraries = FASTQ_ALIGN_HISAT2.out.bam
        .join(FASTQ_ALIGN_HISAT2.out.flagstat)
        .join(FASTQ_ALIGN_HISAT2.out.summary)
        .map { meta, bam, flagstat, summary -> checkLibrary(meta, bam, flagstat, summary, val_min_reads, val_compat_mode) }

    // Good libraries of each genome so far
    def ch_good_after = ch_good
        .mix(ch_libraries.filter { _meta, _bam, library -> library.used }.map { meta, _bam, _library -> [ meta.genome, 1 ] })
        .groupTuple()
        .map { genome, counts -> [ genome, counts.sum() ] }

    emit:
    libraries     = ch_libraries               // channel: [ val(meta), path(bam), val(library) ]; library has reads, unique_reads, enough_reads and used
    good          = ch_good_after              // channel: [ val(genome), val(count) ]; only genomes with good libraries
    multiqc_files = channel.empty()            // channel: path(file)
        .mix(TRIMMOMATIC.out.out_log.map { _meta, log -> log })
        .mix(FASTQC.out.zip.map { _meta, zip -> zip }.flatten()) // paired-end libraries have two files
        .mix(FASTQ_ALIGN_HISAT2.out.summary.map { _meta, log -> log })
        .mix(FASTQ_ALIGN_HISAT2.out.flagstat.map { _meta, flagstat -> flagstat })
}

//
// Count the mapped reads of a library, and decide if it can be used.
// A library needs enough reads that map to one place only. Libraries that the user chose only need one.
// With 'original', every library is used
//
def checkLibrary(meta, bam, flagstat, summary, min_reads, compat_mode) {
    def match = flagstat.text =~ /(\d+) \+ \d+ primary mapped/
    def reads = match ? match[0][1] as long : 0
    def unique_reads = uniqueReads(summary.text)
    def used = compat_mode == 'original' || unique_reads >= (meta.own ? 1 : min_reads)
    return [ meta, bam, [ reads: reads, unique_reads: unique_reads, enough_reads: unique_reads >= min_reads, used: used ] ]
}

//
// Number of reads that HISAT2 mapped to one place only. These get a mapping quality of 60.
// Both mates of a pair that maps once count, as do single reads and mates that map once on their own.
// Reads the summary made with --new-summary, and the standard one
//
def uniqueReads(text) {
    def pairs = sumMatches(text, [
        /Aligned concordantly 1 time: (\d+)/,
        /Aligned discordantly 1 time: (\d+)/,
        /(\d+) \([^)]*\) aligned concordantly exactly 1 time/,
        /(\d+) \([^)]*\) aligned discordantly 1 time/
    ])
    def single = sumMatches(text, [
        /Aligned 1 time: (\d+)/,
        /(\d+) \([^)]*\) aligned exactly 1 time/
    ])
    return 2 * pairs + single
}

//
// Add up the number captured by each pattern, or 0 if it isn't in the text
//
def sumMatches(text, patterns) {
    return patterns.sum { pattern ->
        def match = text =~ pattern
        match ? match[0][1] as long : 0
    }
}
