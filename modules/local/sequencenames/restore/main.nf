process SEQUENCENAMES_RESTORE {
    tag "$meta.id"
    label 'process_single'

    conda "${moduleDir}/environment.yml"
    container "${workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
        ? 'https://depot.galaxyproject.org/singularity/python:3.9--1'
        : 'quay.io/biocontainers/python:3.9--1'}"

    input:
    tuple val(meta), path(files, stageAs: 'input/*'), path(names)

    output:
    tuple val(meta), path("restored/*.gff")   , emit: gff   , optional: true
    tuple val(meta), path("restored/*.gff3")  , emit: gff3  , optional: true
    tuple val(meta), path("restored/*.gtf")   , emit: gtf   , optional: true
    tuple val(meta), path("restored/*.masked"), emit: masked, optional: true
    tuple val(meta), path("restored/*.out")   , emit: out   , optional: true
    tuple val("${task.process}"), val('python'), eval('python3 --version | sed "s/Python //g"'), emit: versions_python, topic: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    """
    sequence_names.py restore \\
        --names ${names} \\
        --outdir restored \\
        ${args} \\
        ${files}
    """

    stub:
    """
    mkdir restored
    cp ${files} restored/
    """
}
