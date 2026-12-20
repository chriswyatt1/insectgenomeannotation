/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    IMPORT MODULES / SUBWORKFLOWS / FUNCTIONS
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/
include { PREPARE_GENOME                                } from '../subworkflows/local/prepare_genome'
include { ASSEMBLY_QC                                   } from '../subworkflows/local/assembly_qc'
include { ANNOTATION_QC                                 } from '../subworkflows/local/annotation_qc'
include { ANNOTATION_QC as PREDICTION_QC                } from '../subworkflows/local/annotation_qc'
include { CONTAMINATION                                 } from '../subworkflows/local/contamination'
include { DUPLICATED_REGIONS                            } from '../subworkflows/local/duplicated_regions'
include { REPEATS                                       } from '../subworkflows/local/repeats'
include { TE_PROTEINS                                   } from '../subworkflows/local/te_proteins'
include { RNASEQ_INPUT                                  } from '../subworkflows/local/rnaseq_input'
include { RNASEQ_EVIDENCE                               } from '../subworkflows/local/rnaseq_evidence'
include { GENE_PREDICTION                               } from '../subworkflows/local/gene_prediction'
include { FINAL_ANNOTATION                              } from '../subworkflows/local/final_annotation'
include { INTERPROSCAN_DOWNLOAD                         } from '../modules/local/interproscan/download/main'
include { PROTEIN_FUNCTIONS                             } from '../subworkflows/local/protein_functions'
include { INTERPROSCAN_BATCHES as INTERPROSCAN_SUPPLIED } from '../subworkflows/local/interproscan_batches/main'
include { GO_TERMS                                      } from '../subworkflows/local/go_terms'
include { BUSCO_DOWNLOAD                                } from '../modules/nf-core/busco/download/main'
include { MULTIQC                                       } from '../modules/nf-core/multiqc/main'
include { RUNSUMMARY                                    } from '../modules/local/runsummary/main'
include { paramsSummaryMap                              } from 'plugin/nf-schema'
include { paramsSummaryMultiqc                          } from '../subworkflows/nf-core/utils_nfcore_pipeline'
include { softwareVersionsToYAML                        } from '../subworkflows/nf-core/utils_nfcore_pipeline'
include { methodsDescriptionText                        } from '../subworkflows/local/utils_nfcore_insectgenomeannotation_pipeline'
include { runDetails                                    } from '../subworkflows/local/utils_nfcore_insectgenomeannotation_pipeline'

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    RUN MAIN WORKFLOW
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

