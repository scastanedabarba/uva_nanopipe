process POLYPOLISH {
    tag "${isolate}"
    conda params.polishing_env
    input:
    tuple val(isolate), path(assembly, stageAs: 'draft.fasta'), path(r1, stageAs: 'r1/*'), path(r2, stageAs: 'r2/*')
    output:
    tuple val(isolate), path("${isolate}/work/polishing/polypolish/polypolish.fasta"), emit: polished
    path "${isolate}/work/polishing/polypolish/polypolish.stderr"
    script:
    """
    source "${projectDir}/scripts/provenance/task_audit.sh"
    bash "${projectDir}/scripts/polishing/polypolish.sh" "${assembly}" "${r1}" "${r2}" "${isolate}/work/polishing/polypolish" ${task.cpus}
    """
}
