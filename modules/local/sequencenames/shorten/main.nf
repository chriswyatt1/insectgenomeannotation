process SEQUENCENAMES_SHORTEN {
    tag "$meta.id"
    label 'process_single'

    conda "${moduleDir}/environment.yml"
    container "${workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
        ? 'https://depot.galaxyproject.org/singularity/python:3.9--1'
        : 'quay.io/biocontainers/python:3.9--1'}"

    input:
    tuple val(meta), path(fasta)

    output:
    // The FASTA file keeps its name, as some tools write it in their results
    tuple val(meta), path("short/${fasta}")              , emit: fasta
    tuple val(meta), path("${prefix}.sequence_names.tsv"), emit: names
    tuple val("${task.process}"), val('python'), eval('python3 --version | sed "s/Python //g"'), emit: versions_python, topic: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args   ?: ''
    prefix   = task.ext.prefix ?: "${meta.id}"
    """
    sequence_names.py shorten \\
        --fasta ${fasta} \\
        --outdir short \\
        --names ${prefix}.sequence_names.tsv \\
        ${args}
    """

    stub:
    prefix = task.ext.prefix ?: "${meta.id}"
    """
    mkdir short
    cp ${fasta} short/
    printf 'short\\toriginal\\tdescription\\nstub\\tstub\\t\\n' > ${prefix}.sequence_names.tsv
    """
}
