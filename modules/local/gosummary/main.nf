process GOSUMMARY {
    tag "$meta.id"
    label 'process_single'

    conda "${moduleDir}/environment.yml"
    container "${workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
        ? 'https://depot.galaxyproject.org/singularity/python:3.9--1'
        : 'quay.io/biocontainers/python:3.9--1'}"

    input:
    tuple val(meta), path(proteins), path(eggnog), path(interproscan)
    path obo

    output:
    tuple val(meta), path("${prefix}.go_terms.tsv")     , emit: terms
    tuple val(meta), path("${prefix}.gene_go_terms.tsv"), emit: genes
    tuple val(meta), path("${prefix}.go_summary.tsv")   , emit: summary
    tuple val("${task.process}"), val('python'), eval('python3 --version | sed "s/Python //g"'), emit: versions_python, topic: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args   ?: ''
    prefix   = task.ext.prefix ?: "${meta.id}"
    def eggnog_arg       = eggnog       ? "--eggnog ${eggnog}"             : ''
    def interproscan_arg = interproscan ? "--interproscan ${interproscan}" : ''
    """
    go_summary.py \\
        --proteins ${proteins} \\
        ${eggnog_arg} \\
        ${interproscan_arg} \\
        --obo ${obo} \\
        --name ${prefix} \\
        --terms ${prefix}.go_terms.tsv \\
        --genes ${prefix}.gene_go_terms.tsv \\
        --summary ${prefix}.go_summary.tsv \\
        ${args}
    """

    stub:
    prefix = task.ext.prefix ?: "${meta.id}"
    """
    printf 'annotation\\tgo_id\\tname\\tnamespace\\tgenes\\n' > ${prefix}.go_terms.tsv
    printf 'gene\\tprotein\\tsource\\n' > ${prefix}.gene_go_terms.tsv
    printf 'annotation\\tgenes\\n${prefix}\\t0\\n' > ${prefix}.go_summary.tsv
    """
}
