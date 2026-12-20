process TEPROTEINS {
    tag "$meta.id"
    label 'process_single'

    conda "${moduleDir}/environment.yml"
    container "${workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
        ? 'https://community-cr-prod.seqera.io/docker/registry/v2/blobs/sha256/f9/f94c17f06bd2736e017142bd29e8f85e38d598803dcbff5f89d19a7b79b3c936/data'
        : 'community.wave.seqera.io/library/python:3.15.3--4aa0c19cd2b4a790'}"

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
