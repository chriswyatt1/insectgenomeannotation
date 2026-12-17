//
// Map the RNA-seq libraries of each genome, and choose which ones to use for gene prediction
//

include { HISAT2_BUILD                     } from '../../../modules/nf-core/hisat2/build/main'
include { RNASEQ_MAP                       } from '../rnaseq_map/main'
include { RNASEQ_MAP as RNASEQ_MAP_RESERVE } from '../rnaseq_map/main'

workflow RNASEQ_EVIDENCE {

    take:
    ch_fasta        // channel: [ val(meta), path(fasta) ]
    ch_fastq        // channel: [ val(meta), [ path(reads) ] ]; meta has id, genome, single_end, role and own
    ch_runs         // channel: [ val(meta), val(accession) ]; runs to download
    val_runs        // integer: use the reserve runs if fewer libraries than this have enough reads
    val_min_reads   // integer: number of uniquely mapped reads that a public run needs
    val_compat_mode // string:  'standard' or 'original'

    main:
    def ch_runs_by_role = ch_runs.branch { meta, _accession ->
        reserve: meta.role == 'reserve'
        annotation: true
    }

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
    // SUBWORKFLOW: Map the first choice of libraries
    //
    RNASEQ_MAP ( ch_fastq, ch_runs_by_role.annotation, ch_index )

    def ch_first = RNASEQ_MAP.out.bam
        .join(RNASEQ_MAP.out.flagstat)
        .join(RNASEQ_MAP.out.summary)
        .map { meta, bam, flagstat, summary -> checkLibrary(meta, bam, flagstat, summary, val_min_reads, val_compat_mode) }

    //
    // Genomes that have too few good libraries, or none, also need their reserve runs.
    // This waits until the first libraries of every genome are mapped
    //
    def ch_reserve = ch_runs_by_role.reserve
        .map { meta, accession -> [ meta.genome, [ meta, accession ] ] }
        .groupTuple()
        .join(
            ch_first
                .filter { _meta, _bam, library -> library.used }
                .map { meta, _bam, _library -> [ meta.genome, 1 ] }
                .groupTuple(),
            remainder: true
        )
        .filter { _genome, runs, good -> runs && (good ?: []).size() < val_runs }
        .flatMap { _genome, runs, _good -> runs }

    //
    // SUBWORKFLOW: Map the reserve runs
    //
    RNASEQ_MAP_RESERVE ( channel.empty(), ch_reserve, ch_index )

    def ch_libraries = ch_first.mix(
        RNASEQ_MAP_RESERVE.out.bam
            .join(RNASEQ_MAP_RESERVE.out.flagstat)
            .join(RNASEQ_MAP_RESERVE.out.summary)
            .map { meta, bam, flagstat, summary -> checkLibrary(meta, bam, flagstat, summary, val_min_reads, val_compat_mode) }
    )

    emit:
    bam           = ch_libraries                            // channel: [ val(genome), [ path(bam) ] ]; only genomes with good libraries
        .filter { _meta, _bam, library -> library.used }
        .map { meta, bam, _library -> [ meta.genome, bam ] }
        .groupTuple(sort: { a, b -> a.name <=> b.name })
    libraries     = ch_libraries.map { meta, _bam, library -> [ meta, library ] } // channel: [ val(meta), val(library) ]; library has reads, unique_reads and used
    multiqc_files = RNASEQ_MAP.out.multiqc_files.mix(RNASEQ_MAP_RESERVE.out.multiqc_files) // channel: path(file)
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
    return [ meta, bam, [ reads: reads, unique_reads: unique_reads, used: used ] ]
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
