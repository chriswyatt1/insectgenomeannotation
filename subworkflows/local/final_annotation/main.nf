//
// Remove predicted genes that are in the extra copies of duplicated regions
//

include { AGAT_CONVERTSPGXF2GXF                     } from '../../../modules/nf-core/agat/convertspgxf2gxf/main'
include { GAWK as GAWK_GENES                        } from '../../../modules/nf-core/gawk/main'
include { BEDTOOLS_INTERSECT as BEDTOOLS_DUPLICATES } from '../../../modules/nf-core/bedtools/intersect/main'
include { GAWK as GAWK_GENE_IDS                     } from '../../../modules/nf-core/gawk/main'
include { AGAT_SPFILTERFEATUREFROMKILLLIST          } from '../../../modules/nf-core/agat/spfilterfeaturefromkilllist/main'

workflow FINAL_ANNOTATION {

    take:
    ch_gff        // channel: [ val(meta), path(gff) ]; predicted genes
    ch_duplicates // channel: [ val(meta), path(bed) ]; copies of duplicated regions to ignore. Files can be empty

    main:

    //
    // MODULE: Write the genes in a standard format
    //
    AGAT_CONVERTSPGXF2GXF ( ch_gff )
    def ch_standard = AGAT_CONVERTSPGXF2GXF.out.output_gff

    //
    // MODULE: List the genes that are in the extra copies, for assemblies that have any
    //
    GAWK_GENES (
        ch_standard
            .join(ch_duplicates.filter { _meta, bed -> bed.size() > 0 })
            .map { meta, gff, _bed -> [ meta, gff, 'gff' ] },
        [],
        false
    )

    BEDTOOLS_DUPLICATES ( GAWK_GENES.out.output.join(ch_duplicates), [ [:], [] ], 'gff' )

    GAWK_GENE_IDS ( BEDTOOLS_DUPLICATES.out.intersect.map { meta, gff -> [ meta, gff, 'txt' ] }, [], false )

    //
    // MODULE: Remove those genes. This runs for every assembly, with an empty list if there is nothing to remove,
    // so that the final annotation always has the same name
    //
    def ch_remove = ch_standard
        .join(GAWK_GENE_IDS.out.output, remainder: true)
        .combine(channel.of('').collectFile(name: 'no_genes.txt'))
        .multiMap { meta, gff, ids, no_genes ->
            gff: [ meta, gff ]
            ids: ids ?: no_genes
        }

    AGAT_SPFILTERFEATUREFROMKILLLIST ( ch_remove.gff, ch_remove.ids, [] )

    emit:
    gff     = AGAT_SPFILTERFEATUREFROMKILLLIST.out.gff // channel: [ val(meta), path(gff) ]
    removed = GAWK_GENE_IDS.out.output                 // channel: [ val(meta), path(txt) ]; IDs of the removed genes. Only assemblies with duplicated regions
}
