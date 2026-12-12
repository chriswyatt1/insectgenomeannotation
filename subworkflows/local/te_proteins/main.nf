//
// Remove proteins that come from transposable elements, and check the completeness of the rest
//

include { BEDTOOLS_INTERSECT as BEDTOOLS_NOT_TES } from '../../../modules/nf-core/bedtools/intersect/main'
include { TEPROTEINS                             } from '../../../modules/local/teproteins/main'
include { BUSCO_BUSCO as BUSCO_NOT_TES           } from '../../../modules/nf-core/busco/busco/main'

workflow TE_PROTEINS {

    take:
    ch_gff            // channel: [ val(meta), path(gff) ]; annotation with one transcript per gene
    ch_proteins       // channel: [ val(meta), path(fasta) ]; proteins of the same transcripts
    ch_te_gff         // channel: [ val(meta), path(gff) ]; transposable elements
    val_compat_mode   // string:  'standard' or 'original'
    ch_busco_db       // channel: path(busco_db); value channel, not used if val_skip_busco is true
    val_busco_lineage // string:  BUSCO lineage, such as 'insecta_odb12'
    val_skip_busco    // boolean: skip BUSCO

    main:
    def ch_multiqc_files = channel.empty()
    def ch_busco_summary = channel.empty()

    //
    // MODULE: Keep the parts of the annotation that don't match a transposable element
    //
    BEDTOOLS_NOT_TES ( ch_gff.join(ch_te_gff), [ [:], [] ], 'gff' )

    //
    // MODULE: Keep the proteins of the transcripts that are left
    //
    TEPROTEINS ( BEDTOOLS_NOT_TES.out.intersect.join(ch_proteins), val_compat_mode )

    //
    // MODULE: Completeness without proteins from transposable elements. It should be nearly the same
    //
    if (!val_skip_busco) {
        BUSCO_NOT_TES ( TEPROTEINS.out.fasta, 'proteins', val_busco_lineage, ch_busco_db, [], true )
        ch_busco_summary = BUSCO_NOT_TES.out.short_summaries_txt
        ch_multiqc_files = ch_multiqc_files.mix(ch_busco_summary.map { _meta, summary -> summary })
    }

    emit:
    proteins      = TEPROTEINS.out.fasta   // channel: [ val(meta), path(fasta) ]
    removed       = TEPROTEINS.out.removed // channel: [ val(meta), path(tsv) ]
    busco_summary = ch_busco_summary       // channel: [ val(meta), path(txt) ]
    multiqc_files = ch_multiqc_files       // channel: path(file)
}
