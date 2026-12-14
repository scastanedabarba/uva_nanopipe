process AUTOCYCLER_FINISH {

    tag "${isolate}"

    conda params.assembly_env

    input:
    tuple val(isolate), path(assembly_fastas)

    output:
    tuple val(isolate), path("${isolate}/work/autocycler_out"), emit: final_dir
    path "${isolate}/work/autocycler.stdout"
    path "${isolate}/work/autocycler.stderr"
    path "${isolate}_final", emit: final_dir_for_summary

    script:
    """
    source "${projectDir}/scripts/provenance/task_audit.sh"
    mkdir -p assemblies

    cp ${assembly_fastas.join(' ')} assemblies/

    ${projectDir}/bin/uva_nanopipe autocycler-finish \
        --isolate "${isolate}" \
        --assemblies assemblies \
        --outdir "${isolate}/work"

    test -s "${isolate}/work/autocycler_out/consensus_assembly.fasta"

    # Retain a uniquely named internal directory for SUMMARIZE_ASSEMBLIES.
    mkdir -p "${isolate}_final"
    cp -r "${isolate}/work/autocycler_out" "${isolate}_final/"
    """
}
