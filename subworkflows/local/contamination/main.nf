//
// Report sequences in genome assemblies that come from other organisms
//

include { FCSGX_RUNGX } from '../../../modules/nf-core/fcsgx/rungx/main'
include { TABLE_FCSGX } from '../../../modules/local/table/fcsgx/main'

workflow CONTAMINATION {

    take:
    ch_fasta          // channel: [ val(meta), path(fasta) ]; meta.taxid is optional
    ch_fcsgx_db       // channel: path(fcsgx_db); value channel
    val_default_taxid // integer: NCBI taxonomy ID for genomes without meta.taxid
    val_ramdisk       // string:  folder in memory to copy the database to, or [] to read it from disk

    main:

    //
    // MODULE: Compare each assembly with the FCS-GX database
    //
    FCSGX_RUNGX (
        ch_fasta.map { meta, fasta -> [ meta, meta.taxid ?: val_default_taxid, fasta ] },
        ch_fcsgx_db,
        val_ramdisk
    )

    //
    // MODULE: Percentage of each assembly that is contamination
    //
    def ch_reports = FCSGX_RUNGX.out.fcsgx_report
        .join(ch_fasta)
        .toSortedList { a, b -> a[0].id <=> b[0].id }
        .filter { entries -> entries }
        .map { entries ->
            [ [ id: 'fcsgx_contamination' ], entries.collect { entry -> entry[1] }, entries.collect { entry -> entry[2] } ]
        }

    TABLE_FCSGX ( ch_reports )

    emit:
    report        = FCSGX_RUNGX.out.fcsgx_report    // channel: [ val(meta), path(txt) ]
    taxonomy      = FCSGX_RUNGX.out.taxonomy_report // channel: [ val(meta), path(rpt) ]
    table         = TABLE_FCSGX.out.table           // channel: [ val(meta), path(tsv) ]
    multiqc_files = TABLE_FCSGX.out.table.map { _meta, table -> table } // channel: path(tsv)
}
