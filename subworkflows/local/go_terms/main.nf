//
// Find the GO terms of proteins with eggNOG-mapper, combine them with the ones from InterProScan, and count them
//

include { EGGNOG_DOWNLOAD } from '../../../modules/local/eggnog/download/main'
include { EGGNOGMAPPER    } from '../../../modules/nf-core/eggnogmapper/main'
include { GOSUMMARY       } from '../../../modules/local/gosummary/main'

workflow GO_TERMS {

    take:
    ch_proteins         // channel: [ val(meta), path(fasta) ]; one protein for each gene
    ch_interproscan     // channel: [ val(meta), path(tsv) ]; results of InterProScan, or [] if it is skipped. Can have more annotations
    val_skip_eggnog     // boolean: don't run eggNOG-mapper
    val_eggnog_db       // path:    folder with the eggNOG database, or null to download it
    val_skip_go_summary // boolean: don't count the genes that have each GO term
    val_go_obo          // path:    names of the GO terms; not used if val_skip_go_summary is true

    main:
    def ch_annotations = channel.empty()
    def ch_eggnog      = ch_proteins.map { meta, _fasta -> [ meta, [] ] }
    def ch_terms       = channel.empty()
    def ch_genes       = channel.empty()
    def ch_summary     = channel.empty()

    if (!val_skip_eggnog) {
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
        ch_annotations = EGGNOGMAPPER.out.annotations
        ch_eggnog      = ch_annotations
    }

    //
    // MODULE: Show which GO terms each gene has from which tool, and count them
    //
    if (!val_skip_go_summary) {
        GOSUMMARY ( ch_proteins.join(ch_eggnog).join(ch_interproscan), val_go_obo )
        ch_terms   = GOSUMMARY.out.terms
        ch_genes   = GOSUMMARY.out.genes
        ch_summary = GOSUMMARY.out.summary
    }

    emit:
    annotations = ch_annotations // channel: [ val(meta), path(annotations) ]; results of eggNOG-mapper
    terms       = ch_terms       // channel: [ val(meta), path(tsv) ]; number of genes with each GO term
    genes       = ch_genes       // channel: [ val(meta), path(tsv) ]; GO terms of each gene, and the tool that they come from
    summary     = ch_summary     // channel: [ val(meta), path(tsv) ]
}
