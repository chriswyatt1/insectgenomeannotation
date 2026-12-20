// Adapted from nf-core/funcscan (https://github.com/nf-core/funcscan), released under the MIT license.
// Changes: checks the download, and indexes the databases with the set-up script of InterProScan

process INTERPROSCAN_DOWNLOAD {
    tag "${version}"
    label 'process_single'
    label 'process_long'
    label 'error_retry'

    // The databases have to be from the same version as InterProScan, so this must match the INTERPROSCAN module
    container "docker.io/interpro/interproscan:5.78-109.0"
    // The container starts InterProScan instead of the script, unless this is turned off
    containerOptions "${workflow.containerEngine in ['docker', 'podman'] ? '--entrypoint \"\"' : ''}"

    input:
    val version

    output:
    path "data", emit: db
    tuple val("${task.process}"), val('interproscan-database'), val("${version}"), emit: versions_interproscan, topic: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    if (workflow.profile.tokenize(',').intersect(['conda', 'mamba']).size() >= 1) {
        error("INTERPROSCAN_DOWNLOAD module does not support Conda, as Bioconda doesn't have this version of InterProScan. Please use Docker / Singularity / Podman instead.")
    }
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

    # Index the HMMER databases, using the set-up script of InterProScan with the new data folder
    sed \\
        -e "s|^bin\\.directory=.*|bin.directory=/opt/interproscan/bin|" \\
        -e "s|^data\\.directory=.*|data.directory=\$PWD/data|" \\
        /opt/interproscan/interproscan.properties \\
        > interproscan.properties
    python3 /opt/interproscan/setup.py interproscan.properties
    """

    stub:
    """
    mkdir data
    """
}
