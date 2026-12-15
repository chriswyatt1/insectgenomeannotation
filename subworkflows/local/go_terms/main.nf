//
// Find the GO terms of proteins with eggNOG-mapper, and count them
//

include { EGGNOG_DOWNLOAD } from '../../../modules/local/eggnog/download/main'
include { EGGNOGMAPPER    } from '../../../modules/nf-core/eggnogmapper/main'
include { GOSUMMARY       } from '../../../modules/local/gosummary/main'

workflow GO_TERMS {

    take:
    ch_proteins         // channel: [ val(meta), path(fasta) ]; one protein for each gene
    val_eggnog_db       // path:    folder with the eggNOG database, or null to download it
    val_skip_go_summary // boolean: don't count the genes that have each GO term
    val_go_obo          // path:    names of the GO terms; not used if val_skip_go_summary is true

    main:
    def ch_terms   = channel.empty()
    def ch_summary = channel.empty()

    //
    // MODULE: Download the database, if there isn't a copy and there are proteins to search
    //
    def ch_eggnog_db = channel.value(val_eggnog_db)
    if (val_eggnog_db == null) {
        EGGNOG_DOWNLOAD ( ch_proteins.first().map { _meta, _fasta -> '5.0.2' } )
        ch_eggnog_db = EGGNOG_DOWNLOAD.out.db
    }

    //
    // MODULE: Find the orthologs of each protein, and take their GO terms and other functions
    //
    EGGNOGMAPPER (
        ch_proteins,
        ch_eggnog_db.map { db -> [ 'diamond', db.resolve('eggnog_proteins.dmnd') ] },
        ch_eggnog_db
    )

    //
    // MODULE: Count the genes that have each GO term
    //
    if (!val_skip_go_summary) {
        GOSUMMARY ( ch_proteins.join(EGGNOGMAPPER.out.annotations), val_go_obo )
        ch_terms   = GOSUMMARY.out.terms
        ch_summary = GOSUMMARY.out.summary
    }

    emit:
    annotations = EGGNOGMAPPER.out.annotations // channel: [ val(meta), path(annotations) ]
    terms       = ch_terms                     // channel: [ val(meta), path(tsv) ]
    summary     = ch_summary                   // channel: [ val(meta), path(tsv) ]
}
