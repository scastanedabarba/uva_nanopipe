process SUMMARIZE_ASSEMBLIES {
    publishDir "${params.outdir}/summary", mode: 'copy'

    tag "assembly_summary"

    conda params.assembly_env

    input:
    path final_dirs

    output:
    path "autocycler_assembly_summary.tsv", emit: summary

    script:
    """
    ${projectDir}/bin/uva_nanopipe summarize-assemblies \
        --outdir . \
        --autocycler-dirs ${final_dirs.join('/autocycler_out ')}/autocycler_out
    """
}
