//
// Find protein domains, families and GO terms with InterProScan. It only uses one CPU, so it runs on batches of proteins
//

include { INTERPROSCAN                          } from '../../../modules/nf-core/interproscan/main'
include { FIND_CONCATENATE as JOIN_INTERPROSCAN } from '../../../modules/nf-core/find/concatenate/main'

workflow INTERPROSCAN_BATCHES {

    take:
    ch_proteins    // channel: [ val(meta), path(fasta) ]
    ch_db          // channel: path(data); data folder of InterProScan, or [] for its own sample data. Needs to be a value channel
    val_batch_size // integer: number of proteins in each task

    main:

    // A stub run makes empty files, which can't be split
    def ch_to_split = ch_proteins.branch { _meta, proteins ->
        empty: proteins.size() == 0
        proteins: true
    }

    def ch_batches = ch_to_split.proteins
        .map { meta, proteins -> [ meta, Math.ceil(proteins.countFasta() / val_batch_size) as int, proteins ] }
        .splitFasta(by: val_batch_size, file: true, elem: 2)
        .map { meta, batches, proteins -> [ [ id: "${meta.id}.${proteins.baseName.tokenize('.').last()}", genome: meta, batches: batches ], proteins ] }
        .mix(ch_to_split.empty.map { meta, proteins -> [ [ id: "${meta.id}.1", genome: meta, batches: 1 ], proteins ] })

    //
    // MODULE: Search each batch
    //
    INTERPROSCAN ( ch_batches, ch_db )

    //
    // MODULE: Join the results of each annotation
    //
    JOIN_INTERPROSCAN (
        INTERPROSCAN.out.tsv
            .map { meta, tsv -> [ groupKey(meta.genome, meta.batches), tsv ] }
            .groupTuple(sort: { a, b -> a.name <=> b.name })
            .map { key, tsvs -> [ key.target, tsvs ] }
    )

    emit:
    tsv = JOIN_INTERPROSCAN.out.file_out // channel: [ val(meta), path(tsv) ]
}
