//
// Find the likely functions of predicted proteins, and add them to the annotation
//

include { AGAT_SPEXTRACTSEQUENCES as AGAT_ALL_PROTEINS } from '../../../modules/nf-core/agat/spextractsequences/main'
include { BLAST_MAKEBLASTDB                            } from '../../../modules/nf-core/blast/makeblastdb/main'
include { BLAST_BLASTP                                 } from '../../../modules/nf-core/blast/blastp/main'
include { INTERPROSCAN_DOWNLOAD                        } from '../../../modules/local/interproscan/download/main'
include { INTERPROSCAN                                 } from '../../../modules/nf-core/interproscan/main'
include { FIND_CONCATENATE as JOIN_INTERPROSCAN        } from '../../../modules/nf-core/find/concatenate/main'
include { AGAT_SPMANAGEFUNCTIONALANNOTATION            } from '../../../modules/local/agat/spmanagefunctionalannotation/main'
include { PROTEINFUNCTIONS                             } from '../../../modules/local/proteinfunctions/main'

workflow PROTEIN_FUNCTIONS {

    take:
    ch_gff                // channel: [ val(meta), path(gff) ]
    ch_fasta              // channel: [ val(meta), path(fasta) ]; assemblies with the same meta as ch_gff
    val_skip_swissprot    // boolean: don't compare the proteins with Swiss-Prot
    val_swissprot_db      // path:    FASTA file of Swiss-Prot; not used if val_skip_swissprot is true
    val_skip_interproscan // boolean: don't run InterProScan
    val_interproscan_db   // path:    data folder of InterProScan, [] for its own sample data, or null to download it
    val_batch_size        // integer: number of proteins in each InterProScan task

    main:
    def ch_blast        = ch_gff.map { meta, _gff -> [ meta, [] ] }
    def ch_interproscan = ch_gff.map { meta, _gff -> [ meta, [] ] }

    //
    // MODULE: Translate every transcript, as AGAT calls transcripts without a match 'hypothetical protein'
    //
    def ch_extract = ch_gff
        .join(ch_fasta)
        .multiMap { meta, gff, fasta ->
            gff: [ meta, gff ]
            fasta: fasta
        }

    AGAT_ALL_PROTEINS ( ch_extract.gff, ch_extract.fasta, [] )
    def ch_proteins = AGAT_ALL_PROTEINS.out.fasta

    //
    // MODULE: Find similar proteins in Swiss-Prot
    //
    if (!val_skip_swissprot) {
        BLAST_MAKEBLASTDB ( channel.value([ [ id: 'swissprot' ], val_swissprot_db ]), [] )
        BLAST_BLASTP ( ch_proteins, BLAST_MAKEBLASTDB.out.db.first(), 'tsv' )
        ch_blast = BLAST_BLASTP.out.tsv
    }

    //
    // MODULE: Find protein domains and families. InterProScan only uses one CPU, so run it on batches of proteins
    //
    if (!val_skip_interproscan) {
        def ch_interproscan_db = channel.value(val_interproscan_db)
        if (val_interproscan_db == null) {
            INTERPROSCAN_DOWNLOAD ( '5.59-91.0' )
            ch_interproscan_db = INTERPROSCAN_DOWNLOAD.out.db.first()
        }

        // A stub run makes empty files, which can't be split
        def ch_to_split = ch_proteins.branch { _meta, proteins ->
            empty: proteins.size() == 0
            proteins: true
        }

        def ch_batches = ch_to_split.proteins
            .map { meta, proteins -> [ meta, Math.ceil(proteins.countFasta() / val_batch_size) as int, proteins ] }
            .splitFasta(by: val_batch_size, file: true, elem: 2)
            .map { meta, batches, proteins -> [ [ id: "${meta.id}.${proteins.baseName.tokenize('.').last()}", genome: meta, batches: batches ], proteins ] }
            .mix(ch_to_split.empty.map { meta, proteins -> [ [ id: "${meta.id}.1", genome: meta, batches: 1 ], proteins ] })

        INTERPROSCAN ( ch_batches, ch_interproscan_db )

        JOIN_INTERPROSCAN (
            INTERPROSCAN.out.tsv
                .map { meta, tsv -> [ groupKey(meta.genome, meta.batches), tsv ] }
                .groupTuple(sort: { a, b -> a.name <=> b.name })
                .map { key, tsvs -> [ key.target, tsvs ] }
        )
        ch_interproscan = JOIN_INTERPROSCAN.out.file_out
    }

    //
    // MODULE: Add the functions to the annotation
    //
    AGAT_SPMANAGEFUNCTIONALANNOTATION (
        ch_gff.join(ch_blast).join(ch_interproscan),
        val_skip_swissprot ? [] : val_swissprot_db
    )

    //
    // MODULE: Count the genes that have a likely function
    //
    PROTEINFUNCTIONS ( ch_proteins.join(ch_blast).join(ch_interproscan) )

    emit:
    gff          = AGAT_SPMANAGEFUNCTIONALANNOTATION.out.gff // channel: [ val(meta), path(gff) ]
    proteins     = ch_proteins                               // channel: [ val(meta), path(fasta) ]; every transcript
    blast        = ch_blast                                  // channel: [ val(meta), path(tsv) ]; [] if skipped
    interproscan = ch_interproscan                           // channel: [ val(meta), path(tsv) ]; [] if skipped
    summary      = PROTEINFUNCTIONS.out.tsv                  // channel: [ val(meta), path(tsv) ]
}
