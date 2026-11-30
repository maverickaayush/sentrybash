# shellcheck shell=bash
record_audit() {
    private_directory "$SB_STATE" yes
    lock_store "$SB_STATE"
    private_directory "$SB_STATE/audits" yes
    local dir encoded timestamp
    dir=$(mktemp -d -- "$SB_STATE/audits/audit-$(date -u +%Y%m%dT%H%M%SZ)-XXXXXXXX") || die 'Cannot prepare audit history'
    encoded=$(printf '%s' "$SB_ROOT" | base64 -w0); timestamp=$(now_epoch)
    render_json > "$dir/report.json"
    render_html > "$dir/report.html"
    atomic_text "$dir/summary" "$timestamp"$'\t'"$encoded"$'\t'"$profile"$'\t'"$score"$'\t'"$unknowns"$'\t'"$waived"
    sync -- "$dir/report.json" "$dir/report.html" "$dir" || die 'Cannot persist audit evidence'
    atomic_text "$SB_STATE/audit.last" "${dir##*/}"
    unlock_store
    printf 'Audit recorded: %s\n' "${dir##*/}" >&2
}
audit_history_command() {
    local dir timestamp encoded saved_profile saved_score saved_unknown saved_waived extra root
    if [[ ! -e $SB_STATE ]]; then echo 'No audit history.'; return; fi
    private_directory "$SB_STATE"
    [[ -d $SB_STATE/audits ]] || { echo 'No audit history.'; return; }
    private_directory "$SB_STATE/audits"
    for dir in "$SB_STATE"/audits/audit-*; do
        [[ -d $dir ]] || continue
        private_directory "$dir"; private_file "$dir/summary"
        IFS=$'\t' read -r timestamp encoded saved_profile saved_score saved_unknown saved_waived extra < "$dir/summary"
        [[ $timestamp =~ ^[0-9]+$ && $saved_profile =~ ^(server|lab)$ && ( $saved_score == null || $saved_score =~ ^[0-9]{1,3}$ ) && $saved_unknown =~ ^[0-9]+$ && $saved_waived =~ ^[0-9]+$ && -z $extra ]] || die 'Malformed audit history'
        root=$(printf '%s' "$encoded" | base64 --decode) || die 'Malformed history root'
        printf '%s %s profile=%s score=%s unknown=%s waived=%s root=' "${dir##*/}" "$(date -u -d "@$timestamp" +%FT%TZ)" "$saved_profile" "$saved_score" "$saved_unknown" "$saved_waived"; text_safe "$root"; printf '\n'
    done
}
report_command() {
    local format=json output=-
    while (( $# )); do
        case $1 in
            --json) format=json; shift ;;
            --html) (( $# >= 2 )) || die 'Missing report output'; format=html; output=$2; shift 2 ;;
            --state-dir) (( $# >= 2 )) || die 'Missing state directory'; SB_STATE=$2; shift 2 ;;
            *) die 'report supports the latest recorded JSON or HTML audit only' ;;
        esac
    done
    private_directory "$SB_STATE" || die 'No audit history'
    private_file "$SB_STATE/audit.last"
    local last source temp
    IFS= read -r last < "$SB_STATE/audit.last"
    [[ $last =~ ^audit-[0-9]{8}T[0-9]{6}Z-[A-Za-z0-9]{8}$ ]] || die 'Invalid audit history reference'
    private_directory "$SB_STATE/audits"; private_directory "$SB_STATE/audits/$last"
    source=$SB_STATE/audits/$last/report.$format
    private_file "$source"
    if [[ $output == - ]]; then cat -- "$source"; else
        [[ ! -L $output && ! -d $output ]] || die 'Unsafe report destination'
        temp=$(mktemp -- "${output}.tmp.XXXXXXXX") || die 'Cannot prepare report'
        if cat -- "$source" > "$temp" && mv -f -- "$temp" "$output"; then :; else rm -f -- "$temp"; die 'Report export failed'; fi
    fi
}
