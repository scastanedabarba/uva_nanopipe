# Inherited by noninteractive Bash children, including the pipeline wrappers.
if [[ -n ${NANO_AUDIT_LOG:-} ]]; then
    exec 19>>"$NANO_AUDIT_LOG"
    BASH_XTRACEFD=19
    PS4='+ ${BASH_SOURCE}:${LINENO}: '
    set -x
fi
