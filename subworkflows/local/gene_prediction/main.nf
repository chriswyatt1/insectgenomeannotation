//
// Predict genes with BRAKER3, using proteins and, if there are any, RNA-seq alignments
//

include { GUNZIP as GUNZIP_PROTEINS } from '../../../modules/nf-core/gunzip/main'
include { PROTHINT                  } from '../../../modules/local/prothint/main'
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
    // Genomes with RNA-seq use the alignments and the proteins. The others only use the proteins
    //
    def ch_genomes = ch_fasta
        .map { meta, fasta -> [ meta.id, meta, fasta ] }
        .join(ch_bam, remainder: true)
        .branch { _genome, meta, fasta, bams ->
            rnaseq: bams
                return [ meta, fasta, bams ]
            proteins_only: true
                return [ meta, fasta ]
        }

    //
    // MODULE: Align the proteins to genomes without RNA-seq. This uses more sensitive settings than BRAKER3 does by itself
    //
    PROTHINT ( ch_genomes.proteins_only, ch_proteins )

    //
    // MODULE: Predict genes
    //
    def ch_braker = ch_genomes.rnaseq
        .combine(ch_proteins)
        .map { meta, fasta, bams, proteins -> [ meta, fasta, bams, proteins, [] ] }
        .mix(
            ch_genomes.proteins_only
                .join(PROTHINT.out.hints)
                .map { meta, fasta, hints -> [ meta, fasta, [], [], hints ] }
        )
        .multiMap { meta, fasta, bams, proteins, hints ->
            fasta: [ meta, fasta ]
            bam: bams
            proteins: proteins
            hints: hints
        }

    BRAKER3 (
        ch_braker.fasta,
        ch_braker.bam,
        [],
        [],
        ch_braker.proteins,
        ch_braker.hints
    )

    emit:
    gtf      = BRAKER3.out.gtf  // channel: [ val(meta), path(gtf) ]
    gff3     = BRAKER3.out.gff3 // channel: [ val(meta), path(gff3) ]
    proteins = BRAKER3.out.aa   // channel: [ val(meta), path(fasta) ]
    cds      = BRAKER3.out.cds  // channel: [ val(meta), path(fasta) ]
}
