process SEQUENCENAMES_RESTORE {
    tag "$meta.id"
    label 'process_single'

    conda "${moduleDir}/environment.yml"
    container "${workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
        ? 'https://community-cr-prod.seqera.io/docker/registry/v2/blobs/sha256/f9/f94c17f06bd2736e017142bd29e8f85e38d598803dcbff5f89d19a7b79b3c936/data'
        : 'community.wave.seqera.io/library/python:3.15.3--4aa0c19cd2b4a790'}"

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
