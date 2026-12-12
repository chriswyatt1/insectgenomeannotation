process TEPROTEINS {
    tag "$meta.id"
    label 'process_single'

    conda "${moduleDir}/environment.yml"
    container "${workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
        ? 'https://depot.galaxyproject.org/singularity/python:3.9--1'
        : 'quay.io/biocontainers/python:3.9--1'}"

    input:
    tuple val(meta), path(gff), path(proteins)
    val mode

    output:
    tuple val(meta), path("${prefix}.fasta")      , emit: fasta
    tuple val(meta), path("${prefix}.removed.tsv"), emit: removed
    tuple val("${task.process}"), val('python'), eval('python3 --version | sed "s/Python //g"'), emit: versions_python, topic: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args   ?: ''
    prefix   = task.ext.prefix ?: "${meta.id}"
    if ("${proteins}" == "${prefix}.fasta") error "Input and output names are the same, use \"task.ext.prefix\" to disambiguate!"
    """
    filter_te_proteins.py \\
        --gff ${gff} \\
        --proteins ${proteins} \\
        --mode ${mode} \\
        --prefix ${prefix} \\
        ${args}
    """

    stub:
    prefix = task.ext.prefix ?: "${meta.id}"
    """
    touch ${prefix}.fasta
    touch ${prefix}.removed.tsv
    """
}
