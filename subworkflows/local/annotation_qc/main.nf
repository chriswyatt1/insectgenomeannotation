//
// Check the gene models and completeness of genome annotations
//

include { AGAT_SPSTATISTICS             } from '../../../modules/nf-core/agat/spstatistics/main'
include { AGAT_SPKEEPLONGESTISOFORM     } from '../../../modules/nf-core/agat/spkeeplongestisoform/main'
include { AGAT_SPEXTRACTSEQUENCES       } from '../../../modules/nf-core/agat/spextractsequences/main'
include { GENEOVERLAPS                  } from '../../../modules/local/geneoverlaps/main'
include { GENESTRUCTURE                 } from '../../../modules/local/genestructure/main'
include { BUSCO_BUSCO as BUSCO_PROTEINS } from '../../../modules/nf-core/busco/busco/main'

workflow ANNOTATION_QC {

    take:
    ch_gff            // channel: [ val(meta), path(gff) ]
    ch_fasta          // channel: [ val(meta), path(fasta) ]; assemblies with the same meta as ch_gff
    ch_busco_db       // channel: path(busco_db); value channel, not used if val_skip_busco is true
    val_busco_lineage // string:  BUSCO lineage, such as 'insecta_odb12'
    val_skip_busco    // boolean: skip BUSCO

    main:
    def ch_multiqc_files = channel.empty()
    def ch_busco_summary = channel.empty()

    //
    // MODULE: Number and length of genes, transcripts, exons and introns
    //
    AGAT_SPSTATISTICS ( ch_gff )

    //
    // MODULE: Keep one transcript per gene, so that alternative transcripts don't look like duplicated genes
    //
    AGAT_SPKEEPLONGESTISOFORM ( ch_gff, [] )

    //
    // MODULE: Count genes that overlap, and genes with only one exon. Many of these can be a sign of a poor annotation
    //
    GENEOVERLAPS ( AGAT_SPKEEPLONGESTISOFORM.out.gff )
    GENESTRUCTURE ( AGAT_SPKEEPLONGESTISOFORM.out.gff.join(GENEOVERLAPS.out.overlap_counts) )

    //
    // MODULE: Translate the remaining transcripts
    //
    def ch_extract = AGAT_SPKEEPLONGESTISOFORM.out.gff
        .join(ch_fasta)
        .multiMap { meta, gff, fasta ->
            gff: [ meta, gff ]
            fasta: fasta
        }

    AGAT_SPEXTRACTSEQUENCES ( ch_extract.gff, ch_extract.fasta, [] )

    //
    // MODULE: Percentage of conserved genes found in the proteins
    //
    if (!val_skip_busco) {
        BUSCO_PROTEINS ( AGAT_SPEXTRACTSEQUENCES.out.fasta, 'proteins', val_busco_lineage, ch_busco_db, [], true )
        ch_busco_summary = BUSCO_PROTEINS.out.short_summaries_txt
        ch_multiqc_files = ch_multiqc_files.mix(ch_busco_summary.map { _meta, summary -> summary })
    }

    emit:
    stats         = AGAT_SPSTATISTICS.out.stats_txt   // channel: [ val(meta), path(txt) ]
    longest_gff   = AGAT_SPKEEPLONGESTISOFORM.out.gff // channel: [ val(meta), path(gff) ]
    proteins      = AGAT_SPEXTRACTSEQUENCES.out.fasta // channel: [ val(meta), path(fasta) ]
    structure     = GENESTRUCTURE.out.tsv             // channel: [ val(meta), path(tsv) ]
    busco_summary = ch_busco_summary                  // channel: [ val(meta), path(txt) ]
    multiqc_files = ch_multiqc_files                  // channel: path(file)
}
