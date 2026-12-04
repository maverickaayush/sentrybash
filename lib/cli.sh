# shellcheck shell=bash
usage() {
    cat <<'HELP'
SentryBash — Linux audit, change verification and rollout review
  interactive                                guided terminal menu
  audit [--profile server|lab] [--category CATEGORY|--only ID,ID|--policy FILE] [--root DIRECTORY]
        [--brief|--json|--junit|--markdown|--html FILE|--prometheus FILE] [--fail-under 0..100]
        [--record --state-dir DIRECTORY] [--config-dir DIRECTORY]
  waive CHECK-ID --reason TEXT --until YYYY-MM-DD [--config-dir DIRECTORY]
  waive list | CHECK-ID --remove [--config-dir DIRECTORY]
  list [--categories] [--category CATEGORY] [--search TEXT] [--severity high|medium|low]
  explain CHECK-ID
  harden [--dry-run] [--yes] [--only ID,ID] [--root DIRECTORY] [--state-dir DIRECTORY]
  ssh-guard preview|apply|confirm|status [--key-verified --console-ready] [--seconds N]
  undo TXN-ID|--last [--state-dir DIRECTORY]
  history [--audits] [--state-dir DIRECTORY]
  evidence DIRECTORY [--before ID] [--audit ID] [--sign-key FILE] [--state-dir DIRECTORY]
  verify-evidence DIRECTORY [--allowed-signers FILE --identity NAME]
  review --host LABEL PACKET [--host LABEL PACKET ...] [--json|--markdown] [--fail-on-regression] [--min-coverage N]
         [--allowed-signers FILE (--identity NAME|--host-identities)] [--max-age-hours N] [--require-same-scope] [--policy FILE]
         Use --inventory FILE --packets DIRECTORY in place of --host arguments.
  compare BEFORE-ID AFTER-ID|latest [--json] [--fail-on-regression] [--state-dir DIRECTORY]
  remote audit USER@HOST --output DIRECTORY [--port N] [--profile server|lab] [--only ID,ID] [--control-path SOCKET]
  remote sample USER@HOST --output DIRECTORY [--port N] [--control-path SOCKET]
  remote trial USER@HOST --output DIRECTORY [--duration-seconds N] [--interval-seconds N] [--control-path SOCKET]
  remote rollback-test USER@HOST [--port N] [--package REMOTE_DEB] [--seconds 15..600]
  fleet audit INVENTORY --output DIRECTORY [--parallel 1..10] [--port N] [--profile server|lab] [--only ID,ID] [--control-path SOCKET]
  vm-lab start IMAGE [--count 1..10] [--memory-mb N] [--seed ISO] | status | console INDEX | stop INDEX
  report [--audit ID] [--json|--html FILE] [--state-dir DIRECTORY]
  baseline create|show [--replace] [--root DIRECTORY] [--state-dir DIRECTORY]
  drift [--root DIRECTORY] [--state-dir DIRECTORY]
  events append TEXT|verify|show [--state-dir DIRECTORY]
  digest [--state-dir DIRECTORY] [--output FILE]
  watch once|sample|test-alert [--root DIRECTORY] [--state-dir DIRECTORY] [--config-dir DIRECTORY]
  doctor [--expected-sha256 HEX]
  help [COMMAND] | --version
Audit writes only requested reports and explicitly recorded history.
Offline roots support file-based checks; live probes report UNKNOWN.
HELP
}
command_help() {
    local topic=$1
    usage | awk -v topic="$topic" '
        /^  [^ ]/ {show=($1==topic)}
        /^[^ ]/ {show=0}
        show {print; found=1}
        END {if (!found) exit 1}
    ' || die "Unknown help topic: $topic"
    case $topic in
        audit) echo 'Try: sentrybash audit --brief. Record a baseline explicitly with --record.' ;;
        review) echo 'Try: sentrybash review --host web ./web-packet --markdown. Add --fail-on-regression for a release gate.' ;;
        evidence) echo 'Export a recorded audit to a new directory. Include --before ID for a change packet.' ;;
        compare) echo 'Use history --audits to find IDs. A regression gate exits 1 for new failures or lost passing evidence.' ;;
        list) echo 'Try: sentrybash list --categories or sentrybash list --search ssh --severity high.' ;;
        harden) echo 'Preview the supported file change with sentrybash harden --dry-run.' ;;
    esac
}
main() {
    local command=${1:-}
    if [[ -z $command ]]; then
        if [[ -t 0 && -t 1 ]]; then command=interactive; else command=--help; fi
    fi
    (( $# == 0 )) || shift
    local record=no audits=no selected=''
    local -A requested=()
    local profile=server category_filter='' format=text threshold='' output=-
    local count total passed unknowns waived applicable_checks observed_checks coverage score grade W_high W_medium W_low
    local key file id title category severity expected why remediation breaks reference risk fix_kind fix_path fix_content
    if (( $# == 1 )) && [[ $1 == --help || $1 == -h ]]; then command_help "$command"; return; fi
    case $command in
        --help|-h|help)
            case $# in 0) usage ;; 1) command_help "$1" ;; *) die 'Use help [COMMAND]' ;; esac
            return ;;
        --version) (( $# == 0 )) || die 'Unexpected arguments'; printf 'SentryBash %s\n' "$VERSION"; return ;;
        doctor)
            local expected_sha='' actual_sha
            if (( $# > 0 )); then
                [[ $# == 2 && $1 == --expected-sha256 && $2 =~ ^[a-fA-F0-9]{64}$ ]] || die 'doctor accepts --expected-sha256 HEX'
                expected_sha=${2,,}
                # The entry-point path works for source and standalone builds.
                actual_sha=$(sha256sum < "$SB_ENTRY") || die 'Cannot fingerprint running entry point'
                [[ ${actual_sha%% *} == "$expected_sha" ]] || die 'Entry-point checksum mismatch'
                echo 'OK entry-point checksum matches supplied value'
            fi
            local tool missing=0
            printf 'Bash %s; source: %s\n' "$BASH_VERSION" "$BASE_DIR"
            for tool in stat awk tr cat realpath grep find sort head date mktemp mv sha256sum base64 flock diff cp chmod timeout df sync; do
                if command -v "$tool" >/dev/null; then printf 'OK %s\n' "$tool"; else printf 'MISSING %s\n' "$tool"; missing=1; fi
            done
            for tool in sshd nft systemctl timedatectl journalctl findmnt; do
                if command -v "$tool" >/dev/null; then printf 'OPTIONAL available: %s\n' "$tool"; else printf 'OPTIONAL missing: %s (related evidence may be UNKNOWN)\n' "$tool"; fi
            done
            for tool in jq ssh-keygen; do
                local feature='multi-host review'
                [[ $tool == jq ]] || feature='evidence signatures'
                if command -v "$tool" >/dev/null; then printf 'OPTIONAL available: %s (%s)\n' "$tool" "$feature"; else printf 'OPTIONAL missing: %s (%s)\n' "$tool" "$feature"; fi
            done
            (( missing == 0 )) || return 2
            echo 'Checksum validates the supplied entry point only; signed release verification and broad rollback coverage are not yet available.'
            return ;;
        list)
            local search='' level='' searchable summarize=no
            local -A category_counts=()
            while (( $# )); do
                if [[ $1 == --categories ]]; then summarize=yes; shift; continue; fi
                (( $# >= 2 )) && [[ -n $2 ]] || die "Missing value for $1"
                case $1 in
                    --category) category_filter=$2 ;;
                    --search) search=${2,,} ;;
                    --severity)
                        level=${2,,}
                        [[ $level == high || $level == medium || $level == low ]] || die 'Severity must be high, medium or low' ;;
                    *) die "Unknown list option: $1" ;;
                esac
                shift 2
            done
            local listed=0 category_name
            while IFS= read -r file; do
                load_check "$file"
                [[ -z $category_filter || $category == "$category_filter" ]] || continue
                [[ -z $level || ${severity,,} == "$level" ]] || continue
                searchable="$id $category $title"
                [[ ${searchable,,} == *"$search"* ]] || continue
                if [[ $summarize == yes ]]; then
                    category_counts[$category]=$(( ${category_counts[$category]:-0} + 1 ))
                else
                    printf '%-14s %-12s %-8s %s\n' "$id" "$category" "$severity" "$title"
                fi
                listed=$((listed+1))
            done < <(check_files)
            (( listed > 0 )) || die 'No checks match these filters. Run list to see all checks.'
            if [[ $summarize == yes ]]; then
                for category_name in "${!category_counts[@]}"; do
                    printf '%-16s %d\n' "$category_name" "${category_counts[$category_name]}"
                done | sort
            fi
            return ;;
        explain)
            (( $# == 1 )) || die 'explain requires one check ID'
            while IFS= read -r file; do
                load_check "$file"
                if [[ $id == "$1" ]]; then
                    printf '%s — %s\nCategory: %s · Severity: %s\nExpected: %s\nWhy: %s\nRemediation: %s\nRisk (%s): %s\nReference: %s\n' "$id" "$title" "$category" "$severity" "$expected" "$why" "$remediation" "$risk" "$breaks" "$reference"
                    return
                fi
            done < <(check_files)
            die "Unknown check ID: $1" ;;
        evidence) evidence_command "$@"; return ;;
        verify-evidence) verify_evidence_command "$@"; return ;;
        review) review_command "$@"; return ;;
        remote) remote_command "$@"; return ;;
        fleet) fleet_command "$@"; return ;;
        vm-lab) vm_lab_command "$@"; return ;;
        interactive) (( $# == 0 )) || die 'interactive takes no arguments'; interactive_command; return ;;
        compare) compare_command "$@"; return ;;
        report) report_command "$@"; return ;;
        events) events_command "$@"; return ;;
        digest) watch_digest "$@"; return ;;
        watch) watch_command "$@"; return ;;
        baseline|drift) monitor_command "$command" "$@"; return ;;
        harden) harden_command "$@"; return ;;
        ssh-guard) ssh_guard_command "$@"; return ;;
        undo|history)
            local wanted=--last
            if [[ $command == undo && $# -gt 0 && $1 != --state-dir ]]; then wanted=$1; shift; fi
            while (( $# )); do
                if [[ $command == history && $1 == --audits ]]; then audits=yes; shift; continue; fi
                [[ $1 == --state-dir && $# -ge 2 && -n $2 ]] || die "Unknown $command option"
                SB_STATE=$2; shift 2
            done
            if [[ $command == undo ]]; then undo_command "$wanted"; elif [[ $audits == yes ]]; then audit_history_command; else history_command; fi
            return ;;
        waive) waive_command "$@"; return ;;
        audit) ;;
        *) die "Unknown command: $command (use --help)" ;;
    esac
    local format_set=0
    while (( $# )); do
        case $1 in
            --profile|--category|--only|--policy|--fail-under|--root|--html|--prometheus|--config-dir|--state-dir)
                (( $# >= 2 )) && [[ -n $2 ]] || die "Missing value for $1"
                case $1 in
                    --state-dir) SB_STATE=$2 ;;
                    --config-dir) SB_CONFIG=$2 ;;
                    --policy)
                        [[ -z $selected ]] || die 'Choose one control selection'
                        selected=policy
                        read_policy "$2" requested ;;
                    --only)
                        [[ -z $selected ]] || die 'Choose one control selection'
                        selected=$2
                        [[ $selected =~ ^SB-[A-Z]+-[0-9]{3}(,SB-[A-Z]+-[0-9]{3})*$ ]] || die 'Use comma-separated check IDs for --only'
                        local -a items
                        IFS=, read -ra items <<< "$selected"
                        for id in "${items[@]}"; do requested[$id]=1; done ;;
                    --profile) profile=$2 ;; --category) category_filter=$2 ;; --fail-under) threshold=$2 ;;
                    --root) [[ -d $2 ]] || die 'Root directory does not exist'; SB_ROOT=$(realpath -e -- "$2") ;;
                    --html|--prometheus) (( format_set == 0 )) || die 'Select one output format'; format=${1#--}; output=$2; format_set=1 ;;
                esac
                shift 2 ;;
            --record) record=yes; shift ;;
            --brief|--json|--junit|--markdown)
                (( format_set == 0 )) || die 'Select one output format'
                format=${1#--}; format_set=1; shift ;;
            *) die "Unknown audit option: $1" ;;
        esac
    done
    [[ $profile == server || $profile == lab ]] || die 'Profile must be server or lab'
    [[ -z $category_filter || $category_filter =~ ^(accounts|cron|firewall|kernel|logs|patching|permissions|services|ssh|time|containers|credentials|mounts)$ ]] || die 'Unknown category'
    [[ -z $threshold || $threshold =~ ^(0|[1-9][0-9]?|100)$ ]] || die 'Threshold must be an integer from 0 to 100'
    if [[ $output != - && $output == -* ]]; then die 'Report output path cannot begin with a dash; use ./path'; fi
    if [[ -e $SB_CONFIG || -L $SB_CONFIG ]]; then private_directory "$SB_CONFIG"; fi
    [[ -z $category_filter || -z $selected ]] || die 'Select either a category or specific check IDs'
    run_audit
    write_report "$output"
    if [[ $record == yes ]]; then record_audit; fi
    audit_exit
}
