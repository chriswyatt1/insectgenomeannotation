//
// Choose the RNA-seq libraries for each genome: the user's own, or public runs for the species
//

include { ENTREZDIRECT_RUNINFO as RUNINFO_GENUS     } from '../../../modules/local/entrezdirect/runinfo/main'
include { ENTREZDIRECT_RUNINFO as RUNINFO_ACCESSION } from '../../../modules/local/entrezdirect/runinfo/main'
include { SELECTRNASEQRUNS                          } from '../../../modules/local/selectrnaseqruns/main'

workflow RNASEQ_INPUT {

    take:
    ch_genomes            // channel: [ val(meta) ]; meta.species is optional
    ch_libraries          // channel: [ val(genome), [ path(reads) ], val(accession) ]; the user's own libraries, with reads or an accession
    val_skip_sra_search   // boolean: don't look for public runs
    val_add_public_rnaseq // boolean: also look for public runs for genomes that have their own libraries
    val_runs              // integer: number of public runs to use for each genome
    val_reserve_runs      // integer: number of public runs in each round of reserve runs
    val_reserve_rounds    // integer: number of rounds of reserve runs. 'original' only has one
    val_min_reads         // integer: skip public runs with fewer reads
    val_compat_mode       // string:  'standard' or 'original'

    main:

    //
    // The user's own libraries
    //
    def ch_own = ch_libraries.branch { _genome, reads, _accession ->
        fastq: reads
        accession: true
    }

    def ch_fastq = ch_own.fastq.map { genome, reads, _accession ->
        def name = reads[0].name.replaceFirst(/\.f(ast)?q\.gz$/, '').replaceFirst(/_R?1(_001)?$/, '')
        [ [ id: "${genome}.${name}", genome: genome, single_end: reads.size() == 1, role: 'annotation', round: 0, own: true ], reads ]
    }

    //
    // MODULE: Find out if the runs that the user chose exist and have short reads, and if they are single-end or paired-end
    //
    RUNINFO_ACCESSION (
        ch_own.accession
            .map { _genome, _reads, accession -> accession }
            .unique()
            .map { accession -> [ [ id: accession ], "${accession}[Accession]" ] }
    )

    def ch_own_runs = ch_own.accession
        .map { genome, _reads, accession -> [ accession, genome ] }
        .combine(
            RUNINFO_ACCESSION.out.csv
                .map { meta, csv -> [ meta.id, getChosenRun(meta.id, csv).LibraryLayout ] },
            by: 0
        )
        .map { accession, genome, layout ->
            [ [ id: "${genome}.${accession}", genome: genome, single_end: layout == 'SINGLE', role: 'annotation', round: 0, own: true ], accession ]
        }

    //
    // Genomes that need public runs: those with a species and no libraries of their own, unless the user wants both
    //
    def ch_to_search = channel.empty()
    if (!val_skip_sra_search) {
        ch_to_search = ch_genomes
            .filter { meta -> meta.species }
            .combine(ch_libraries.map { genome, _reads, _accession -> genome }.unique().toList().map { genomes -> [ genomes ] })
            .filter { meta, genomes -> val_add_public_rnaseq || !(meta.id in genomes) }
            .map { meta, _genomes -> [ meta.species.tokenize(' ')[0], meta ] }
    }

    //
    // MODULE: List the public RNA-seq runs of each genus
    //
    RUNINFO_GENUS (
        ch_to_search
            .map { genus, _meta -> genus }
            .unique()
            .map { genus -> [ [ id: genus ], "${genus}[Organism] AND biomol rna[Properties]" ] }
    )

    //
    // MODULE: Choose the best runs for each genome
    //
    SELECTRNASEQRUNS (
        ch_to_search
            .combine(RUNINFO_GENUS.out.csv.map { meta, csv -> [ meta.id, csv ] }, by: 0)
            .map { _genus, meta, csv -> [ meta, csv, meta.species ] },
        val_runs,
        val_reserve_runs,
        val_compat_mode == 'original' ? 1 : val_reserve_rounds,
        val_min_reads,
        val_compat_mode
    )

    def ch_public_runs = SELECTRNASEQRUNS.out.tsv
        .splitCsv(header: true, sep: '\t')
        .map { meta, run ->
            [ [ id: "${meta.id}.${run.Run}", genome: meta.id, single_end: run.LibraryLayout == 'SINGLE', role: run.role, round: run.round as Integer, own: false, other_species: otherSpecies(meta.species, run.ScientificName) ], run.Run ]
        }

    // A run that the user chose can also be one of the public runs, and should only be used once
    def ch_runs = ch_own_runs
        .mix(ch_public_runs)
        .map { meta, accession -> [ meta.id, meta, accession ] }
        .groupTuple()
        .map { _id, metas, accessions -> [ metas.find { meta -> meta.own } ?: metas[0], accessions[0] ] }

    emit:
    fastq    = ch_fastq                        // channel: [ val(meta), [ path(reads) ] ]; meta has id, genome, single_end, role, round and own
    runs     = ch_runs                         // channel: [ val(meta), val(accession) ]; role is 'annotation' or 'reserve', and round is 0 for annotation
    selected = SELECTRNASEQRUNS.out.tsv        // channel: [ val(meta), path(tsv) ]; public runs chosen for each genome
}

//
// Name of the species that a run is from, if it isn't the species of the genome. Subspecies are the same species
//
def otherSpecies(species, run_species) {
    return run_species && run_species.tokenize(' ').take(2) != species.tokenize(' ').take(2) ? run_species : null
}

//
// Find a run that the user chose in the table from NCBI. Stop if it doesn't exist, or has long reads, which the trimming
// and mapping steps can't use
//
def getChosenRun(accession, csv) {
    def long_read_platforms = [ PACBIO_SMRT: 'PacBio', OXFORD_NANOPORE: 'Oxford Nanopore' ]
    // The file is empty if the search found nothing
    def runs = csv.size() > 0 ? csv.splitCsv(header: true) : []
    def run = runs.find { row -> row.Run == accession }
    if (!run) {
        error("Run ${accession} in --rnaseq_input was not found in the NCBI Sequence Read Archive. Check the accession in the samplesheet.")
    }
    if (run.Platform in long_read_platforms.keySet()) {
        error("Run ${accession} in --rnaseq_input has ${long_read_platforms[run.Platform]} long reads, but this pipeline only supports short-read RNA-seq. Remove it from the samplesheet, or choose a short-read run instead.")
    }
    return run
}
