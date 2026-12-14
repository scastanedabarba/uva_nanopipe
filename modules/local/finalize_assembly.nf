process FINALIZE_ASSEMBLY {
    tag "${isolate}"
    conda params.polishing_env
    input:
    tuple val(isolate), path(assembly, stageAs: 'draft.fasta')
    output:
    path "${isolate}/work/dnaapler"
    path "${isolate}/work/dnaapler.stdout"
    path "${isolate}/work/dnaapler.stderr"
    tuple val(isolate), path("${isolate}/${isolate}.fasta"), emit: final_fasta
    script:
    """
    source "${projectDir}/scripts/provenance/task_audit.sh"
    bash "${projectDir}/scripts/polishing/finalize_assembly.sh" "${assembly}" "${isolate}/work/dnaapler" ${task.cpus} "${isolate}" "${isolate}/${isolate}.fasta"
    """
}
