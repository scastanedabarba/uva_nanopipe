process AUTOCYCLER_WEIGHT {

    tag "${isolate}"

    conda params.assembly_env

    input:
    tuple val(isolate), path(assembly_dirs), path(subsample_dir)

    output:
    tuple val(isolate), path("${isolate}/drafts/assemblies/*.fasta"), emit: assemblies

    script:
    """
    source "${projectDir}/scripts/provenance/task_audit.sh"
    ${projectDir}/bin/uva_nanopipe autocycler-weight \
        --isolate ${isolate} \
        --assemblies-in ${assembly_dirs.join(' ')} \
        --subsampled-reads-dir "${subsample_dir}/subsampled_reads" \
        --outdir ${isolate}/drafts \
        --keep-subsampled-reads ${params.keep_subsampled_reads}
    """
}
