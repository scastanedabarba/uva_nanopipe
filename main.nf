nextflow.enable.dsl=2

include { PREP } from './modules/local/prep'
include { SUMMARIZE_PREP } from './modules/local/summarize_prep'
include { AUTOCYCLER_SUBSAMPLE } from './modules/local/autocycler_subsample'
include { AUTOCYCLER_ASSEMBLE } from './modules/local/autocycler_assemble'
include { AUTOCYCLER_WEIGHT } from './modules/local/autocycler_weight'
include { AUTOCYCLER_FINISH } from './modules/local/autocycler_finish'
include { SUMMARIZE_ASSEMBLIES } from './modules/local/summarize_assemblies'
include { RECORD_ASSEMBLY_INPUT } from './modules/local/record_assembly_input'

include { POLYPOLISH } from './modules/local/polypolish'
include { PYPOLCA } from './modules/local/pypolca'
include { FINALIZE_ASSEMBLY } from './modules/local/finalize_assembly'

// Accept the previous extended manifest column names as well.
def shortReadPair(row, isolate) {
    def paths = [row.ShortReads1 ?: row.R1, row.ShortReads2 ?: row.R2].collect { v ->
        def x = (v ?: '').trim()
        x.toUpperCase() in ['', 'NA', 'NONE'] ? '' : x
    }
    if (paths[0].isEmpty() != paths[1].isEmpty()) error "Both short reads must be supplied for ${isolate}"
    if (!paths[0]) return []
    def pair = paths.collect { x ->
        def f = file(x).toAbsolutePath().normalize()
        if (!f.isFile() || f.size() == 0) error "Missing or empty short read for ${isolate}: ${f}"
        f
    }
    if (pair[0] == pair[1]) error "Identical short-read paths for ${isolate}"
    return pair
}

