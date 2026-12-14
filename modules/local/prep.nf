process PREP {

    tag "${isolate}"

    conda params.prep_env

    input:
    tuple val(isolate), path(reads)

    output:
    path "${isolate}", emit: prep_dir

    path "${isolate}/coverage.csv", emit: coverage_csv
    path "${isolate}/read_filtering.csv", emit: filtering_csv

    script:
    """
    source "${projectDir}/scripts/provenance/task_audit.sh"
    ${projectDir}/bin/uva_nanopipe prep \
        --isolate ${isolate} \
        --reads ${reads} \
        --outdir ${isolate} \
        --threads ${task.cpus}
    """
}
