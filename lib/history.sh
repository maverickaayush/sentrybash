# shellcheck shell=bash
record_audit() (
    private_directory "$SB_STATE" yes
    lock_store "$SB_STATE"
    private_directory "$SB_STATE/audits" yes
    local dir encoded timestamp audit_id scope=${category_filter:-all}
    dir=$(mktemp -d -- "$SB_STATE/audits/.pending-$(date -u +%Y%m%dT%H%M%SZ)-XXXXXXXX") || die 'Cannot prepare audit history'
    trap 'rm -rf -- "$dir"' EXIT
    audit_id=audit-${dir##*/.pending-}
    encoded=$(printf '%s' "$SB_ROOT" | base64 -w0); timestamp=$(now_epoch)
    render_json > "$dir/report.json"
    render_html > "$dir/report.html"
    local i
    for ((i=0;i<count;i++)); do
        printf '%s\t%s\n' "${R_id[i]}" "${R_status[i]}"
    done > "$dir/status.tsv"
    if [[ -n $selected ]]; then
        # The catalogue traversal provides a stable order independent of CLI input.
        scope=$(IFS=,; printf '%s' "${R_id[*]}")
    fi
    atomic_text "$dir/scope" "$VERSION"$'\t'"$encoded"$'\t'"$profile"$'\t'"$scope"
    atomic_text "$dir/summary" "$timestamp"$'\t'"$encoded"$'\t'"$profile"$'\t'"$score"$'\t'"$unknowns"$'\t'"$waived"
    sync -- "$dir/status.tsv" "$dir/report.json" "$dir/report.html" "$dir" || die 'Cannot persist audit evidence'
    mv -T -- "$dir" "$SB_STATE/audits/$audit_id" || die 'Cannot publish audit recording'
    trap - EXIT
    sync -- "$SB_STATE/audits" || die 'Cannot persist audit directory'
    atomic_text "$SB_STATE/audit.last" "$audit_id"
    unlock_store
    printf 'Audit recorded: %s\n' "$audit_id" >&2
)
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
resolve_audit_id() {
    local entry=$1
    private_directory "$SB_STATE" || die 'Record an audit with audit --record first'
    private_directory "$SB_STATE/audits" || die 'No stored audits'
    if [[ $entry == latest ]]; then
        private_file "$SB_STATE/audit.last"
        IFS= read -r entry < "$SB_STATE/audit.last" || die 'No latest audit ID'
    fi
    [[ $entry =~ ^audit-[0-9]{8}T[0-9]{6}Z-[A-Za-z0-9]{8}$ ]] || die 'Use an audit ID from history --audits'
    private_directory "$SB_STATE/audits/$entry" || die 'Audit record missing'
    printf '%s' "$entry"
}
report_command() {
    local format=json output=- audit_id=latest format_set=no
    while (( $# )); do
        case $1 in
            --audit) (( $# >= 2 )) && [[ -n $2 ]] || die 'Missing audit ID'; audit_id=$2; shift 2 ;;
            --json) [[ $format_set == no ]] || die 'Select one report format'; format_set=yes; shift ;;
            --html)
                (( $# >= 2 )) && [[ -n $2 ]] || die 'Missing report output'
                [[ $format_set == no ]] || die 'Select one report format'
                format=html; format_set=yes; output=$2; shift 2 ;;
            --state-dir) (( $# >= 2 )) || die 'Missing state directory'; SB_STATE=$2; shift 2 ;;
            *) die 'Use report [--audit ID] [--json|--html FILE] [--state-dir DIRECTORY]' ;;
        esac
    done
    local source temp
    audit_id=$(resolve_audit_id "$audit_id") || return 2
    source=$SB_STATE/audits/$audit_id/report.$format
    private_file "$source"
    if [[ $output == - ]]; then cat -- "$source"; else
        [[ ! -L $output && ! -d $output ]] || die 'Unsafe report destination'
        temp=$(mktemp -- "${output}.tmp.XXXXXXXX") || die 'Cannot prepare report'
        if cat -- "$source" > "$temp" && mv -f -- "$temp" "$output"; then :; else rm -f -- "$temp"; die 'Report export failed'; fi
    fi
}

compare_command() {
    (( $# >= 2 )) || die 'Usage: compare BEFORE-ID AFTER-ID|latest [--state-dir DIRECTORY] [--fail-on-regression]'
    local first=$1 second=$2 gate=no json=no
    shift 2
    while (( $# )); do
        case $1 in
            --state-dir) (( $# >= 2 )) && [[ -n $2 ]] || die 'Missing state directory'; SB_STATE=$2; shift 2 ;;
            --json) json=yes; shift ;;
            --fail-on-regression) gate=yes; shift ;;
            *) die 'Unknown compare option' ;;
        esac
    done
    private_directory "$SB_STATE" || die 'Record two audits with audit --record first'
    private_directory "$SB_STATE/audits" || die 'No stored audits'
    if [[ $second == latest ]]; then
        private_file "$SB_STATE/audit.last"
        IFS= read -r second < "$SB_STATE/audit.last" || die 'Missing latest audit ID'
    fi
    local entry dir
    for entry in "$first" "$second"; do
        [[ $entry =~ ^audit-[0-9]{8}T[0-9]{6}Z-[A-Za-z0-9]{8}$ ]] || die 'Use audit IDs from history --audits'
        dir=$SB_STATE/audits/$entry
        private_directory "$dir" || die 'Audit record missing'
        [[ -e $dir/scope ]] || die 'This recording predates comparisons. Record a fresh baseline audit.'
        private_file "$dir/scope"; private_file "$dir/status.tsv"
    done
    local before=$SB_STATE/audits/$first after=$SB_STATE/audits/$second
    cmp -s -- "$before/scope" "$after/scope" || die 'Select audits with matching root, version, profile and check selection'
    awk -F '\t' -v gate="$gate" -v json="$json" -v before_id="$first" -v after_id="$second" '
        NF != 2 || $1 !~ /^SB-[A-Z]+-[0-9][0-9][0-9]$/ || $2 !~ /^(PASS|FAIL|UNKNOWN|WAIVED)$/ {invalid=1; next}
        FILENAME==ARGV[1] && !secondfile {if ($1 in prev) invalid=1; prev[$1]=$2; next}
        {if (!($1 in prev) || ($1 in seen)) invalid=1; seen[$1]=1
         if (prev[$1]!=$2) {
            ids[changed+1]=$1; old[changed+1]=prev[$1]; new_status[changed+1]=$2
            changed++
            if ($2=="FAIL") failed++
            if (prev[$1]=="FAIL" && $2=="PASS") fixed++
            if (prev[$1]=="PASS" && $2=="UNKNOWN") lost++
         }}
        END {for (id in prev) if (!(id in seen)) invalid=1
             if (invalid || !length(prev)) {print "Incomplete or incompatible status index" > "/dev/stderr"; exit 2}
             if (json=="yes") {
                 printf "{\"before\":\"%s\",\"after\":\"%s\",\"changes\":[", before_id, after_id
                 for (i=1;i<=changed;i++)
                     printf "%s{\"id\":\"%s\",\"from\":\"%s\",\"to\":\"%s\"}", (i==1?"":","), ids[i], old[i], new_status[i]
                 printf "],\"changed\":%d,\"newly_failing\":%d,\"fixed\":%d,\"lost_passing_evidence\":%d}\n", changed, failed, fixed, lost
             } else {
                 printf "Changes from %s to %s\n", before_id, after_id
                 for (i=1;i<=changed;i++) printf "%-16s %s -> %s\n", ids[i], old[i], new_status[i]
                 printf "%d changed, %d newly failing, %d fixed, %d lost passing evidence\n", changed, failed, fixed, lost
             }
             if (gate=="yes" && (failed || lost)) exit 1}
    ' "$before/status.tsv" secondfile=1 "$after/status.tsv"
}

evidence_command() (
    # Publish a complete directory beside the requested destination.
    (( $# >= 1 )) || die 'Usage: evidence DIRECTORY [--audit ID] [--sign-key FILE] [--state-dir DIRECTORY]'
    local destination=$1 audit_id=latest before_id='' sign_key='' parent staging src
    shift
    while (( $# )); do
        (( $# >= 2 )) && [[ -n $2 ]] || die "Missing value for $1"
        case $1 in
            --audit) audit_id=$2 ;;
            --before) before_id=$2 ;;
            --sign-key) sign_key=$2 ;;
            --state-dir) SB_STATE=$2 ;;
            *) die "Unknown evidence option: $1" ;;
        esac
        shift 2
    done
    [[ -n $destination && ! -e $destination && ! -L $destination ]] || die 'Choose a new directory for the evidence packet'
    audit_id=$(resolve_audit_id "$audit_id") || return 2
    src=$SB_STATE/audits/$audit_id
    private_file "$src/report.json"; private_file "$src/report.html"
    parent=$(dirname -- "$destination")
    staging=$(mktemp -d -- "$parent/.sentrybash-evidence.XXXXXXXX") || die 'Cannot stage evidence'
    trap 'rm -rf -- "$staging"' EXIT
    cp -- "$src/report.json" "$src/report.html" "$staging/" || die 'Cannot copy reports'
    printf '%s\n' "$audit_id" > "$staging/audit-id.txt"
    local -a files=(audit-id.txt report.html report.json)
    if [[ -n $before_id ]]; then
        before_id=$(resolve_audit_id "$before_id") || return 2
        compare_command "$before_id" "$audit_id" --json --state-dir "$SB_STATE" > "$staging/changes.json" || die 'Cannot export this audit comparison'
        private_file "$SB_STATE/audits/$before_id/report.json"
        cp -- "$SB_STATE/audits/$before_id/report.json" "$staging/before.json" || die 'Cannot copy the earlier report'
        files+=(before.json changes.json)
    fi
    (cd -- "$staging" && sha256sum "${files[@]}" > SHA256SUMS) || die 'Cannot fingerprint evidence'
    if [[ -n $sign_key ]]; then
        need ssh-keygen
        ssh-keygen -Y sign -f "$sign_key" -n sentrybash-evidence "$staging/SHA256SUMS" || die 'Evidence signing failed'
    fi
    mv -nT -- "$staging" "$destination" && [[ ! -e $staging ]] || die 'Cannot publish evidence to this destination'
    trap - EXIT
    printf 'Evidence from %s exported to %s\n' "$audit_id" "$destination"
)

verify_evidence_command() (
    (( $# >= 1 )) || die 'Usage: verify-evidence DIRECTORY [--allowed-signers FILE --identity NAME]'
    local packet=$1 allowed='' identity='' name manifest
    shift
    while (( $# )); do
        (( $# >= 2 )) && [[ -n $2 ]] || die "Missing value for $1"
        case $1 in
            --allowed-signers) allowed=$(realpath -e -- "$2") || die 'Cannot read allowed-signers file' ;;
            --identity) identity=$2 ;;
            *) die "Unknown verification option: $1" ;;
        esac
        shift 2
    done
    [[ -n $allowed && -n $identity || -z $allowed && -z $identity ]] || die 'Supply both --allowed-signers and --identity'
    cd -- "$packet" || die 'Cannot open evidence directory'
    local -a files=(audit-id.txt report.html report.json)
    if [[ -e before.json || -L before.json || -e changes.json || -L changes.json ]]; then
        files+=(before.json changes.json)
    fi
    for name in "${files[@]}" SHA256SUMS; do
        [[ -f $name && ! -L $name ]] || die "Missing or invalid packet file: $name"
    done
    if [[ -n $allowed ]]; then
        [[ -f SHA256SUMS.sig && ! -L SHA256SUMS.sig ]] || die 'Missing packet signature'
        need ssh-keygen
        ssh-keygen -Y verify -f "$allowed" -I "$identity" -n sentrybash-evidence -s SHA256SUMS.sig < SHA256SUMS || die 'Signature verification failed'
    fi
    # Hash exactly the files exported by evidence, independent of manifest contents.
    manifest=$(sha256sum "${files[@]}") || die 'Cannot hash packet'
    cmp -s SHA256SUMS <(printf '%s\n' "$manifest") || die 'Evidence checksum mismatch'
    if [[ -n $allowed ]]; then
        printf 'Verified packet checksums and signature for %s\n' "$identity"
    else
        printf 'Verified packet checksums. Signer identity unchecked.\n'
    fi
)
