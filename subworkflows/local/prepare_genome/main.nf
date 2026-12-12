//
// Uncompress and index the genome assemblies, and uncompress their annotations if supplied
//

include { GUNZIP as GUNZIP_FASTA } from '../../../modules/nf-core/gunzip/main'
include { GUNZIP as GUNZIP_GFF   } from '../../../modules/nf-core/gunzip/main'
include { SAMTOOLS_FAIDX         } from '../../../modules/nf-core/samtools/faidx/main'

workflow PREPARE_GENOME {

    take:
    ch_fasta // channel: [ val(meta), path(fasta) ]; optionally gzipped
    ch_gff   // channel: [ val(meta), path(gff) ]; optionally gzipped

    main:

    //
    // Uncompress the assemblies
    //
    def ch_fasta_branched = ch_fasta.branch { _meta, fasta ->
        gzipped: fasta.name.endsWith('.gz')
        plain: true
    }

    GUNZIP_FASTA ( ch_fasta_branched.gzipped )

    def ch_fasta_plain = ch_fasta_branched.plain.mix(GUNZIP_FASTA.out.gunzip)

    //
    // Uncompress the supplied annotations
    //
    def ch_gff_branched = ch_gff.branch { _meta, gff ->
        gzipped: gff.name.endsWith('.gz')
        plain: true
    }

    GUNZIP_GFF ( ch_gff_branched.gzipped )

    def ch_gff_plain = ch_gff_branched.plain.mix(GUNZIP_GFF.out.gunzip)

    //
    // Index the assemblies and list their sequence lengths
    //
    SAMTOOLS_FAIDX (
        ch_fasta_plain.map { meta, fasta -> [ meta, fasta, [] ] },
        true
    )

    emit:
    fasta = ch_fasta_plain           // channel: [ val(meta), path(fasta) ]
    gff   = ch_gff_plain             // channel: [ val(meta), path(gff) ]
    fai   = SAMTOOLS_FAIDX.out.fai   // channel: [ val(meta), path(fai) ]
    sizes = SAMTOOLS_FAIDX.out.sizes // channel: [ val(meta), path(sizes) ]
}
