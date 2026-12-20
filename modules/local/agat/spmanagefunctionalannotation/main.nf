process AGAT_SPMANAGEFUNCTIONALANNOTATION {
    tag "$meta.id"
    label 'process_low'

    conda "${moduleDir}/environment.yml"
    container "${workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
        ? 'https://community-cr-prod.seqera.io/docker/registry/v2/blobs/sha256/bd/bdf86a4db56d388b2cad1599b640e1e33ab964dcdb74a8147981d48a429bc7d5/data'
        : 'community.wave.seqera.io/library/agat:1.6.1--1f8d94d325805bb4'}"

    input:
    tuple val(meta), path(gff), path(blast), path(interproscan, stageAs: 'input/*')
    path proteins_db

    output:
    tuple val(meta), path("${prefix}.gff")       , emit: gff
    tuple val(meta), path("${prefix}.report.txt"), emit: report
    tuple val("${task.process}"), val('agat'), eval("agat --version | sed 's/v//'"), emit: versions_agat, topic: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args           = task.ext.args   ?: ''
    prefix             = task.ext.prefix ?: "${meta.id}"
    if ("${gff}" == "${prefix}.gff") {
        error("Input and output names are the same, set prefix in module configuration to disambiguate!")
    }
    def is_compressed  = proteins_db && proteins_db.name.endsWith('.gz')
    def db_name        = is_compressed ? proteins_db.baseName : proteins_db
    def uncompress_db  = is_compressed ? "gzip -c -d ${proteins_db} > ${db_name}" : ''
    def blast_arg      = blast         ? "--blast ${blast} --db ${db_name}"       : ''
    def interpro_arg   = interproscan  ? '--interpro interproscan.tsv'            : ''
    // InterProScan writes where each GO term comes from, such as GO:0003723(InterPro), and AGAT would add this to the GFF file
    def clean_go       = interproscan  ? "awk -F '\\t' -v OFS='\\t' 'NF > 13 { gsub(/\\([^)]*\\)/, \"\", \$14) } { print }' ${interproscan} > interproscan.tsv" : ''
    """
    ${uncompress_db}
    ${clean_go}

    agat_sp_manage_functional_annotation.pl \\
        --gff ${gff} \\
        ${blast_arg} \\
        ${interpro_arg} \\
        --cpu ${task.cpus} \\
        --output merged \\
        ${args}

    mv merged/${gff.baseName}.gff ${prefix}.gff
    mv merged/report.txt ${prefix}.report.txt
    """

    stub:
    prefix = task.ext.prefix ?: "${meta.id}"
    """
    touch ${prefix}.gff
    touch ${prefix}.report.txt
    """
}
