process PROTEINFUNCTIONS {
    tag "$meta.id"
    label 'process_single'

    conda "${moduleDir}/environment.yml"
    container "${workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
        ? 'https://depot.galaxyproject.org/singularity/python:3.9--1'
        : 'quay.io/biocontainers/python:3.9--1'}"

    input:
    tuple val(meta), path(proteins), path(blast), path(interproscan)

    output:
    tuple val(meta), path("${prefix}.protein_functions.tsv"), emit: tsv
    tuple val("${task.process}"), val('python'), eval('python3 --version | sed "s/Python //g"'), emit: versions_python, topic: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args         = task.ext.args   ?: ''
    prefix           = task.ext.prefix ?: "${meta.id}"
    def blast_arg    = blast        ? "--blast ${blast}"               : ''
    def interpro_arg = interproscan ? "--interproscan ${interproscan}" : ''
    """
    protein_functions.py \\
        --proteins ${proteins} \\
        ${blast_arg} \\
        ${interpro_arg} \\
        --name ${prefix} \\
        --output ${prefix}.protein_functions.tsv \\
        ${args}
    """

    stub:
    prefix = task.ext.prefix ?: "${meta.id}"
    """
    printf 'annotation\\tgenes\\n${prefix}\\t0\\n' > ${prefix}.protein_functions.tsv
    """
}
