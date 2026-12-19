process RUNSUMMARY {
    tag "$meta.id"
    label 'process_single'

    conda "${moduleDir}/environment.yml"
    container "${workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
        ? 'https://depot.galaxyproject.org/singularity/python:3.9--1'
        : 'quay.io/biocontainers/python:3.9--1'}"

    input:
    tuple val(meta), path(run), path(multiqc_data), path(methods), path(versions)

    output:
    tuple val(meta), path("${prefix}.docx"), emit: docx
    // Not in the 'versions' topic, as the input needs the report, which waits for every version in the topic
    tuple val("${task.process}"), val('python'), eval('python3 --version | sed "s/Python //g"'), emit: versions_python

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args   ?: ''
    prefix   = task.ext.prefix ?: "${meta.id}"
    """
    run_summary.py \\
        --run ${run} \\
        --data ${multiqc_data} \\
        --methods ${methods} \\
        --versions ${versions} \\
        --output ${prefix}.docx \\
        ${args}
    """

    stub:
    prefix = task.ext.prefix ?: "${meta.id}"
    """
    touch ${prefix}.docx
    """
}
