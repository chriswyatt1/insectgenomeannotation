//
// Subworkflow with functionality specific to the chriswyatt1/insectgenomeannotation pipeline
//

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    IMPORT FUNCTIONS / MODULES / SUBWORKFLOWS
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

include { UTILS_NFSCHEMA_PLUGIN     } from '../../nf-core/utils_nfschema_plugin'
include { paramsSummaryMap          } from 'plugin/nf-schema'
include { samplesheetToList         } from 'plugin/nf-schema'
include { paramsHelp                } from 'plugin/nf-schema'
include { completionSummary         } from '../../nf-core/utils_nfcore_pipeline'
include { UTILS_NFCORE_PIPELINE     } from '../../nf-core/utils_nfcore_pipeline'
include { UTILS_NEXTFLOW_PIPELINE   } from '../../nf-core/utils_nextflow_pipeline'

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    SUBWORKFLOW TO INITIALISE PIPELINE
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

workflow PIPELINE_INITIALISATION {

    take:
    version           // boolean: Display version and exit
    validate_params   // boolean: Boolean whether to validate parameters against the schema at runtime
    monochrome_logs   // boolean: Do not use coloured log outputs
    nextflow_cli_args //   array: List of positional nextflow CLI args
    outdir            //  string: The output directory where the results will be saved
    input             //  string: Path to input samplesheet
    rnaseq_input      //  string: Path to samplesheet of RNA-seq libraries, or null
    help              // boolean: Display help message and exit
    help_full         // boolean: Show the full help message
    show_hidden       // boolean: Show hidden parameters in the help message

    main:

    ch_versions = channel.empty()

    //
    // Print version and exit if required and dump pipeline parameters to JSON file
    //
    UTILS_NEXTFLOW_PIPELINE (
        version,
        true,
        outdir,
        workflow.profile.tokenize(',').intersect(['conda', 'mamba']).size() >= 1
    )

    //
    // Validate parameters and generate parameter summary to stdout
    //

    def before_text = """\
        This pipeline is in development, and its results have not been checked on full genomes.
        It is an adaptation to Nextflow of the annotation method and scripts of Alex-cdea:
        https://github.com/Alex-cdea/Gene_annotation_source_drives_artefacts_in_comparative_genomics
        """.stripIndent()
    def after_text = ""
    if (monochrome_logs) {
        before_text = before_text.replaceAll(/\033\[[0-9;]*m/, '')
    }

    command = "nextflow run ${workflow.manifest.name} -profile <docker/singularity/.../institute> --input samplesheet.csv --outdir <OUTDIR>"

    UTILS_NFSCHEMA_PLUGIN (
        workflow,
        validate_params,
        null,
        help,
        help_full,
        show_hidden,
        before_text,
        after_text,
        command,
        null
    )

    //
    // Check config provided to the pipeline
    //
    UTILS_NFCORE_PIPELINE (
        nextflow_cli_args
    )

    //
    // Check parameters that depend on each other
    //
    validateInputParameters()

    //
    // Create channel from input file provided through params.input
    //

    channel
        .fromList(samplesheetToList(input, "${projectDir}/assets/schema_input.json"))
        .map { meta, fasta, gff ->
            [ meta, getSamplesheetFile(fasta, input), gff ? getSamplesheetFile(gff, input) : [] ]
        }
        .set { ch_samplesheet }

    //
    // Create channel from the user's own RNA-seq libraries provided through params.rnaseq_input
    //
    def ch_rnaseq = channel.empty()
    if (rnaseq_input) {
        def genomes = samplesheetToList(input, "${projectDir}/assets/schema_input.json").collect { row -> row[0].id }
        def libraries = samplesheetToList(rnaseq_input, "${projectDir}/assets/schema_rnaseq_input.json")
        validateRnaseqSamplesheet(libraries, genomes)
        ch_rnaseq = channel
            .fromList(libraries)
            .map { meta, fastq_1, fastq_2, accession ->
                def reads = [ fastq_1, fastq_2 ].findAll { path -> path }.collect { path -> getSamplesheetFile(path, rnaseq_input) }
                [ meta.genome, reads, accession ?: '' ]
            }
    }

    emit:
    samplesheet = ch_samplesheet
    rnaseq      = ch_rnaseq
    versions    = ch_versions
}

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    SUBWORKFLOW FOR PIPELINE COMPLETION
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

workflow PIPELINE_COMPLETION {

    take:
    monochrome_logs // boolean: Disable ANSI colour codes in log output

    main:

    //
    // Completion email and summary
    //
    workflow.onComplete {

        completionSummary(monochrome_logs)

    }

    workflow.onError {
        log.error "Pipeline failed. Please refer to troubleshooting docs for common issues: https://nf-co.re/docs/running/troubleshooting"
    }
}

/*
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    FUNCTIONS
~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
*/

//
// Check parameters that depend on each other, which the schema can't do
//
def validateInputParameters() {
    if (!params.skip_repeats && params.te_tool == 'repeatmasker' && !params.te_library) {
        error("'--te_tool repeatmasker' needs a file of known repeats. Please set '--te_library', or use 'hite' or 'repeatmodeler' to find new repeats.")
    }
    if (!params.skip_gene_prediction && !params.protein_db) {
        error("Gene prediction needs a file of proteins from related species. Please set '--protein_db', or use '--skip_gene_prediction'. The usage documentation suggests where to get one.")
    }
    if (!params.skip_gene_prediction && !params.skip_interproscan && params.interproscan_db && !file("${params.interproscan_db}/pfam/35.0").exists()) {
        error("'--interproscan_db' must be the 'data' folder of InterProScan 5.59-91.0, but ${params.interproscan_db} doesn't have the databases of that version. If you don't set it, the pipeline downloads them.")
    }
    if (!params.skip_eggnog && params.eggnog_db) {
        def missing = [ 'eggnog.db', 'eggnog_proteins.dmnd' ].findAll { name -> !file("${params.eggnog_db}/${name}").exists() }
        if (missing) {
            error("'--eggnog_db' must be a folder with the eggNOG 5.0.2 database, but ${params.eggnog_db} doesn't have ${missing.join(' or ')}. If you don't set it, the pipeline downloads the database.")
        }
    }
    if (!params.skip_eggnog && !params.skip_gene_prediction && params.skip_annotation_qc) {
        log.warn("The predicted genes won't get GO terms from eggNOG-mapper, because '--skip_annotation_qc' skips the step that makes their proteins.")
    }
}

//
// Check that each RNA-seq library belongs to a genome, and that its name is only used once for that genome
//
def validateRnaseqSamplesheet(libraries, genomes) {
    def unknown = libraries.collect { library -> library[0].genome }.unique().findAll { genome -> !(genome in genomes) }
    if (unknown) {
        error("Please check the RNA-seq samplesheet: ${unknown.join(', ')} not found in the main samplesheet")
    }
    def names = libraries.findAll { library -> library[1] }.collect { library -> "${library[0].genome}: ${library[1].tokenize('/')[-1]}" }
    def repeated = names.countBy { name -> name }.findAll { _name, count -> count > 1 }.keySet()
    if (repeated) {
        error("Please check the RNA-seq samplesheet: file names must be different for each library of a genome. Found more than once for ${repeated.join(', ')}")
    }
}

//
// Get a file listed in the samplesheet. Relative paths start from the samplesheet's folder
//
def getSamplesheetFile(path, samplesheet) {
    def is_absolute = path.startsWith('/') || path.contains('://')
    return file(is_absolute ? path : file(samplesheet).parent.resolve(path), checkIfExists: true)
}

//
// Generate methods description for MultiQC
//
def toolCitationText() {
    // TODO nf-core: Optionally add in-text citation tools to this list.
    // Can use ternary operators to dynamically construct based conditions, e.g. params["run_xyz"] ? "Tool (Foo et al. 2023)" : "",
    // Uncomment function in methodsDescriptionText to render in MultiQC report
    def citation_text = [
            "Tools used in the workflow included:",
            "SAMtools (Danecek et al. 2021),",
            "MultiQC (Ewels et al. 2016)",
            "."
        ].join(' ').trim()

    return citation_text
}

def toolBibliographyText() {
    // TODO nf-core: Optionally add bibliographic entries to this list.
    // Can use ternary operators to dynamically construct based conditions, e.g. params["run_xyz"] ? "<li>Author (2023) Pub name, Journal, DOI</li>" : "",
    // Uncomment function in methodsDescriptionText to render in MultiQC report
    def reference_text = [
            "<li>Danecek, P., Bonfield, J. K., Liddle, J., Marshall, J., Ohan, V., Pollard, M. O., Whitwham, A., Keane, T., McCarthy, S. A., Davies, R. M., & Li, H. (2021). Twelve years of SAMtools and BCFtools. GigaScience, 10(2), giab008. doi: 10.1093/gigascience/giab008</li>",
            "<li>Ewels, P., Magnusson, M., Lundin, S., & Käller, M. (2016). MultiQC: summarize analysis results for multiple tools and samples in a single report. Bioinformatics , 32(19), 3047–3048. doi: /10.1093/bioinformatics/btw354</li>"
        ].join(' ').trim()

    return reference_text
}

def methodsDescriptionText(mqc_methods_yaml) {
    // Convert  to a named map so can be used as with familiar NXF ${workflow} variable syntax in the MultiQC YML file
    def meta = [:]
    meta.workflow = workflow.toMap()
    meta["manifest_map"] = workflow.manifest.toMap()

    // Pipeline DOI
    if (meta.manifest_map.doi) {
        // Using a loop to handle multiple DOIs
        // Removing `https://doi.org/` to handle pipelines using DOIs vs DOI resolvers
        // Removing ` ` since the manifest.doi is a string and not a proper list
        def temp_doi_ref = ""
        def manifest_doi = meta.manifest_map.doi.tokenize(",")
        manifest_doi.each { doi_ref ->
            temp_doi_ref += "(doi: <a href=\'https://doi.org/${doi_ref.replace("https://doi.org/", "").replace(" ", "")}\'>${doi_ref.replace("https://doi.org/", "").replace(" ", "")}</a>), "
        }
        meta["doi_text"] = temp_doi_ref.substring(0, temp_doi_ref.length() - 2)
    } else meta["doi_text"] = ""
    meta["nodoi_text"] = meta.manifest_map.doi ? "" : "<li>If available, make sure to update the text to include the Zenodo DOI of version of the pipeline used. </li>"

    // Tool references
    meta["tool_citations"] = ""
    meta["tool_bibliography"] = ""

    // TODO nf-core: Only uncomment below if logic in toolCitationText/toolBibliographyText has been filled!
    // meta["tool_citations"] = toolCitationText().replaceAll(", \\.", ".").replaceAll("\\. \\.", ".").replaceAll(", \\.", ".")
    // meta["tool_bibliography"] = toolBibliographyText()


    def methods_text = mqc_methods_yaml.text

    def engine =  new groovy.text.SimpleTemplateEngine()
    def description_html = engine.createTemplate(methods_text).make(meta)

    return description_html.toString()
}
