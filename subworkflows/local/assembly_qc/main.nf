//
// Check the contiguity and completeness of genome assemblies
//

include { QUAST                       } from '../../../modules/nf-core/quast/main'
include { BUSCO_BUSCO as BUSCO_GENOME } from '../../../modules/nf-core/busco/busco/main'

workflow ASSEMBLY_QC {

    take:
    ch_fasta          // channel: [ val(meta), path(fasta) ]
    ch_busco_db       // channel: path(busco_db); value channel, not used if val_skip_busco is true
    val_busco_lineage // string:  BUSCO lineage, such as 'insecta_odb12'
    val_skip_quast    // boolean: skip QUAST
    val_skip_busco    // boolean: skip BUSCO

    main:
    def ch_multiqc_files = channel.empty()
    def ch_quast_results = channel.empty()
    def ch_busco_summary = channel.empty()

    //
    // MODULE: Assembly size, N50 and other statistics
    //
    if (!val_skip_quast) {
        QUAST ( ch_fasta, [ [:], [] ], [ [:], [] ] )
        ch_quast_results = QUAST.out.results
        ch_multiqc_files = ch_multiqc_files.mix(ch_quast_results.map { _meta, results -> results })
    }

    //
    // MODULE: Percentage of conserved genes found in the assembly
    //
    if (!val_skip_busco) {
        BUSCO_GENOME ( ch_fasta, 'genome', val_busco_lineage, ch_busco_db, [], true )
        ch_busco_summary = BUSCO_GENOME.out.short_summaries_txt
        ch_multiqc_files = ch_multiqc_files.mix(ch_busco_summary.map { _meta, summary -> summary })
    }

    emit:
    quast_results = ch_quast_results // channel: [ val(meta), path(results) ]
    busco_summary = ch_busco_summary // channel: [ val(meta), path(txt) ]
    multiqc_files = ch_multiqc_files // channel: path(file)
}
