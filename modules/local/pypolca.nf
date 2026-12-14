process PYPOLCA {
    tag "${isolate}"
    conda params.polishing_env
    input:
    tuple val(isolate), path(assembly, stageAs: 'draft.fasta'), path(r1, stageAs: 'r1/*'), path(r2, stageAs: 'r2/*')
    output:
    tuple val(isolate), path("${isolate}/work/polishing/pypolca"), emit: native_dir
    path "${isolate}/work/polishing/pypolca.stdout"
    path "${isolate}/work/polishing/pypolca.stderr"
    script:
    """
    source "${projectDir}/scripts/provenance/task_audit.sh"
    bash "${projectDir}/scripts/polishing/pypolca.sh" "${assembly}" "${r1}" "${r2}" "${isolate}/work/polishing/pypolca" ${task.cpus} "${isolate}"
    """
}