workflow {
    main:
    if (!params.input) error 'Provide --input /path/to/linelist.csv'
    if (!(params.step in ['prep', 'assembly'])) error 'Specify --step prep or --step assembly'
    def input_csv = file(params.input)
    if (!input_csv.exists()) error "Input manifest does not exist: ${input_csv}"
    def audit = file("${params.outdir}/summary/provenance/${params.step}/${params.audit_id}").toAbsolutePath()
    java.nio.file.Files.createDirectories(audit)
    java.nio.file.Files.copy(input_csv.toAbsolutePath(), audit.resolve('input.csv'), java.nio.file.StandardCopyOption.REPLACE_EXISTING)


    if (params.step == 'prep') {
        samples_ch = Channel.fromPath(params.input).splitCsv(header: true).map { row ->
            def isolate = (row.Isolate ?: '').trim()
            def reads_path = (row.LongReads ?: '').trim()
            if ((isolate in ['.', '..']) || !(isolate ==~ /[A-Za-z0-9._-]+/)) error "Invalid Isolate in prep input: ${isolate}"
            if (!reads_path) error "Missing LongReads for ${isolate}"
            def reads = file(reads_path)
            if (!reads.exists() || !reads.isFile()) error "FASTQ not found for ${isolate}: ${reads}"
            shortReadPair(row, isolate)
            tuple(isolate, reads)
        }
        PREP(samples_ch)
        SUMMARIZE_PREP(PREP.out.prep_dir.collect(), Channel.value(input_csv))
    }
    else {
        // Assembly requires only the user-provided manifest, not preparation artifacts.
        def assembly_rows = Channel.fromPath(params.input).splitCsv(header: true).map { row ->
            def isolate = (row.Isolate ?: '').trim()
            if ((isolate in ['.', '..']) || !(isolate ==~ /[A-Za-z0-9._-]+/)) error "Invalid Isolate in assembly input: ${isolate}"
            def selected = (row.Assemble ?: 'true').trim().toLowerCase()
            if (!(selected in ['true', 'false'])) error "Assemble must be true/false for ${isolate}"
            if (selected == 'false') return null
            def reads_path = (row.LongReads ?: '').trim()
            def gs = (row.GenomeSize ?: '').trim()
            def depth = (row.MinReadDepth ?: '25').trim()
            if (!reads_path) error "Missing LongReads for selected isolate ${isolate}"
            def reads = file(reads_path)
            if (!reads.exists() || !reads.isFile()) error "FASTQ not found for ${isolate}: ${reads}"
            if (!(gs ==~ /[0-9]+/) || gs.toLong() <= 0L) error "Invalid GenomeSize for ${isolate}: ${gs}"
            if (!(depth ==~ /[0-9]+/) || depth.toInteger() <= 0) error "Invalid MinReadDepth for ${isolate}: ${depth}"
            tuple(isolate, reads, gs.toLong(), depth.toInteger(), shortReadPair(row, isolate))
        }.filter { it != null }

        // Save an exact copy of the supplied manifest (including skipped rows).
        RECORD_ASSEMBLY_INPUT(Channel.fromPath(params.input))
        AUTOCYCLER_SUBSAMPLE(assembly_rows.map { id, reads, gs, depth, pair -> tuple(id, reads, gs, depth) })

        assembly_jobs_ch = AUTOCYCLER_SUBSAMPLE.out.subsample_result.flatMap { isolate, subsample_dir ->
            def genome_size_file = file("${subsample_dir}/genome_size.txt")
            params.assemblers.collectMany { assembler ->
                ['01', '02', '03', '04'].collect { sample_id ->
                    tuple(isolate, assembler, sample_id,
                          file("${subsample_dir}/subsampled_reads/sample_${sample_id}.fastq"), genome_size_file)
                }
            }
        }
        AUTOCYCLER_ASSEMBLE(assembly_jobs_ch)
        def assemblies_per_isolate = params.assemblers.size() * 4
        assembly_grouped_ch = AUTOCYCLER_ASSEMBLE.out.assembly_result
            .map { assembly_dir -> tuple(assembly_dir.parent.parent.baseName, assembly_dir) }
            .groupTuple(by: 0, size: assemblies_per_isolate)
        weight_input_ch = assembly_grouped_ch.join(AUTOCYCLER_SUBSAMPLE.out.subsample_result)
            .map { isolate, assembly_dirs, subsample_dir -> tuple(isolate, assembly_dirs, subsample_dir) }
        AUTOCYCLER_WEIGHT(weight_input_ch)
        AUTOCYCLER_FINISH(AUTOCYCLER_WEIGHT.out.assemblies)
        consensus_ch = AUTOCYCLER_FINISH.out.final_dir.map { id, dir ->
            tuple(id, dir.resolve('consensus_assembly.fasta'))
        }
        routes = consensus_ch.join(assembly_rows.map { id, reads, gs, depth, pair -> tuple(id, pair) }, failOnDuplicate: true, failOnMismatch: true).branch {
            hybrid: it[2].size() == 2
            ont: true
        }
        POLYPOLISH(routes.hybrid.map { id, fasta, pair -> tuple(id, fasta, pair[0], pair[1]) })
        PYPOLCA(POLYPOLISH.out.polished.join(assembly_rows.filter { it[4].size() == 2 }.map { id, reads, gs, depth, pair -> tuple(id, pair[0], pair[1]) }, failOnDuplicate: true, failOnMismatch: true))
        FINALIZE_ASSEMBLY(PYPOLCA.out.native_dir.map { id, dir -> tuple(id, dir.resolve("${id}_corrected.fasta")) }.mix(routes.ont.map { id, fasta, pair -> tuple(id, fasta) }))
        SUMMARIZE_ASSEMBLIES(AUTOCYCLER_FINISH.out.final_dir_for_summary.collect())
    }

    onComplete:
    // Run-level audit records are independent of published scientific outputs.
    java.nio.file.Files.createDirectories(audit)

    def metadata = [
        pipeline: 'UVA NanoPipe',
        version: file("${projectDir}/VERSION").text.trim(),
        source_baseline: '5a86f5c8bcef9dc67bd8a48cb8b974d2ee7d7509',
        nextflow: nextflow.version.toString(),
        run_name: workflow.runName,
        session_id: workflow.sessionId.toString(),
        profile: workflow.profile,
        start: workflow.start.toString(),
        end: workflow.complete.toString(),
        success: workflow.success,
        exit_status: workflow.exitStatus,
        command: workflow.commandLine,
        launch_dir: launchDir.toString(),
        parameters: params.collectEntries { k, v -> [(k): v] }
    ]

    audit.resolve('run.json').text = groovy.json.JsonOutput.prettyPrint(
        groovy.json.JsonOutput.toJson(metadata)
    )

    def trace = file("${params.outdir}/logs/${params.step}/${params.audit_id}/trace.tsv").toAbsolutePath()

    def cmd = [
        'python3',
        "${projectDir}/scripts/provenance/collect.py".toString(),
        audit.toString(),
        trace.toString(),
        projectDir.toString()
    ]

    def proc = new ProcessBuilder(cmd).redirectErrorStream(true).start()
    def message = proc.inputStream.text

    if (proc.waitFor() != 0) {
        log.error("Provenance collection failed: ${message}")
    }
}