workflow INSECTGENOMEANNOTATION {

    take:
    ch_samplesheet // channel: [ val(meta), path(fasta), path(gff) ]; gff is [] if not supplied
    ch_rnaseq      // channel: [ val(genome), [ path(reads) ], val(accession) ]; the user's own RNA-seq libraries
    busco_lineage
    busco_db
    skip_quast
    skip_busco
    skip_input_gff_qc
    fcsgx_db
    fcsgx_ramdisk
    skip_duplicates
    duplicate_min_length
    skip_repeats
    te_tool
    te_library
    skip_te_proteins
    skip_sra_search
    add_public_rnaseq
    sra_runs
    sra_reserve_runs
    sra_reserve_rounds
    min_mapped_reads
    skip_gene_prediction
    evidence
    protein_db
    skip_annotation_qc
    skip_swissprot
    swissprot_db
    skip_interproscan
    interproscan_db
    interproscan_batch_size
    skip_eggnog
    eggnog_db
    skip_go_summary
    skip_run_summary
    go_obo
    compat_mode
    multiqc_config
    multiqc_logo
    multiqc_methods_description
    outdir

    main:

    def ch_versions = channel.empty()
    def ch_multiqc_files = channel.empty()
    def ch_gene_structure = channel.empty()
    def ch_duplicates = channel.empty()
    def ch_go_proteins = channel.empty()

    //
    // SUBWORKFLOW: Uncompress and index the genomes
    //
    PREPARE_GENOME (
        ch_samplesheet.map { meta, fasta, _gff -> [ meta, fasta ] },
        ch_samplesheet.filter { _meta, _fasta, gff -> gff }.map { meta, _fasta, gff -> [ meta, gff ] }
    )

    //
    // MODULE: Download the BUSCO lineage once, so that each BUSCO task doesn't have to
    //
    def ch_busco_db = channel.value([])
    if (!skip_busco) {
        if (busco_db) {
            ch_busco_db = channel.value(file(busco_db, checkIfExists: true))
        } else {
            BUSCO_DOWNLOAD ( busco_lineage )
            ch_busco_db = BUSCO_DOWNLOAD.out.download_dir
        }
    }

    //
    // SUBWORKFLOW: Check the assemblies
    //
    ASSEMBLY_QC (
        PREPARE_GENOME.out.fasta,
        ch_busco_db,
        busco_lineage,
        skip_quast,
        skip_busco
    )
    ch_multiqc_files = ch_multiqc_files.mix(ASSEMBLY_QC.out.multiqc_files)

    //
    // SUBWORKFLOW: Check the annotations supplied with the assemblies
    //
    if (!skip_input_gff_qc) {
        ANNOTATION_QC (
            PREPARE_GENOME.out.gff,
            PREPARE_GENOME.out.fasta,
            ch_busco_db,
            busco_lineage,
            skip_busco
        )
        ch_multiqc_files = ch_multiqc_files.mix(ANNOTATION_QC.out.multiqc_files)
        ch_gene_structure = ch_gene_structure.mix(ANNOTATION_QC.out.structure)
    }

    //
    // SUBWORKFLOW: Report contamination in the assemblies, if there is a database to compare them with
    //
    if (fcsgx_db) {
        CONTAMINATION (
            PREPARE_GENOME.out.fasta,
            channel.value(file(fcsgx_db, checkIfExists: true)),
            50557, // Insecta
            fcsgx_ramdisk ?: []
        )
        ch_multiqc_files = ch_multiqc_files.mix(CONTAMINATION.out.multiqc_files)
    }

    //
    // SUBWORKFLOW: Find long regions that are present twice in the assemblies
    //
    if (!skip_duplicates) {
        DUPLICATED_REGIONS (
            PREPARE_GENOME.out.fasta,
            duplicate_min_length,
            compat_mode,
            ch_busco_db,
            busco_lineage,
            skip_busco
        )
        ch_multiqc_files = ch_multiqc_files.mix(DUPLICATED_REGIONS.out.multiqc_files)
        ch_duplicates = DUPLICATED_REGIONS.out.bed

        // How much of each assembly is in the extra copies, for the user and for the MultiQC report
        def ch_duplicates_summary = DUPLICATED_REGIONS.out.bed
            .join(PREPARE_GENOME.out.sizes)
            .map { meta, bed, sizes -> duplicatesSummary(meta, bed, sizes) }
            .collectFile(
                storeDir: "${outdir}/duplicated_regions",
                name: 'duplicated_regions_summary.tsv',
                seed: [ 'assembly', 'regions', 'hidden_bp', 'assembly_bp', 'hidden_pct' ].join('\t'),
                sort: true,
                newLine: true
            )
        ch_multiqc_files = ch_multiqc_files.mix(ch_duplicates_summary)
    }

    //
    // SUBWORKFLOW: Find and soft-mask repeats in the assemblies
    //
    def ch_genome_for_genes = PREPARE_GENOME.out.fasta
    def ch_supplied_proteins = skip_input_gff_qc ? channel.empty() : ANNOTATION_QC.out.proteins
    if (!skip_repeats) {
        REPEATS (
            PREPARE_GENOME.out.fasta,
            te_tool,
            te_library ? file(te_library, checkIfExists: true) : [],
            compat_mode
        )
        ch_genome_for_genes = REPEATS.out.masked
        ch_multiqc_files = ch_multiqc_files.mix(REPEATS.out.multiqc_files)

        //
        // SUBWORKFLOW: Remove proteins that come from transposable elements from the supplied annotations
        //
        if (!skip_input_gff_qc && !skip_te_proteins) {
            TE_PROTEINS (
                ANNOTATION_QC.out.longest_gff,
                ANNOTATION_QC.out.proteins,
                REPEATS.out.te_gff,
                compat_mode,
                ch_busco_db,
                busco_lineage,
                skip_busco
            )
            ch_multiqc_files = ch_multiqc_files.mix(TE_PROTEINS.out.multiqc_files)
            ch_supplied_proteins = TE_PROTEINS.out.proteins
        }
    }

    ch_go_proteins = ch_go_proteins.mix(
        ch_supplied_proteins.map { meta, fasta -> [ [ id: "${meta.id}.supplied" ], fasta ] }
    )

    //
    // RNA-seq reads, unless only proteins are used as evidence
    //
    def ch_rnaseq_bam = channel.empty()
    def ch_evidence = PREPARE_GENOME.out.fasta.map { meta, _fasta -> proteinEvidence(meta.id) }
    if (evidence == 'rnaprot') {
        //
        // SUBWORKFLOW: Choose the RNA-seq libraries for each genome
        //
        RNASEQ_INPUT (
            ch_samplesheet.map { meta, _fasta, _gff -> meta },
            ch_rnaseq,
            skip_sra_search,
            add_public_rnaseq,
            sra_runs,
            sra_reserve_runs,
            sra_reserve_rounds,
            min_mapped_reads,
            compat_mode
        )

        //
        // SUBWORKFLOW: Map the libraries, and choose which ones to use
        //
        RNASEQ_EVIDENCE (
            PREPARE_GENOME.out.fasta,
            RNASEQ_INPUT.out.fastq,
            RNASEQ_INPUT.out.runs,
            sra_runs,
            min_mapped_reads,
            compat_mode
        )
        ch_multiqc_files = ch_multiqc_files.mix(RNASEQ_EVIDENCE.out.multiqc_files)

        // List the libraries with their number of mapped reads, for the user and for the MultiQC report
        def ch_rnaseq_libraries = RNASEQ_EVIDENCE.out.libraries
            .map { meta, library -> [ meta.id, meta.genome, meta.single_end ? 'single-end' : 'paired-end', library.reads, library.unique_reads, library.enough_reads ? 'yes' : 'no', library.used ? 'yes' : 'no' ].join('\t') }
            .collectFile(
                storeDir: "${outdir}/rnaseq",
                name: 'rnaseq_libraries.tsv',
                seed: [ 'library', 'genome', 'layout', 'mapped_reads', 'unique_reads', 'enough_reads', 'used' ].join('\t'),
                sort: true,
                newLine: true
            )
        ch_multiqc_files = ch_multiqc_files.mix(ch_rnaseq_libraries)
        ch_rnaseq_bam = RNASEQ_EVIDENCE.out.bam
        ch_evidence = RNASEQ_EVIDENCE.out.evidence
    }

    //
    // MODULE: Download the data of InterProScan once, if there isn't a copy. It is used for predicted genes, and for the GO terms
    // of supplied annotations
    //
    def ch_interproscan_db = channel.value(interproscan_db ? file(interproscan_db, checkIfExists: true) : [])
    if (!skip_interproscan && !interproscan_db && (!skip_gene_prediction || !skip_go_summary)) {
        def ch_version = skip_gene_prediction
            ? ch_supplied_proteins.first().map { _meta, _fasta -> '5.78-109.0' }
            : channel.value('5.78-109.0')
        INTERPROSCAN_DOWNLOAD ( ch_version )
        ch_interproscan_db = INTERPROSCAN_DOWNLOAD.out.db
    }

    // Results of InterProScan for each annotation, with the same names as in ch_go_proteins
    def ch_interproscan = channel.empty()

    //
    // SUBWORKFLOW: Predict genes
    //
    if (!skip_gene_prediction) {
        // Show which genomes have less evidence than the others, as their genes can't be compared in the same way
        ch_evidence
            .filter { genome -> evidence == 'rnaprot' && !genome.full }
            .toSortedList { a, b -> a.genome <=> b.genome }
            .filter { genomes -> genomes }
            .subscribe { genomes -> log.warn(evidenceWarning(genomes)) }

        GENE_PREDICTION (
            ch_genome_for_genes,
            ch_rnaseq_bam,
            file(protein_db, checkIfExists: true)
        )

        // The evidence for each genome, and whether it was annotated
        ch_evidence = ch_evidence
            .map { genome -> [ genome.genome, genome ] }
            .join(GENE_PREDICTION.out.failed, remainder: true)
            .map { _name, genome, failed_step -> genome + [ failed_step: failed_step ] }

        ch_multiqc_files = ch_multiqc_files.mix(
            ch_evidence
                .map { genome -> evidenceRow(genome) }
                .collectFile(
                    storeDir: "${outdir}/gene_prediction",
                    name: 'evidence.tsv',
                    seed: [ 'genome', 'annotated', 'evidence', 'rnaseq_libraries', 'enough_reads', 'unique_reads', 'note' ].join('\t'),
                    sort: true,
                    newLine: true
                )
                .map { table -> checkAnnotated(table) }
        )

        //
        // SUBWORKFLOW: Remove genes in the extra copies of duplicated regions
        //
        FINAL_ANNOTATION ( GENE_PREDICTION.out.gff3, ch_duplicates )

        //
        // SUBWORKFLOW: Check the final annotation in the same way as the supplied ones
        //
        if (!skip_annotation_qc) {
            PREDICTION_QC (
                FINAL_ANNOTATION.out.gff,
                PREPARE_GENOME.out.fasta,
                ch_busco_db,
                busco_lineage,
                skip_busco
            )
            ch_multiqc_files = ch_multiqc_files.mix(PREDICTION_QC.out.multiqc_files)
            ch_gene_structure = ch_gene_structure.mix(PREDICTION_QC.out.structure)
            ch_go_proteins = ch_go_proteins.mix(
                PREDICTION_QC.out.proteins.map { meta, fasta -> [ [ id: "${meta.id}.predicted" ], fasta ] }
            )
        }

        //
        // SUBWORKFLOW: Find the likely functions of the predicted proteins, and add them to the annotation
        //
        if (!skip_swissprot || !skip_interproscan) {
            PROTEIN_FUNCTIONS (
                FINAL_ANNOTATION.out.gff,
                PREPARE_GENOME.out.fasta,
                skip_swissprot,
                skip_swissprot ? [] : file(swissprot_db, checkIfExists: true),
                skip_interproscan,
                ch_interproscan_db,
                interproscan_batch_size
            )
            ch_interproscan = PROTEIN_FUNCTIONS.out.interproscan.map { meta, tsv -> [ [ id: "${meta.id}.predicted" ], tsv ] }
            ch_multiqc_files = ch_multiqc_files.mix(
                PROTEIN_FUNCTIONS.out.summary
                    .map { _meta, tsv -> tsv }
                    .collectFile(name: 'protein_functions.tsv', keepHeader: true, sort: { tsv -> tsv.name })
            )
        }
    }

    //
    // SUBWORKFLOW: Find the GO terms of the supplied and predicted proteins in the same way, so that they can be compared
    //
    if (!skip_eggnog || (!skip_interproscan && !skip_go_summary)) {
        if (skip_interproscan) {
            ch_interproscan = ch_go_proteins.map { meta, _fasta -> [ meta, [] ] }
        } else if (!skip_go_summary) {
            // The predicted proteins have been through InterProScan already
            INTERPROSCAN_SUPPLIED (
                ch_supplied_proteins.map { meta, fasta -> [ [ id: "${meta.id}.supplied" ], fasta ] },
                ch_interproscan_db,
                interproscan_batch_size
            )
            ch_interproscan = ch_interproscan.mix(INTERPROSCAN_SUPPLIED.out.tsv)
        }

        GO_TERMS (
            ch_go_proteins,
            ch_interproscan,
            skip_eggnog,
            eggnog_db ? file(eggnog_db, checkIfExists: true) : null,
            skip_go_summary,
            skip_go_summary ? [] : file(go_obo, checkIfExists: true)
        )

        // One table with the GO terms of every annotation
        GO_TERMS.out.terms
            .map { _meta, tsv -> tsv }
            .collectFile(storeDir: "${outdir}/go_terms", name: 'go_terms.tsv', keepHeader: true, sort: { tsv -> tsv.name })

        ch_multiqc_files = ch_multiqc_files.mix(
            GO_TERMS.out.summary
                .map { _meta, tsv -> tsv }
                .collectFile(name: 'go_summary.tsv', keepHeader: true, sort: { tsv -> tsv.name })
        )
    }

    // Single-exon and overlapping genes of every annotation, for the MultiQC report
    ch_multiqc_files = ch_multiqc_files.mix(
        ch_gene_structure
            .map { _meta, tsv -> tsv }
            .collectFile(name: 'gene_structure.tsv', keepHeader: true, sort: { tsv -> tsv.name })
    )

    //
    // Collate and save software versions
    //
    def topic_versions = channel.topic("versions")
        .distinct()
        .branch { entry ->
            versions_file: entry instanceof Path
            versions_tuple: true
        }

    def topic_versions_string = topic_versions.versions_tuple
        .map { process, tool, version ->
            [ process[process.lastIndexOf(':')+1..-1], "  ${tool}: ${version}" ]
        }
        .groupTuple(by:0)
        .map { process, tool_versions ->
            tool_versions.unique().sort()
            "${process}:\n${tool_versions.join('\n')}"
        }

    def ch_collated_versions = softwareVersionsToYAML(ch_versions.mix(topic_versions.versions_file))
        .mix(topic_versions_string)
        .collectFile(
            storeDir: "${outdir}/pipeline_info",
            name:  'insectgenomeannotation_software_'  + 'mqc_'  + 'versions.yml',
            sort: true,
            newLine: true
        )

    //
    // MODULE: MultiQC
    //
    ch_multiqc_files = ch_multiqc_files.mix(ch_collated_versions)
    def ch_summary_params = paramsSummaryMap(workflow, parameters_schema: "nextflow_schema.json")
    def ch_workflow_summary = channel.value(paramsSummaryMultiqc(ch_summary_params))
    ch_multiqc_files = ch_multiqc_files.mix(ch_workflow_summary.collectFile(name: 'workflow_summary_mqc.yaml'))
    def ch_multiqc_custom_methods_description = multiqc_methods_description
        ? file(multiqc_methods_description, checkIfExists: true)
        : file("${projectDir}/assets/methods_description_template.yml", checkIfExists: true)
    def ch_methods_description = ch_evidence
        .toSortedList { a, b -> a.genome <=> b.genome }
        .map { genomes -> methodsDescriptionText(ch_multiqc_custom_methods_description, genomes) }
    def ch_methods_file = ch_methods_description.collectFile(name: 'methods_description_mqc.yaml', sort: true)
    ch_multiqc_files = ch_multiqc_files.mix(ch_methods_file)
    MULTIQC(
        ch_multiqc_files.flatten().collect().map { files ->
            [
                [id: 'insectgenomeannotation'],
                files,
                multiqc_config
                    ? file(multiqc_config, checkIfExists: true)
                    : file("${projectDir}/assets/multiqc_config.yml", checkIfExists: true),
                multiqc_logo ? file(multiqc_logo, checkIfExists: true) : [],
                [],
                [],
            ]
        }
    )

    //
    // MODULE: Word document that shows what happened to each genome. It uses the tables of the report
    //
    if (!skip_run_summary) {
        def ch_run = ch_evidence
            .toSortedList { a, b -> a.genome <=> b.genome }
            .map { genomes -> runDetails(genomes, ch_summary_params) }
            .collectFile(name: 'run.json')

        RUNSUMMARY (
            MULTIQC.out.data
                .combine(ch_run)
                .combine(ch_methods_file)
                .combine(ch_collated_versions)
                .map { _meta, data, run, methods, versions -> [ [ id: 'run_summary' ], run, data, methods, versions ] }
        )
    }

    emit:
    multiqc_report = MULTIQC.out.report.map { _meta, report -> [report] }.toList() // channel: /path/to/multiqc_report.html
    versions       = ch_versions                 // channel: [ path(versions.yml) ]
}

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    FUNCTIONS
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

