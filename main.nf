#!/usr/bin/env nextflow
/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    chriswyatt1/insectgenomeannotation
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    Github : https://github.com/chriswyatt1/insectgenomeannotation
----------------------------------------------------------------------------------------
*/

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    IMPORT FUNCTIONS / MODULES / SUBWORKFLOWS / WORKFLOWS
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

include { INSECTGENOMEANNOTATION  } from './workflows/insectgenomeannotation'
include { PIPELINE_INITIALISATION } from './subworkflows/local/utils_nfcore_insectgenomeannotation_pipeline'
include { PIPELINE_COMPLETION     } from './subworkflows/local/utils_nfcore_insectgenomeannotation_pipeline'
/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    NAMED WORKFLOWS FOR PIPELINE
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

//
// WORKFLOW: Run main analysis pipeline depending on type of input
//
workflow CHRISWYATT1_INSECTGENOMEANNOTATION {

    take:
    samplesheet // channel: samplesheet read in from --input
    rnaseq      // channel: samplesheet read in from --rnaseq_input

    main:

    //
    // WORKFLOW: Run pipeline
    //
    INSECTGENOMEANNOTATION (
        samplesheet,
        rnaseq,
        params.busco_lineage,
        params.busco_db,
        params.skip_quast,
        params.skip_busco,
        params.skip_input_gff_qc,
        params.fcsgx_db,
        params.fcsgx_ramdisk,
        params.skip_duplicates,
        params.duplicate_min_length,
        params.skip_repeats,
        params.te_tool,
        params.te_library,
        params.skip_te_proteins,
        params.skip_sra_search,
        params.add_public_rnaseq,
        params.sra_runs,
        params.sra_reserve_runs,
        params.sra_reserve_rounds,
        params.min_mapped_reads,
        params.skip_gene_prediction,
        params.evidence,
        params.protein_db,
        params.skip_annotation_qc,
        params.skip_swissprot,
        params.swissprot_db,
        params.skip_interproscan,
        params.interproscan_db,
        params.interproscan_batch_size,
        params.skip_eggnog,
        params.eggnog_db,
        params.skip_go_summary,
        params.skip_run_summary,
        params.go_obo,
        params.compat_mode,
        params.multiqc_config,
        params.multiqc_logo,
        params.multiqc_methods_description,
        params.outdir,
    )
    emit:
    multiqc_report = INSECTGENOMEANNOTATION.out.multiqc_report // channel: /path/to/multiqc_report.html
}
/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    RUN MAIN WORKFLOW
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

workflow {

    main:
    //
    // SUBWORKFLOW: Run initialisation tasks
    //
    PIPELINE_INITIALISATION (
        params.version,
        params.validate_params,
        params.monochrome_logs,
        args,
        params.outdir,
        params.input,
        params.rnaseq_input,
        params.help,
        params.help_full,
        params.show_hidden
    )

    //
    // WORKFLOW: Run main workflow
    //
    CHRISWYATT1_INSECTGENOMEANNOTATION (
        PIPELINE_INITIALISATION.out.samplesheet,
        PIPELINE_INITIALISATION.out.rnaseq
    )
    //
    // SUBWORKFLOW: Run completion tasks
    //
    PIPELINE_COMPLETION (
        params.monochrome_logs,
        params.skip_gene_prediction || params.evidence != 'rnaprot' ? null : "${params.outdir}/gene_prediction/evidence.tsv"
    )
}

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    THE END
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/
