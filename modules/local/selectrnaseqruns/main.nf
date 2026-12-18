process SELECTRNASEQRUNS {
    tag "$meta.id"
    label 'process_single'

    conda "${moduleDir}/environment.yml"
    container "${workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
        ? 'https://depot.galaxyproject.org/singularity/python:3.9--1'
        : 'quay.io/biocontainers/python:3.9--1'}"

    input:
    tuple val(meta), path(runinfo), val(species)
    val runs
    val reserve_runs
    val reserve_rounds
    val min_reads
    val mode

    output:
    tuple val(meta), path("${prefix}.tsv"), emit: tsv
    tuple val("${task.process}"), val('python'), eval('python3 --version | sed "s/Python //g"'), emit: versions_python, topic: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args   ?: ''
    prefix   = task.ext.prefix ?: "${meta.id}"
    """
    select_rnaseq_runs.py \\
        --runinfo ${runinfo} \\
        --species "${species}" \\
        --runs ${runs} \\
        --reserve ${reserve_runs} \\
        --rounds ${reserve_rounds} \\
        --min-reads ${min_reads} \\
        --mode ${mode} \\
        --prefix ${prefix} \\
        ${args}
    """

    stub:
    prefix = task.ext.prefix ?: "${meta.id}"
    """
    printf 'role\\tRun\\tLibraryLayout\\tround\\nannotation\\tSRR0000001\\tPAIRED\\t0\\nreserve\\tSRR0000002\\tSINGLE\\t1\\n' > ${prefix}.tsv
    """
}
