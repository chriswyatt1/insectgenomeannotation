//
// Find long regions that are present twice in genome assemblies, and check that little is lost without them
//

include { MINIMAP2_ALIGN as MINIMAP2_SELF       } from '../../../modules/nf-core/minimap2/align/main'
include { DUPLICATEDREGIONS                     } from '../../../modules/local/duplicatedregions/main'
include { BEDTOOLS_MASKFASTA as HIDE_DUPLICATES } from '../../../modules/nf-core/bedtools/maskfasta/main'
include { BUSCO_BUSCO as BUSCO_DUPLICATES       } from '../../../modules/nf-core/busco/busco/main'

workflow DUPLICATED_REGIONS {

    take:
    ch_fasta          // channel: [ val(meta), path(fasta) ]
    val_min_length    // integer: only report duplicates where both copies are longer than this
    val_compat_mode   // string:  'standard' or 'original'
    ch_busco_db       // channel: path(busco_db); value channel, not used if val_skip_busco is true
    val_busco_lineage // string:  BUSCO lineage, such as 'insecta_odb12'
    val_skip_busco    // boolean: skip BUSCO

    main:
    def ch_multiqc_files = channel.empty()
    def ch_busco_summary = channel.empty()

    //
    // MODULE: Align each assembly with itself
    //
    MINIMAP2_SELF ( ch_fasta, [ [:], [] ], false, '', false, false )

    //
    // MODULE: Choose which copy of each duplicated region to ignore
    //
    DUPLICATEDREGIONS ( MINIMAP2_SELF.out.paf, val_min_length, val_compat_mode )

    //
    // MODULE: Replace those copies with Ns. Assemblies without duplicates don't need this
    //
    def ch_mask = DUPLICATEDREGIONS.out.bed
        .filter { _meta, bed -> bed.size() > 0 }
        .join(ch_fasta)
        .multiMap { meta, bed, fasta ->
            bed: [ meta, bed ]
            fasta: fasta
        }

    HIDE_DUPLICATES ( ch_mask.bed, ch_mask.fasta )

    //
    // MODULE: Completeness without the duplicates. It should have fewer duplicated genes and no more missing ones
    //
    if (!val_skip_busco) {
        BUSCO_DUPLICATES ( HIDE_DUPLICATES.out.fasta, 'genome', val_busco_lineage, ch_busco_db, [], true )
        ch_busco_summary = BUSCO_DUPLICATES.out.short_summaries_txt
        ch_multiqc_files = ch_multiqc_files.mix(ch_busco_summary.map { _meta, summary -> summary })
    }

    emit:
    bed           = DUPLICATEDREGIONS.out.bed    // channel: [ val(meta), path(bed) ]; empty file if there are no duplicates
    tsv           = DUPLICATEDREGIONS.out.tsv    // channel: [ val(meta), path(tsv) ]
    masked        = HIDE_DUPLICATES.out.fasta // channel: [ val(meta), path(fasta) ]; only assemblies with duplicates
    busco_summary = ch_busco_summary             // channel: [ val(meta), path(txt) ]
    multiqc_files = ch_multiqc_files             // channel: path(file)
}
