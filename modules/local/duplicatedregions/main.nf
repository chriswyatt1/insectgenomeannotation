process DUPLICATEDREGIONS {
    tag "$meta.id"
    label 'process_single'

    conda "${moduleDir}/environment.yml"
    container "${workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
        ? 'https://depot.galaxyproject.org/singularity/python:3.9--1'
        : 'quay.io/biocontainers/python:3.9--1'}"

    input:
    tuple val(meta), path(paf)
    val min_length
    val mode

    output:
    tuple val(meta), path("*.bed"), emit: bed
    tuple val(meta), path("*.tsv"), emit: tsv
    tuple val("${task.process}"), val('python'), eval('python3 --version | sed "s/Python //g"'), emit: versions_python, topic: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args   = task.ext.args   ?: ''
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    duplicated_regions.py \\
        --paf ${paf} \\
        --min-length ${min_length} \\
        --mode ${mode} \\
        --prefix ${prefix} \\
        ${args}
    """

    stub:
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    # Not empty, because the steps after this one only run if there are duplicates
    printf 'stub\\t0\\t1\\n' > ${prefix}.bed
    touch ${prefix}.tsv
    """
}
