process GENEOVERLAPS {
    tag "$meta.id"
    label 'process_single'

    conda "${moduleDir}/environment.yml"
    container "${workflow.containerEngine in ['singularity', 'apptainer'] && !task.ext.singularity_pull_docker_container
        ? 'https://community-cr-prod.seqera.io/docker/registry/v2/blobs/sha256/65/657bd48ac70d3654dda9095b1d81bc2a3dc3084591caca45490c1eaf4f501048/data'
        : 'community.wave.seqera.io/library/bioconductor-genomicranges_r-base_r-dplyr:16c6e6ac99c3291c'}"

    input:
    tuple val(meta), path(gff)

    output:
    tuple val(meta), path("*.summary.tsv"), emit: overlap_detailed_summary
    tuple val(meta), path("*.counts.tsv") , emit: overlap_counts
    tuple val("${task.process}"), val('r_base'), eval('Rscript -e "cat(as.character(getRversion()))"'), emit: versions_r_base, topic: versions
    tuple val("${task.process}"), val('genomicranges'), eval('Rscript -e "cat(as.character(packageVersion(\'GenomicRanges\')))"'), emit: versions_genomicranges, topic: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def prefix = task.ext.prefix ?: "${meta.id}"

    """
    # Find overlapping genes in the GFF and summarise same_strand/opposite_strand overlap counts
    gene_overlaps.R $gff ${prefix}.summary.tsv ${prefix}.counts.tsv

    """

    stub:
    def prefix = task.ext.prefix ?: "${meta.id}"

    """
    touch ${prefix}.summary.tsv
    touch ${prefix}.counts.tsv
    """
}
