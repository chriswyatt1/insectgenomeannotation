process SEQUENCENAMES_BAM {
    tag "$meta.id"
    label 'process_low'

    conda "${moduleDir}/environment.yml"
    container "${workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
        ? 'https://community-cr-prod.seqera.io/docker/registry/v2/blobs/sha256/87/87660348a4d032cc08d6ac8101ff9d4d27164300d39c9472043bb5001f9ba801/data'
        : 'community.wave.seqera.io/library/htslib_samtools:1.25--704fb80d75745bd4'}"

    input:
    tuple val(meta), path(bams, stageAs: 'input/*'), path(names)

    output:
    tuple val(meta), path("*.bam"), emit: bam
    tuple val("${task.process}"), val('samtools'), eval("samtools version | sed '1!d;s/.* //'"), emit: versions_samtools, topic: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    """
    # Only the header has the names. The alignments refer to them by number
    for bam in ${bams}; do
        name=\$(basename \$bam)
        samtools view --header-only --no-PG \$bam \\
            | awk -F '\\t' -v OFS='\\t' '
                FNR == NR { short["SN:" \$2] = "SN:" \$1; next }
                \$1 == "@SQ" {
                    for (i = 2; i <= NF; i++) if (\$i ~ /^SN:/) {
                        if (!(\$i in short)) { print "ERROR: " \$i " is not in the genome" > "/dev/stderr"; exit 1 }
                        \$i = short[\$i]
                    }
                }
                { print }' ${names} - \\
            > \$name.header.sam
        samtools reheader --no-PG \$name.header.sam \$bam > \$name
    done
    """

    stub:
    """
    cp ${bams} .
    """
}
