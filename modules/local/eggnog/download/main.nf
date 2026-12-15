// Gets the same files as download_eggnog_data.py, which comes with eggNOG-mapper, but stops if a download fails

process EGGNOG_DOWNLOAD {
    tag "${version}"
    label 'process_single'
    label 'process_long'
    label 'error_retry'

    conda "${moduleDir}/environment.yml"
    container "${workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
        ? 'https://depot.galaxyproject.org/singularity/eggnog-mapper:2.1.15--pyhdfd78af_1'
        : 'quay.io/biocontainers/eggnog-mapper:2.1.15--pyhdfd78af_1'}"

    input:
    val version

    output:
    path "data", emit: db
    tuple val("${task.process}"), val('eggnog-database'), val("${version}"), emit: versions_eggnog, topic: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    """
    mkdir data
    cd data

    # The files have no checksums, but gunzip and tar fail if a file isn't complete
    for file in eggnog_proteins.dmnd.gz eggnog.taxa.tar.gz eggnog.db.gz; do
        wget --no-verbose --tries=100 --waitretry=30 --read-timeout=60 ${args} \\
            https://eggnog5.embl.de/download/emapperdb-${version}/\${file}
    done

    gunzip eggnog_proteins.dmnd.gz
    tar -xzf eggnog.taxa.tar.gz
    rm eggnog.taxa.tar.gz
    gunzip eggnog.db.gz
    """

    stub:
    """
    mkdir data
    touch data/eggnog.db data/eggnog.taxa.db data/eggnog.taxa.db.traverse.pkl data/eggnog_proteins.dmnd
    """
}
