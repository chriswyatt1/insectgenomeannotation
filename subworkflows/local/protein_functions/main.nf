//
// Find the likely functions of predicted proteins, and add them to the annotation
//

include { AGAT_SPEXTRACTSEQUENCES as AGAT_ALL_PROTEINS   } from '../../../modules/nf-core/agat/spextractsequences/main'
include { BLAST_MAKEBLASTDB                              } from '../../../modules/nf-core/blast/makeblastdb/main'
include { BLAST_BLASTP                                   } from '../../../modules/nf-core/blast/blastp/main'
include { INTERPROSCAN_BATCHES as INTERPROSCAN_PREDICTED } from '../interproscan_batches/main'
include { AGAT_SPMANAGEFUNCTIONALANNOTATION              } from '../../../modules/local/agat/spmanagefunctionalannotation/main'
include { PROTEINFUNCTIONS                               } from '../../../modules/local/proteinfunctions/main'

workflow PROTEIN_FUNCTIONS {

    take:
    ch_gff                // channel: [ val(meta), path(gff) ]
    ch_fasta              // channel: [ val(meta), path(fasta) ]; assemblies with the same meta as ch_gff
    val_skip_swissprot    // boolean: don't compare the proteins with Swiss-Prot
    val_swissprot_db      // path:    FASTA file of Swiss-Prot; not used if val_skip_swissprot is true
    val_skip_interproscan // boolean: don't run InterProScan
    ch_interproscan_db    // channel: path(data); data folder of InterProScan, or [] for its own sample data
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
        BLAST_BLASTP ( ch_proteins, BLAST_MAKEBLASTDB.out.db, 'tsv' )
        ch_blast = BLAST_BLASTP.out.tsv
    }

    //
    // SUBWORKFLOW: Find protein domains and families
    //
    if (!val_skip_interproscan) {
        INTERPROSCAN_PREDICTED ( ch_proteins, ch_interproscan_db, val_batch_size )
        ch_interproscan = INTERPROSCAN_PREDICTED.out.tsv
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
