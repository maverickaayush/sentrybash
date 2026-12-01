# shellcheck shell=bash
watch_digest() {
    local output=- cutoff
    while (( $# )); do
        case $1 in
            --state-dir) (( $# >= 2 )) || die 'Missing state directory'; SB_STATE=$2; shift 2 ;;
            --output) (( $# >= 2 )) || die 'Missing digest output'; output=$2; shift 2 ;;
            *) die "Unknown digest option: $1" ;;
        esac
    done
    private_directory "$SB_STATE" || die 'No monitoring history'
    private_file "$SB_STATE/watch-observations.tsv"
    cutoff=$(date -u -d '24 hours ago' +%s)
    if [[ $output == - ]]; then
        awk -F '\t' -v cutoff="$cutoff" '$1>=cutoff {runs++; if($2=="high") alerts++; if($3!="") details=details "- " $3 "\n"} END {printf "SentryBash daily summary\nRuns: %d\nAnomalous runs: %d\n%s",runs,alerts,details}' "$SB_STATE/watch-observations.tsv"
    else
        [[ ! -L $output && ! -d $output ]] || die 'Invalid digest destination'
        local temp
        temp=$(mktemp -- "${output}.tmp.XXXXXXXX") || die 'Cannot stage digest'
        if awk -F '\t' -v cutoff="$cutoff" '$1>=cutoff {runs++; if($2=="high") alerts++; if($3!="") details=details "- " $3 "\n"} END {printf "SentryBash daily summary\nRuns: %d\nAnomalous runs: %d\n%s",runs,alerts,details}' "$SB_STATE/watch-observations.tsv" > "$temp" && mv -f -- "$temp" "$output"; then :; else rm -f "$temp"; die 'Cannot write digest'; fi
    fi
}
