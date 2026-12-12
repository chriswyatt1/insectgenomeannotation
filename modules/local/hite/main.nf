// Adapted from nf-core/genomeqc (https://github.com/nf-core/genomeqc), released under the MIT license.
// Changes: also takes a library of known repeats, and also emits the GFF and the repeat library

process HITE {
    tag "$meta.id"
    label 'process_high'
    label 'process_long'

    container "docker.io/kanghu/hite:3.3.3"

    input:
    tuple val(meta), path(fasta)
    path curated_library

    output:
    tuple val(meta), path("${prefix}.gff")       , emit: gff    , optional: true
    tuple val(meta), path("${prefix}.tbl")       , emit: tbl
    tuple val(meta), path("${prefix}.library.fa"), emit: library, optional: true
    tuple val("${task.process}"), val('hite'), val('3.3.3'), emit: versions_hite, topic: versions
    tuple val("${task.process}"), val('repeatmasker'), eval('RepeatMasker | grep version | cut -f 3 -d " "'), emit: versions_repeatmasker, topic: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    // Exit if running this module with -profile conda / -profile mamba
    if (workflow.profile.tokenize(',').intersect(['conda', 'mamba']).size() >= 1) {
        error "HITE module does not support Conda. Please use Docker / Singularity / Podman instead."
    }
    def args    = task.ext.args   ?: ''
    prefix      = task.ext.prefix ?: "${meta.id}"
    def library = curated_library ? "--curated_lib \${task_dir}/${curated_library}" : ''
    """
    # HiTE needs each sequence on one line
    awk '/^>/ { print (NR==1 ? "" : RS) \$0; next } { printf "%s", \$0 } END { printf RS }' ${fasta} > genome.unwrapped.fasta

    task_dir=\$PWD
    mkdir -p hite_results

    # HiTE has to run from its own folder, so every path is a full path
    cd /HiTE
    python main.py \\
        --genome \${task_dir}/genome.unwrapped.fasta \\
        --out_dir \${task_dir}/hite_results \\
        --work_dir \${TMPDIR:-/tmp} \\
        --thread ${task.cpus} \\
        --annotate 1 \\
        ${library} \\
        ${args}
    cd \${task_dir}

    # HiTE succeeds without writing these files if it finds no repeats. An empty table is read as 0% repeats
    [ -f hite_results/HiTE.tbl ]             && mv hite_results/HiTE.tbl ${prefix}.tbl || touch ${prefix}.tbl
    [ -s hite_results/HiTE.gff ]             && mv hite_results/HiTE.gff ${prefix}.gff || echo "HiTE found no repeats"
    [ -s hite_results/confident_TE.cons.fa ] && mv hite_results/confident_TE.cons.fa ${prefix}.library.fa || echo "HiTE made no library"
    """

    stub:
    prefix = task.ext.prefix ?: "${meta.id}"
    """
    printf 'stub\\tHiTE\\tTE\\t1\\t2000\\t.\\t+\\t.\\tTarget "Motif:stub" 1 2000\\n' > ${prefix}.gff
    touch ${prefix}.tbl
    touch ${prefix}.library.fa
    """
}