//
// Number and length of the hidden copies of duplicated regions in an assembly, as a line of a table. The regions in the
// BED file don't overlap
//
def duplicatesSummary(meta, bed, sizes) {
    def regions = bed.readLines().findAll { line -> line.trim() }.collect { line -> line.tokenize('\t') }
    def hidden_bp = regions.sum(0L) { fields -> fields[2].toLong() - fields[1].toLong() }
    def assembly_bp = sizes.readLines().findAll { line -> line.trim() }.sum(0L) { line -> line.tokenize('\t')[1].toLong() }
    def hidden_pct = assembly_bp ? String.format('%.2f', 100 * hidden_bp / assembly_bp) : '0.00'
    return [ meta.id, regions.size(), hidden_bp, assembly_bp, hidden_pct ].join('\t')
}

//
// Evidence for the genes of a genome when RNA-seq is turned off, in the same form as from RNASEQ_EVIDENCE
//
def proteinEvidence(genome) {
    return [ genome: genome, label: 'Proteins only', full: false, libraries: 0, enough_reads: 0, unique_reads: 0L, public_runs: false, note: 'RNA-seq is turned off' ]
}

//
// Evidence for the genes of a genome, and whether it was annotated, as a line of a table
//
def evidenceRow(genome) {
    def notes = [ genome.failed_step ? "${genome.failed_step} failed so there is no annotation" : '', genome.note ].findAll { note -> note }
    return [ genome.genome, genome.failed_step ? 'no' : 'yes', genome.label, genome.libraries, genome.enough_reads, genome.unique_reads, notes.join('; ') ].join('\t')
}

//
// Stop if there are no annotations at all, as then the problem is unlikely to be the genomes. The table is saved first
//
def checkAnnotated(table) {
    def rows = table.readLines().drop(1).collect { line -> line.split('\t', -1) }
    if (rows && rows.every { row -> row[1] == 'no' }) {
        error("Genes could not be predicted for any genome: ${rows.collect { row -> "${row[0]} (${row[6]})" }.join(', ')}. The log has the folder of each step that failed. Look for the reason in its '.command.err' and 'braker.log' files.")
    }
    return table
}

//
// Warning that lists the genomes with less evidence than the others
//
def evidenceWarning(genomes) {
    return "These genomes have less evidence for their genes. They are still annotated, but don't compare them with the others in the same way:\n" +
        genomes.collect { genome -> "  - ${genome.genome}: ${genome.label} (${genome.note})" }.join('\n')
}

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    THE END
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/
