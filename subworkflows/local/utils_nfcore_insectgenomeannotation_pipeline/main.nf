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
    // Ask before downloading databases that could fill the user's disk. Stubs don't download anything
    //
    def missing = missingDatabases(samplesheetToList(input, "${projectDir}/assets/schema_input.json").any { row -> row[2] })
    if (missing && !params.download_databases && !workflow.stubRun) {
        error(databaseInstructions(missing))
    }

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
    evidence_table  //  string: Path to the table of the evidence for each genome, or null if there isn't one

    main:

    //
    // Completion email and summary
    //
    workflow.onComplete {

        completionSummary(monochrome_logs)

        // The first warning about this can be days earlier
        remindOfEvidence(evidence_table)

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
// Warn at the end of a run that some genomes have less evidence. 'workflow' and 'log' work here, but not in onComplete itself
//
def remindOfEvidence(evidence_table) {
    def reminder = workflow.success ? evidenceReminder(evidence_table) : ''
    if (reminder) {
        log.warn(reminder)
    }
}

//
// Say how many genomes have no annotation, or less evidence for their genes than the others, or nothing if they are all the same
//
def evidenceReminder(evidence_table) {
    def table = evidence_table ? file(evidence_table) : null
    if (!table?.exists()) {
        return ''
    }
    def rows = table.readLines().drop(1).collect { line -> line.tokenize('\t') }
    def failed = rows.findAll { row -> row[1] == 'no' }.collect { row -> row[0] }
    def less = rows.count { row -> row[1] == 'yes' && row[2] != 'RNA-seq and proteins' }
    def messages = []
    if (failed) {
        messages << "Genes could not be predicted for ${failed.join(', ')}, so ${failed.size() == 1 ? 'it has' : 'they have'} no annotation."
    }
    if (less) {
        messages << "${less} of the genomes ${less == 1 ? 'has' : 'have'} less evidence than RNA-seq and proteins."
    }
    return messages ? "${messages.join(' ')} See ${table} or the report before you compare the genomes." : ''
}

//
// Large databases that this run needs, but that the user hasn't given. Smaller ones are downloaded without asking
//
def missingDatabases(has_annotations) {
    def missing = []
    def has_supplied = has_annotations && !params.skip_input_gff_qc
    if (!params.skip_interproscan && !params.interproscan_db && (!params.skip_gene_prediction || (has_supplied && !params.skip_go_summary))) {
        missing << "InterProScan 5.78-109.0, to find protein domains and GO terms: 7 GB, or 52 GB and 87,000 files after unpacking.\n    Give its folder with '--interproscan_db', or leave this step out with '--skip_interproscan'."
    }
    def has_proteins = has_supplied || (!params.skip_gene_prediction && !params.skip_annotation_qc)
    if (!params.skip_eggnog && !params.eggnog_db && has_proteins) {
        missing << "eggNOG 5.0.2, to find GO terms: 12 GB, or 48 GB after unpacking.\n    Give its folder with '--eggnog_db', or leave this step out with '--skip_eggnog'."
    }
    return missing
}

//
// Tell the user how to get the databases that are missing
//
def databaseInstructions(missing) {
    return "This run needs large databases that you haven't given:\n\n" +
        missing.collect { database -> "  - ${database}" }.join('\n') +
        "\n\nIt is best to download them once, and use the same copy for every run. Your cluster may already have them. See\n" +
        "${workflow.manifest.homePage}/blob/${workflow.revision ?: 'dev'}/docs/usage.md#databases\n\n" +
        "To let the pipeline download them for this run, add '--download_databases'."
}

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
    if (!params.skip_interproscan && params.interproscan_db && !file("${params.interproscan_db}/pfam/38.2").exists()) {
        error("'--interproscan_db' must be the 'data' folder of InterProScan 5.78-109.0, but ${params.interproscan_db} doesn't have the databases of that version. The usage documentation says how to download them.")
    }
    if (!params.skip_eggnog && params.eggnog_db) {
        def missing = [ 'eggnog.db', 'eggnog_proteins.dmnd' ].findAll { name -> !file("${params.eggnog_db}/${name}").exists() }
        if (missing) {
            error("'--eggnog_db' must be a folder with the eggNOG 5.0.2 database, but ${params.eggnog_db} doesn't have ${missing.join(' or ')}. The usage documentation says how to download the database.")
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
// The steps that ran, as sentences for the methods description. Each {tool} is replaced by its name and citation from
// toolReferences(). 'genomes' has the evidence that each genome had, from RNASEQ_EVIDENCE
//
def methodsSteps(genomes) {
    def with_rnaseq = genomes.findAll { genome -> genome.libraries && !genome.failed_step }
    def proteins_only = genomes.findAll { genome -> !genome.libraries && !genome.failed_step }
    def failed = genomes.findAll { genome -> genome.failed_step }
    def steps = [ 'Assemblies were indexed with {samtools}.' ]
    if (!params.skip_quast) {
        steps << 'Assembly statistics were calculated with {quast}.'
    }
    if (!params.skip_busco) {
        steps << "The completeness of assemblies and annotations was measured with {busco} and the ${params.busco_lineage} lineage."
    }
    if (!params.skip_input_gff_qc || (!params.skip_gene_prediction && !params.skip_annotation_qc)) {
        steps << 'Gene models were checked with {agat}, and overlapping genes were found with {genomicranges}.'
    }
    if (params.fcsgx_db) {
        steps << 'Contamination was reported with {fcsgx}.'
    }
    if (!params.skip_duplicates) {
        steps << "Regions longer than ${String.format('%,d', params.duplicate_min_length as long)} bp that are present twice in an assembly were found by aligning it with itself using {minimap2}, and one copy was hidden with {bedtools}."
    }
    if (!params.skip_repeats) {
        if (params.compat_mode == 'standard') {
            steps << 'Existing masking was removed from the assemblies with {seqkit}.'
        }
        if (params.te_tool == 'hite') {
            steps << "Transposable elements were found with {hite}, and those longer than ${String.format('%,d', params.te_mask_min_length as long)} bp were soft-masked with {bedtools}."
        } else if (params.te_tool == 'repeatmodeler') {
            steps << 'A library of repeats was made for each assembly with {repeatmodeler}, and repeats were soft-masked with {repeatmasker}.'
        } else {
            steps << 'Repeats from the library supplied were soft-masked with {repeatmasker}.'
        }
        if (!params.skip_input_gff_qc && !params.skip_te_proteins) {
            steps << 'In supplied annotations, transcripts that overlap a transposable element on the same strand by at least 85% of both lengths were found with {bedtools}, and their proteins were removed.'
        }
    }
    if (params.evidence == 'rnaprot') {
        def public_runs = genomes.any { genome -> genome.public_runs }
        if (public_runs) {
            steps << 'Public RNA-seq runs were found with {entrezdirect} and downloaded with the {sratools}.'
        }
        if (genomes.any { genome -> genome.libraries }) {
            steps << 'RNA-seq reads were trimmed with {trimmomatic}, checked with {fastqc} and mapped with {hisat2}.'
        }
        if (public_runs && params.compat_mode != 'original') {
            steps << "Public runs with fewer than ${String.format('%,d', params.min_mapped_reads as long)} uniquely mapped reads were only used for genomes that had fewer than ${params.sra_runs} better ones."
        }
    }
    if (!params.skip_gene_prediction) {
        if (with_rnaseq) {
            steps << 'Genes were predicted with {braker3}, using the RNA-seq alignments and proteins from related species.'
        }
        if (proteins_only) {
            steps << (with_rnaseq
                ? "There was no usable RNA-seq for ${proteins_only.collect { genome -> genome.genome }.join(', ')}, so genes were predicted from proteins only, using hints made with {prothint}."
                : 'Genes were predicted with {braker3}, using hints made with {prothint} from proteins of related species.')
        }
        def less = with_rnaseq.findAll { genome -> !genome.full }
        if (less) {
            steps << "The RNA-seq was not equivalent for every genome: ${less.collect { genome -> "${genome.genome} (${genome.note})" }.join('; ')}."
        }
        if (failed) {
            steps << "Genes could not be predicted for ${failed.collect { genome -> genome.genome }.join(', ')}."
        }
        if (!params.skip_duplicates) {
            steps << 'Predicted genes in the hidden copies of duplicated regions were removed with {bedtools} and {agat}.'
        }
        if (!params.skip_swissprot) {
            steps << 'Predicted proteins were compared with {uniprot} using {blast}.'
        }
        if (!params.skip_interproscan) {
            steps << 'Domains and families in the predicted proteins were found with {interproscan}, using the {interpro} databases.'
        }
        if (!params.skip_swissprot || !params.skip_interproscan) {
            steps << 'These functions were added to the annotation with {agat}.'
        }
    }
    if (!params.skip_eggnog) {
        steps << 'GO terms were assigned with {eggnogmapper}, using {diamond} and the database of {eggnog}.'
    }
    if (!params.skip_go_summary) {
        if (!params.skip_interproscan) {
            steps << "GO terms were ${params.skip_eggnog ? '' : 'also '}taken from the {interpro} entries that {interproscan} found in the protein of the longest transcript of each gene."
        }
        if (!params.skip_eggnog || !params.skip_interproscan) {
            steps << "The more general terms above each one were added from {go}, and the genes with each term were counted${params.skip_eggnog || params.skip_interproscan ? '' : ', separately for terms from both tools and from only one'}."
        }
    }
    steps << 'The report was made with {multiqc}.'
    return steps
}

//
// Name, short citation and reference of each tool. The references are the ones in CITATIONS.md
//
def toolReferences() {
    return [
        agat          : [ 'AGAT', 'Dainat', 'Dainat J. AGAT: Another Gff Analysis Toolkit to handle annotations in any GTF/GFF format. Zenodo. doi: <a href="https://doi.org/10.5281/zenodo.3552717">10.5281/zenodo.3552717</a>' ],
        bedtools      : [ 'BEDTools', 'Quinlan and Hall 2010', 'Quinlan AR, Hall IM. BEDTools: a flexible suite of utilities for comparing genomic features. Bioinformatics. 2010 Mar 15;26(6):841-2. doi: <a href="https://doi.org/10.1093/bioinformatics/btq033">10.1093/bioinformatics/btq033</a>' ],
        blast         : [ 'BLAST+', 'Camacho et al. 2009', 'Camacho C, Coulouris G, Avagyan V, Ma N, Papadopoulos J, Bealer K, Madden TL. BLAST+: architecture and applications. BMC Bioinformatics. 2009 Dec 15;10:421. doi: <a href="https://doi.org/10.1186/1471-2105-10-421">10.1186/1471-2105-10-421</a>' ],
        braker3       : [ 'BRAKER3', 'Gabriel et al. 2024', 'Gabriel L, Brůna T, Hoff KJ, Ebel M, Lomsadze A, Borodovsky M, Stanke M. BRAKER3: Fully automated genome annotation using RNA-seq and protein evidence with GeneMark-ETP, AUGUSTUS, and TSEBRA. Genome Res. 2024 Jun 25;34(5):769-777. doi: <a href="https://doi.org/10.1101/gr.278090.123">10.1101/gr.278090.123</a>' ],
        busco         : [ 'BUSCO', 'Manni et al. 2021', 'Manni M, Berkeley MR, Seppey M, Simão FA, Zdobnov EM. BUSCO Update: Novel and Streamlined Workflows along with Broader and Deeper Phylogenetic Coverage for Scoring of Eukaryotic, Prokaryotic, and Viral Genomes. Mol Biol Evol. 2021 Sep 27;38(10):4647-4654. doi: <a href="https://doi.org/10.1093/molbev/msab199">10.1093/molbev/msab199</a>' ],
        diamond       : [ 'DIAMOND', 'Buchfink et al. 2021', 'Buchfink B, Reuter K, Drost HG. Sensitive protein alignments at tree-of-life scale using DIAMOND. Nat Methods. 2021 Apr;18(4):366-368. doi: <a href="https://doi.org/10.1038/s41592-021-01101-x">10.1038/s41592-021-01101-x</a>' ],
        eggnog        : [ 'eggNOG 5.0', 'Huerta-Cepas et al. 2019', 'Huerta-Cepas J, Szklarczyk D, Heller D, Hernández-Plaza A, Forslund SK, Cook H, Mende DR, Letunic I, Rattei T, Jensen LJ, von Mering C, Bork P. eggNOG 5.0: a hierarchical, functionally and phylogenetically annotated orthology resource based on 5090 organisms and 2502 viruses. Nucleic Acids Res. 2019 Jan 8;47(D1):D309-D314. doi: <a href="https://doi.org/10.1093/nar/gky1085">10.1093/nar/gky1085</a>' ],
        eggnogmapper  : [ 'eggNOG-mapper', 'Cantalapiedra et al. 2021', 'Cantalapiedra CP, Hernández-Plaza A, Letunic I, Bork P, Huerta-Cepas J. eggNOG-mapper v2: Functional Annotation, Orthology Assignments, and Domain Prediction at the Metagenomic Scale. Mol Biol Evol. 2021 Dec 9;38(12):5825-5829. doi: <a href="https://doi.org/10.1093/molbev/msab293">10.1093/molbev/msab293</a>' ],
        entrezdirect  : [ 'Entrez Direct', 'Kans 2013', 'Kans J. Entrez Direct: E-utilities on the Unix Command Line. In: Entrez Programming Utilities Help [Internet]. Bethesda (MD): National Center for Biotechnology Information (US); 2013-.' ],
        fcsgx         : [ 'FCS-GX', 'Astashyn et al. 2024', 'Astashyn A, Tvedte ES, Sweeney D, Sapojnikov V, Bouk N, Joukov V, Mozes E, Strope PK, Sylla PM, Wagner L, Bidwell SL, Brown LC, Clark K, Davis EW, Smith-White B, Hlavina W, Pruitt KD, Schneider VA, Murphy TD. Rapid and sensitive detection of genome contamination at scale with FCS-GX. Genome Biol. 2024 Feb 26;25(1):60. doi: <a href="https://doi.org/10.1186/s13059-024-03198-7">10.1186/s13059-024-03198-7</a>' ],
        fastqc        : [ 'FastQC', 'Andrews 2010', 'Andrews, S. (2010). FastQC: A Quality Control Tool for High Throughput Sequence Data [Online].' ],
        genomicranges : [ 'GenomicRanges', 'Lawrence et al. 2013', 'Lawrence M, Huber W, Pagès H, Aboyoun P, Carlson M, Gentleman R, Morgan MT, Carey VJ. Software for computing and annotating genomic ranges. PLoS Comput Biol. 2013;9(8):e1003118. doi: <a href="https://doi.org/10.1371/journal.pcbi.1003118">10.1371/journal.pcbi.1003118</a>' ],
        go            : [ 'the Gene Ontology', 'Gene Ontology Consortium 2023', 'Gene Ontology Consortium; Aleksander SA, Balhoff J, Carbon S, Cherry JM, Drabkin HJ, et al. The Gene Ontology knowledgebase in 2023. Genetics. 2023 May 4;224(1):iyad031. doi: <a href="https://doi.org/10.1093/genetics/iyad031">10.1093/genetics/iyad031</a>' ],
        hisat2        : [ 'HISAT2', 'Kim et al. 2019', 'Kim D, Paggi JM, Park C, Bennett C, Salzberg SL. Graph-based genome alignment and genotyping with HISAT2 and HISAT-genotype. Nat Biotechnol. 2019 Aug;37(8):907-915. doi: <a href="https://doi.org/10.1038/s41587-019-0201-4">10.1038/s41587-019-0201-4</a>' ],
        hite          : [ 'HiTE', 'Hu et al. 2024', 'Hu K, Ni P, Xu M, Zou Y, Chang J, Gao X, Li Y, Ruan J, Hu B, Wang J. HiTE: a fast and accurate dynamic boundary adjustment approach for full-length transposable element detection and annotation. Nat Commun. 2024 Jul 2;15(1):5573. doi: <a href="https://doi.org/10.1038/s41467-024-49912-8">10.1038/s41467-024-49912-8</a>' ],
        interpro      : [ 'InterPro', 'Blum et al. 2025', 'Blum M, Andreeva A, Florentino LC, Chuguransky SR, Grego T, Hobbs E, et al. InterPro: the protein sequence classification resource in 2025. Nucleic Acids Res. 2025 Jan 6;53(D1):D444-D456. doi: <a href="https://doi.org/10.1093/nar/gkae1082">10.1093/nar/gkae1082</a>' ],
        interproscan  : [ 'InterProScan', 'Jones et al. 2014', 'Jones P, Binns D, Chang HY, Fraser M, Li W, McAnulla C, McWilliam H, Maslen J, Mitchell A, Nuka G, Pesseat S, Quinn AF, Sangrador-Vegas A, Scheremetjew M, Yong SY, Lopez R, Hunter S. InterProScan 5: genome-scale protein function classification. Bioinformatics. 2014 May 1;30(9):1236-40. doi: <a href="https://doi.org/10.1093/bioinformatics/btu031">10.1093/bioinformatics/btu031</a>' ],
        minimap2      : [ 'minimap2', 'Li 2018', 'Li H. Minimap2: pairwise alignment for nucleotide sequences. Bioinformatics. 2018 Sep 15;34(18):3094-3100. doi: <a href="https://doi.org/10.1093/bioinformatics/bty191">10.1093/bioinformatics/bty191</a>' ],
        multiqc       : [ 'MultiQC', 'Ewels et al. 2016', 'Ewels P, Magnusson M, Lundin S, Käller M. MultiQC: summarize analysis results for multiple tools and samples in a single report. Bioinformatics. 2016 Oct 1;32(19):3047-8. doi: <a href="https://doi.org/10.1093/bioinformatics/btw354">10.1093/bioinformatics/btw354</a>' ],
        prothint      : [ 'ProtHint', 'Brůna et al. 2020', 'Brůna T, Lomsadze A, Borodovsky M. GeneMark-EP+: eukaryotic gene prediction with self-training in the space of genes and proteins. NAR Genom Bioinform. 2020 Jun;2(2):lqaa026. doi: <a href="https://doi.org/10.1093/nargab/lqaa026">10.1093/nargab/lqaa026</a>' ],
        quast         : [ 'QUAST', 'Mikheenko et al. 2018', 'Mikheenko A, Prjibelski A, Saveliev V, Antipov D, Gurevich A. Versatile genome assembly evaluation with QUAST-LG. Bioinformatics. 2018 Jul 1;34(13):i142-i150. doi: <a href="https://doi.org/10.1093/bioinformatics/bty266">10.1093/bioinformatics/bty266</a>' ],
        repeatmasker  : [ 'RepeatMasker', 'Smit et al. 2013-2015', 'Smit AFA, Hubley R, Green P. RepeatMasker Open-4.0. 2013-2015 [Online].' ],
        repeatmodeler : [ 'RepeatModeler', 'Flynn et al. 2020', 'Flynn JM, Hubley R, Goubert C, Rosen J, Clark AG, Feschotte C, Smit AF. RepeatModeler2 for automated genomic discovery of transposable element families. Proc Natl Acad Sci U S A. 2020 Apr 28;117(17):9451-9457. doi: <a href="https://doi.org/10.1073/pnas.1921046117">10.1073/pnas.1921046117</a>' ],
        samtools      : [ 'SAMtools', 'Danecek et al. 2021', 'Danecek P, Bonfield JK, Liddle J, Marshall J, Ohan V, Pollard MO, Whitwham A, Keane T, McCarthy SA, Davies RM, Li H. Twelve years of SAMtools and BCFtools. Gigascience. 2021 Feb 16;10(2):giab008. doi: <a href="https://doi.org/10.1093/gigascience/giab008">10.1093/gigascience/giab008</a>' ],
        seqkit        : [ 'SeqKit', 'Shen et al. 2016', 'Shen W, Le S, Li Y, Hu F. SeqKit: A Cross-Platform and Ultrafast Toolkit for FASTA/Q File Manipulation. PLoS One. 2016 Oct 5;11(10):e0163962. doi: <a href="https://doi.org/10.1371/journal.pone.0163962">10.1371/journal.pone.0163962</a>' ],
        sratools      : [ 'SRA Toolkit', 'SRA Toolkit Development Team', 'SRA Toolkit Development Team. SRA Toolkit. National Center for Biotechnology Information.' ],
        trimmomatic   : [ 'Trimmomatic', 'Bolger et al. 2014', 'Bolger AM, Lohse M, Usadel B. Trimmomatic: a flexible trimmer for Illumina sequence data. Bioinformatics. 2014 Aug 1;30(15):2114-20. doi: <a href="https://doi.org/10.1093/bioinformatics/btu170">10.1093/bioinformatics/btu170</a>' ],
        uniprot       : [ 'Swiss-Prot', 'UniProt Consortium 2025', 'UniProt Consortium. UniProt: the Universal Protein Knowledgebase in 2025. Nucleic Acids Res. 2025 Jan 6;53(D1):D609-D617. doi: <a href="https://doi.org/10.1093/nar/gkae1010">10.1093/nar/gkae1010</a>' ]
    ]
}

//
// Steps that the user turned off, or that need something that wasn't given, with the parameter that does this
//
def stepsNotRun() {
    def predict = !params.skip_gene_prediction
    def steps = [
        [ params.skip_quast, 'Assembly statistics with QUAST', '--skip_quast' ],
        [ params.skip_busco, 'Completeness with BUSCO', '--skip_busco' ],
        [ !params.fcsgx_db, 'Finding contamination with FCS-GX', '--fcsgx_db is not set' ],
        [ params.skip_duplicates, 'Finding duplicated regions', '--skip_duplicates' ],
        [ params.skip_repeats, 'Finding and masking repeats', '--skip_repeats' ],
        [ params.skip_input_gff_qc, 'Checking supplied annotations', '--skip_input_gff_qc' ],
        [ !params.skip_repeats && !params.skip_input_gff_qc && params.skip_te_proteins, 'Removing proteins of transposable elements from supplied annotations', '--skip_te_proteins' ],
        [ params.evidence != 'rnaprot', 'Using RNA-seq', "--evidence ${params.evidence}" ],
        [ params.evidence == 'rnaprot' && params.skip_sra_search, 'Looking for public RNA-seq', '--skip_sra_search' ],
        [ !predict, 'Predicting genes', '--skip_gene_prediction' ],
        [ predict && params.skip_braker_busco, 'Using BUSCO genes to predict genes', '--skip_braker_busco' ],
        [ predict && params.skip_annotation_qc, 'Checking predicted genes', '--skip_annotation_qc' ],
        [ predict && params.skip_swissprot, 'Comparing proteins with Swiss-Prot', '--skip_swissprot' ],
        [ params.skip_interproscan, 'Finding protein domains with InterProScan', '--skip_interproscan' ],
        [ params.skip_eggnog, 'Finding GO terms with eggNOG-mapper', '--skip_eggnog' ],
        [ params.skip_go_summary, 'Combining and counting GO terms', '--skip_go_summary' ],
    ]
    return steps.findAll { step -> step[0] }.collect { step -> [ step: step[1], option: step[2] ] }
}

//
// Details of the run for the Word document, as JSON. 'genomes' has the evidence that each genome had. The parameters don't
// include the group from Nextflow itself, which has the names of the user and their folders
//
def runDetails(genomes, summary_params) {
    def details = [
        pipeline: workflow.manifest.name,
        version: workflow.manifest.version,
        commit: workflow.commitId ?: '',
        nextflow: workflow.nextflow.version.toString(),
        started: workflow.start.toString(),
        profile: workflow.profile,
        containers: workflow.containerEngine ?: '',
        command: workflow.commandLine,
        home: workflow.homeDir.toString(),
        in_development: workflow.manifest.version.contains('dev'),
        genes_predicted: !params.skip_gene_prediction,
        genomes: genomes,
        not_run: stepsNotRun(),
        parameters: summary_params
            .findAll { group, _values -> group != 'Core Nextflow options' }
            .collectMany { _group, values -> values.collect { name, value -> [ name, value.toString() ] } }
            .collectEntries { entry -> entry }
    ]
    return groovy.json.JsonOutput.prettyPrint(groovy.json.JsonOutput.toJson(details))
}

//
// Generate methods description for MultiQC
//
def toolCitationText(genomes) {
    def references = toolReferences()
    return methodsSteps(genomes)
        .collect { sentence -> sentence.replaceAll(/\{(\w+)\}/) { _match, tool -> "${references[tool][0]} (${references[tool][1]})" } }
        .join(' ')
}

def toolBibliographyText(genomes) {
    def references = toolReferences()
    def tools = methodsSteps(genomes).collectMany { sentence -> (sentence =~ /\{(\w+)\}/).collect { match -> match[1] } }.unique()
    return references
        .findAll { tool, _reference -> tool in tools }
        .collect { _tool, reference -> "<li>${reference[2]}</li>" }
        .join(' ')
}

def methodsDescriptionText(mqc_methods_yaml, genomes) {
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

    // Tool references, for the steps that ran
    meta["tool_citations"] = toolCitationText(genomes)
    meta["tool_bibliography"] = toolBibliographyText(genomes)


    def methods_text = mqc_methods_yaml.text

    def engine =  new groovy.text.SimpleTemplateEngine()
    def description_html = engine.createTemplate(methods_text).make(meta)

    return description_html.toString()
}
