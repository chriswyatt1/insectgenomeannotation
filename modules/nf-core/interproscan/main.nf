// Copyright (c) the nf-core community under an open-source MIT license.
// See https://github.com/nf-core/modules for full license, file patching instructions and upstream contributing.

process INTERPROSCAN {
    tag "$meta.id"
    // will throw NullPointer exceptions and crush with more than 1 cpu
    label 'process_single'

    // Bioconda doesn't have versions after 5.59, so this is the container of the InterProScan team. It has no databases
    container "docker.io/interpro/interproscan:5.78-109.0"
    // The container starts InterProScan instead of the script, unless this is turned off
    containerOptions "${workflow.containerEngine in ['docker', 'podman'] ? '--entrypoint \"\"' : ''}"

    input:
    tuple val(meta), path(fasta)
    path(interproscan_database, stageAs: 'data')

    output:
    tuple val(meta), path('*.tsv') , optional: true, emit: tsv
    tuple val(meta), path('*.xml') , optional: true, emit: xml
    tuple val(meta), path('*.gff3'), optional: true, emit: gff3
    tuple val(meta), path('*.json'), optional: true, emit: json
    tuple val("${task.process}"), val("interproscan"), eval('/opt/interproscan/interproscan.sh --version | sed "1!d; s/.*version //"'), topic: versions, emit: versions_interproscan


    when:
    task.ext.when == null || task.ext.when

    script:
    if (workflow.profile.tokenize(',').intersect(['conda', 'mamba']).size() >= 1) {
        error("INTERPROSCAN module does not support Conda, as Bioconda doesn't have this version. Please use Docker / Singularity / Podman instead.")
    }
    def args             = task.ext.args ?: ''
    def prefix           = task.ext.prefix ?: "${meta.id}"
    def is_compressed    = fasta.getExtension() == "gz"
    def fasta_name       = is_compressed ? fasta.getBaseName() : "stripped_${fasta}"
    // InterProScan rejects '*': drop the trailing stop, mask internal ones as X so coordinates still match the input.
    def uncompress_input = is_compressed ?
        "gzip -c -d ${fasta} | sed '/^>/!{s/\\*\$//; s/\\*/X/g}' > ${fasta_name}" :
        "sed '/^>/!{s/\\*\$//; s/\\*/X/g}' ${fasta} > ${fasta_name}"
    """
    $uncompress_input

    # Without a folder with databases, only the analyses that don't need any can run, such as Coils and MobiDBLite
    mkdir -p data
    sed \\
        -e "s|^bin\\.directory=.*|bin.directory=/opt/interproscan/bin|" \\
        -e "s|^data\\.directory=.*|data.directory=\$PWD/data|" \\
        /opt/interproscan/interproscan.properties \\
        > interproscan.properties
    # must be absolute: interproscan.sh cd's into its install dir before reading it
    export INTERPROSCAN_CONF=\$PWD/interproscan.properties

    /opt/interproscan/interproscan.sh \\
        --cpu ${task.cpus} \\
        --input ${fasta_name} \\
        ${args} \\
        --tempdir \$PWD/temp \\
        --output-file-base ${prefix}
    """

    stub:
    def args   = task.ext.args ?: ''
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    echo ${args}

    touch ${prefix}.{tsv,xml,json,gff3}
    """
}
