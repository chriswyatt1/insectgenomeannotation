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

    //
    // If a genome still has too few good libraries, use all of them
    //
    def ch_chosen = ch_libraries
        .map { meta, bam, library -> [ meta.genome, [ meta, bam, library ] ] }
        .groupTuple()
        .flatMap { _genome, libraries -> chooseLibraries(libraries, val_runs) }

    //
    // How much evidence each genome has. Genomes without any RNA-seq are included
    //
    def ch_evidence = ch_fasta
        .map { meta, _fasta -> [ meta.id, true ] }
        .join(ch_runs.map { meta, accession -> [ meta.genome, accession ] }.groupTuple(), remainder: true)
        .join(ch_chosen.map { meta, _bam, library -> [ meta.genome, [ meta, library ] ] }.groupTuple(), remainder: true)
        .map { genome, _in_samplesheet, runs, libraries -> describeEvidence(genome, (runs ?: []).size(), libraries ?: [], val_runs) }

    emit:
    bam           = ch_chosen // channel: [ val(genome), [ path(bam) ] ]; only genomes with libraries that are used
        .filter { _meta, _bam, library -> library.used }
        .map { meta, bam, _library -> [ meta.genome, bam ] }
        .groupTuple(sort: { a, b -> a.name <=> b.name })
    libraries     = ch_chosen.map { meta, _bam, library -> [ meta, library ] } // channel: [ val(meta), val(library) ]; library has reads, unique_reads, enough_reads and used
    evidence      = ch_evidence // channel: val(evidence); one for each genome, from describeEvidence()
    multiqc_files = RNASEQ_ROUND_0.out.multiqc_files.mix( // channel: path(file)
        RNASEQ_ROUND_1.out.multiqc_files,
        RNASEQ_ROUND_2.out.multiqc_files,
        RNASEQ_ROUND_3.out.multiqc_files,
        RNASEQ_ROUND_4.out.multiqc_files,
        RNASEQ_ROUND_5.out.multiqc_files
    )
}

//
// Use the libraries with enough reads. If there are fewer of them than 'runs', use every library with reads that map to one
// place only, as a little RNA-seq is better than none
//
def chooseLibraries(libraries, runs) {
    def enough = libraries.count { entry -> entry[2].used } >= runs
    return libraries.collect { entry ->
        def library = entry[2]
        [ entry[0], entry[1], library + [ used: library.used || (!enough && library.unique_reads > 0) ] ]
    }
}

//
// Describe the evidence for the genes of a genome, so that genomes with less evidence than the others are easy to see.
// MultiQC removes commas from text, so there are none in the labels and notes.
// 'full' is true if the genome has as many good libraries as it should: 'runs' public ones, or one if the user chose them
//
def describeEvidence(genome, n_runs, libraries, runs) {
    def used = libraries.findAll { entry -> entry[1].used }
    def enough = used.count { entry -> entry[1].enough_reads }
    def wanted = libraries.any { entry -> entry[0].own } ? 1 : runs
    def other_species = used.collect { entry -> entry[0].other_species }.findAll { species -> species }.unique().sort()

    def label = 'RNA-seq and proteins'
    def notes = []
    if (!used) {
        label = 'Proteins only'
        notes << (libraries ? 'no reads of its RNA-seq libraries map to one place' : n_runs ? "none of its ${n_runs} RNA-seq runs could be used" : 'no RNA-seq found')
    } else {
        if (enough < wanted) {
            label = 'Little RNA-seq and proteins'
            notes << "${enough} of the ${wanted} libraries it needs ${enough == 1 ? 'has' : 'have'} enough reads so all ${used.size()} are used"
        }
        if (other_species) {
            label = enough < wanted ? 'Little RNA-seq of another species and proteins' : 'RNA-seq of another species and proteins'
            notes << "RNA-seq is from ${other_species.join(' and ')}"
        }
    }
    return [
        genome: genome,
        label: label,
        full: label == 'RNA-seq and proteins',
        libraries: used.size(),
        enough_reads: enough,
        unique_reads: used.sum(0L) { entry -> entry[1].unique_reads },
        public_runs: libraries.any { entry -> !entry[0].own },
        note: notes.join('; ')
    ]
}
