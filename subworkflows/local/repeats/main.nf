//
// Find repeats in genome assemblies, and soft-mask them
//

include { SEQKIT_SEQ as SEQKIT_UNMASK              } from '../../../modules/nf-core/seqkit/seq/main'
include { SEQUENCENAMES_SHORTEN as SHORTEN_REPEATS } from '../../../modules/local/sequencenames/shorten/main'
include { HITE                                     } from '../../../modules/local/hite/main'
include { REPEATMODELER_BUILDDATABASE              } from '../../../modules/nf-core/repeatmodeler/builddatabase/main'
include { REPEATMODELER_REPEATMODELER              } from '../../../modules/nf-core/repeatmodeler/repeatmodeler/main'
include { FIND_CONCATENATE as JOIN_TE_LIBRARIES    } from '../../../modules/nf-core/find/concatenate/main'
include { REPEATMASKER_REPEATMASKER                } from '../../../modules/nf-core/repeatmasker/repeatmasker/main'
include { SEQUENCENAMES_RESTORE as RESTORE_REPEATS } from '../../../modules/local/sequencenames/restore/main'
include { GAWK as GAWK_TES                         } from '../../../modules/nf-core/gawk/main'
include { GAWK as GAWK_LONG_TES                    } from '../../../modules/nf-core/gawk/main'
include { BEDTOOLS_MASKFASTA as SOFTMASK           } from '../../../modules/nf-core/bedtools/maskfasta/main'
include { TABLE_TE                                 } from '../../../modules/local/table/te/main'

workflow REPEATS {

    take:
    ch_fasta        // channel: [ val(meta), path(fasta) ]
    val_te_tool     // string:  'hite', 'repeatmodeler' or 'repeatmasker'
    val_te_library  // path:    FASTA file of known repeats, or []. Needed for 'repeatmasker'
    val_compat_mode // string:  'standard' or 'original'

    main:
    def ch_genome  = ch_fasta
    def ch_results = channel.empty()
    def ch_tbl     = channel.empty()
    def ch_library = channel.empty()

    //
    // MODULE: Remove any masking that the assembly already has, so that only repeats found here are masked
    //
    if (val_compat_mode == 'standard') {
        SEQKIT_UNMASK ( ch_fasta )
        ch_genome = SEQKIT_UNMASK.out.fastx
    }

    //
    // MODULE: Use short sequence names if the assembly has names that these tools can't use, such as very long ones
    //
    SHORTEN_REPEATS ( ch_genome )
    def ch_short = SHORTEN_REPEATS.out.fasta

    if (val_te_tool == 'hite') {
        //
        // MODULE: Find repeats with HiTE
        //
        HITE ( ch_short, val_te_library )
        ch_results = HITE.out.gff
        ch_tbl     = HITE.out.tbl
        ch_library = HITE.out.library
    } else {
        //
        // MODULE: Make a library of the repeats in each assembly, and add the known repeats
        //
        if (val_te_tool == 'repeatmodeler') {
            REPEATMODELER_BUILDDATABASE ( ch_short )
            REPEATMODELER_REPEATMODELER ( REPEATMODELER_BUILDDATABASE.out.db )
            ch_library = REPEATMODELER_REPEATMODELER.out.fasta
            if (val_te_library) {
                JOIN_TE_LIBRARIES ( ch_library.map { meta, library -> [ meta, [ library, val_te_library ] ] } )
                ch_library = JOIN_TE_LIBRARIES.out.file_out
            }
        } else {
            ch_library = ch_short.map { meta, _fasta -> [ meta, val_te_library ] }
        }

        //
        // MODULE: Find and mask the repeats in the library
        //
        def ch_repeatmasker = ch_short
            .join(ch_library)
            .multiMap { meta, fasta, library ->
                fasta: [ meta, fasta ]
                library: library
            }

        REPEATMASKER_REPEATMASKER ( ch_repeatmasker.fasta, ch_repeatmasker.library )
        ch_results = REPEATMASKER_REPEATMASKER.out.masked
            .join(REPEATMASKER_REPEATMASKER.out.out)
            .join(REPEATMASKER_REPEATMASKER.out.gff, remainder: true)
            .map { meta, masked, out, gff -> [ meta, [ masked, out, gff ].findAll { file -> file } ] }
        ch_tbl     = REPEATMASKER_REPEATMASKER.out.tbl
    }

    //
    // MODULE: Put the original sequence names back
    //
    RESTORE_REPEATS ( ch_results.join(SHORTEN_REPEATS.out.names) )
    def ch_masked = RESTORE_REPEATS.out.masked

    //
    // MODULE: Keep transposable elements, without simple repeats, low complexity regions, tRNAs and rRNAs
    //
    GAWK_TES ( RESTORE_REPEATS.out.gff.map { meta, gff -> [ meta, gff, 'gff' ] }, [], false )

    if (val_te_tool == 'hite') {
        //
        // MODULE: Mask long transposable elements. Assemblies without any are not masked
        //
        GAWK_LONG_TES ( GAWK_TES.out.output.map { meta, gff -> [ meta, gff, 'gff' ] }, [], false )

        def ch_softmask = GAWK_LONG_TES.out.output
            .filter { _meta, gff -> gff.size() > 0 }
            .join(ch_genome)
            .multiMap { meta, gff, fasta ->
                gff: [ meta, gff ]
                fasta: fasta
            }

        SOFTMASK ( ch_softmask.gff, ch_softmask.fasta )

        ch_masked = ch_genome
            .join(SOFTMASK.out.fasta, remainder: true)
            .map { meta, fasta, masked -> [ meta, masked ?: fasta ] }
    }

    //
    // MODULE: Percentage of each assembly in each type of repeat
    //
    TABLE_TE (
        ch_tbl
            .toSortedList { a, b -> a[0].id <=> b[0].id }
            .filter { entries -> entries }
            .map { entries -> [ [ id: 'repeats_summary' ], entries.collect { entry -> entry[1] } ] }
    )

    emit:
    masked        = ch_masked             // channel: [ val(meta), path(fasta) ]; soft-masked assemblies
    te_gff        = GAWK_TES.out.output   // channel: [ val(meta), path(gff) ]; transposable elements
    library       = ch_library            // channel: [ val(meta), path(fasta) ]
    table         = TABLE_TE.out.table    // channel: [ val(meta), path(tsv) ]
    multiqc_files = TABLE_TE.out.table.map { _meta, table -> table } // channel: path(tsv)
}
