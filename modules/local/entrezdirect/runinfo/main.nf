process ENTREZDIRECT_RUNINFO {
    tag "$meta.id"
    label 'process_single'
    label 'error_retry'
    // NCBI allows three requests per second
    maxForks 1

    conda "${moduleDir}/environment.yml"
    container "${workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
        ? 'https://depot.galaxyproject.org/singularity/entrez-direct:26.0--h1079eea_0'
        : 'quay.io/biocontainers/entrez-direct:26.0--h1079eea_0'}"

    input:
    tuple val(meta), val(query)

    output:
    tuple val(meta), path("*.runinfo.csv"), emit: csv
    tuple val("${task.process}"), val('entrez-direct'), eval('esearch -version'), emit: versions_entrezdirect, topic: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args   = task.ext.args   ?: ''
    def args2  = task.ext.args2  ?: ''
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    esearch \\
        -db sra \\
        -query "${query}" \\
        ${args} \\
        > ${prefix}.esearch.xml

    efetch \\
        -format runinfo \\
        ${args2} \\
        < ${prefix}.esearch.xml \\
        > ${prefix}.runinfo.csv

    # Entrez Direct doesn't fail if it can't reach NCBI. The table should only be empty if the search found nothing
    if [ ! -s ${prefix}.runinfo.csv ] && ! grep -q '<Count>0</Count>' ${prefix}.esearch.xml; then
        echo "ERROR: Could not get the table of runs from NCBI. Check your internet connection and try again." >&2
        exit 1
    fi
    """

    stub:
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    printf 'Run,LibraryLayout\\nSRR0000001,PAIRED\\n' > ${prefix}.runinfo.csv
    """
}
