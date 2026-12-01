# shellcheck shell=bash
_sentrybash_complete() {
    local current=${COMP_WORDS[COMP_CWORD]}
    local words=''
    if (( COMP_CWORD == 1 )); then
        words='audit list explain waive harden undo history baseline drift watch digest events report review compare evidence verify-evidence doctor help --version'
    else
        case ${COMP_WORDS[1]} in
            list) words='--categories --category --severity --search' ;;
            audit) words='--policy --only --brief --profile --category --root --json --junit --markdown --prometheus --html --fail-under --config-dir --record --state-dir' ;;
            harden) words='--dry-run --yes --only --root --profile --state-dir' ;;
            waive) words='list --reason --until --remove --config-dir' ;;
            baseline) words='create show --replace --root --state-dir' ;;
            drift) words='--root --state-dir' ;;
            digest) words='--state-dir --output' ;;
            watch) words='once test-alert --root --state-dir --config-dir' ;;
            events) words='append verify show --state-dir' ;;
            evidence) words='--before --audit --sign-key --state-dir' ;;
            verify-evidence) words="--allowed-signers --identity" ;;
            review) words='--min-coverage --policy --markdown --host-identities --inventory --packets --max-age-hours --require-same-scope --host --json --fail-on-regression --allowed-signers --identity' ;;
            compare) words='--json latest --fail-on-regression --state-dir' ;;
            report) words='--audit --json --html --state-dir' ;;
            doctor) words='--expected-sha256' ;;
            undo) words='--last --state-dir' ;;
            history) words='--audits --state-dir' ;;
        esac
    fi
    mapfile -t COMPREPLY < <(compgen -W "$words" -- "$current")
}
complete -F _sentrybash_complete sentrybash
