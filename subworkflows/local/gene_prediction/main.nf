//
// Predict genes with BRAKER3, using proteins and, if there are any, RNA-seq alignments
//

include { GUNZIP as GUNZIP_PROTEINS } from '../../../modules/nf-core/gunzip/main'
include { BRAKER3                   } from '../../../modules/nf-core/braker3/main'

workflow GENE_PREDICTION {

    take:
    ch_fasta       // channel: [ val(meta), path(fasta) ]; soft-masked assemblies
    ch_bam         // channel: [ val(genome), [ path(bam) ] ]; genomes without RNA-seq are not in this channel
    val_protein_db // path:    proteins of related species in FASTA format, optionally gzipped

    main:

    //
    // MODULE: Uncompress the proteins
    //
    def ch_proteins = channel.value(val_protein_db)
    if (val_protein_db.name.endsWith('.gz')) {
        GUNZIP_PROTEINS ( [ [ id: 'proteins' ], val_protein_db ] )
        ch_proteins = GUNZIP_PROTEINS.out.gunzip.map { _meta, fasta -> fasta }.first()
    }

    //
    // MODULE: Predict genes. Genomes without RNA-seq only use proteins
    //
    def ch_braker = ch_fasta
        .map { meta, fasta -> [ meta.id, meta, fasta ] }
        .join(ch_bam, remainder: true)
        .multiMap { _genome, meta, fasta, bams ->
            fasta: [ meta, fasta ]
            bam: bams ?: []
        }

    BRAKER3 (
        ch_braker.fasta,
        ch_braker.bam,
        [],
        [],
        ch_proteins,
        []
    )

    emit:
    gtf      = BRAKER3.out.gtf  // channel: [ val(meta), path(gtf) ]
    gff3     = BRAKER3.out.gff3 // channel: [ val(meta), path(gff3) ]
    proteins = BRAKER3.out.aa   // channel: [ val(meta), path(fasta) ]
    cds      = BRAKER3.out.cds  // channel: [ val(meta), path(fasta) ]
}
