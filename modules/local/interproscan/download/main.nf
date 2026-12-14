// Adapted from nf-core/funcscan (https://github.com/nf-core/funcscan), released under the MIT license.
// Changes: checks the download, and indexes the databases with the set-up script of InterProScan

process INTERPROSCAN_DOWNLOAD {
    tag "${version}"
    label 'process_single'
    label 'process_long'
    label 'error_retry'

    // The databases have to be from the same version as InterProScan, so this must match the INTERPROSCAN module
    conda "${moduleDir}/environment.yml"
    container "${workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
        ? 'https://depot.galaxyproject.org/singularity/interproscan:5.59_91.0--hec16e2b_1'
        : 'quay.io/biocontainers/interproscan:5.59_91.0--hec16e2b_1'}"

    input:
    val version

    output:
    path "data", emit: db
    tuple val("${task.process}"), val('interproscan'), eval('interproscan.sh --version | sed "1!d; s/.*version //"'), emit: versions_interproscan, topic: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    """
    url=https://ftp.ebi.ac.uk/pub/software/unix/iprscan/5/${version}/alt
    file=interproscan-data-${version}.tar.gz

    # The server sometimes closes the connection early. wget then carries on from the same place
    wget --no-verbose --tries=100 --waitretry=30 --read-timeout=60 ${args} \${url}/\${file} \${url}/\${file}.md5
    md5sum -c \${file}.md5
    tar -xzf \${file}
    rm \${file}
    mv interproscan-${version}/data .

    # Index the HMMER databases, using the set-up script of InterProScan with the new data folder. Some databases need an
    # older version of HMMER, which comes with InterProScan, but the conda package uses the same version for all of them
    interproscan_dir=\$( dirname "\$( find "\$( dirname "\$( dirname "\$( which interproscan.sh )" )" )/share" -name interproscan.properties )" )
    sed \\
        -e "s|^bin\\.directory=.*|bin.directory=\${interproscan_dir}/bin|" \\
        -e "s|^data\\.directory=.*|data.directory=\$PWD/data|" \\
        -e "s|^binary\\.hmmer3\\.path=.*|binary.hmmer3.path=\${interproscan_dir}/bin/hmmer/hmmer3/3.1b1|" \\
        -e "s|^binary\\.hmmer33\\.path=.*|binary.hmmer33.path=\${interproscan_dir}/bin/hmmer/hmmer3/3.3|" \\
        \${interproscan_dir}/interproscan.properties \\
        > interproscan.properties
    python3 \${interproscan_dir}/setup.py interproscan.properties
    """

    stub:
    """
    mkdir data
    """
}
