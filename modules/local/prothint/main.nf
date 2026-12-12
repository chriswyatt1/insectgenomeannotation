process PROTHINT {
    tag "$meta.id"
    label 'process_high'
    label 'process_long'

    // ProtHint is part of the BRAKER3 container. Use the same version as the BRAKER3 module
    container "docker.io/teambraker/braker3:v3.0.7.5"

    input:
    tuple val(meta), path(fasta)
    path proteins

    output:
    tuple val(meta), path("${prefix}.prothint_augustus.gff"), emit: hints
    tuple val("${task.process}"), val('prothint'), eval("prothint.py --version |& sed 's/prothint.py //1'"), emit: versions_prothint, topic: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    if (workflow.profile.tokenize(',').intersect(['conda', 'mamba']).size() >= 1) {
        error "PROTHINT module does not support Conda. Please use Docker / Singularity / Podman instead."
    }
    def args = task.ext.args   ?: ''
    prefix   = task.ext.prefix ?: "${meta.id}"
    """
    # Sequence names without descriptions, to match the genome that BRAKER3 uses
    perl -p -e 's/^(>\\S+).*\$/\$1/' ${fasta} > genome.name_only.fasta

    prothint.py \\
        --threads ${task.cpus} \\
        --workdir prothint \\
        ${args} \\
        genome.name_only.fasta \\
        ${proteins}

    mv prothint/prothint_augustus.gff ${prefix}.prothint_augustus.gff
    """

    stub:
    prefix = task.ext.prefix ?: "${meta.id}"
    """
    touch ${prefix}.prothint_augustus.gff
    """
}
