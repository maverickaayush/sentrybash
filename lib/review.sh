# shellcheck shell=bash
review_command() (
    local format=text gate=no allowed='' identity='' label path temp snapshot file audit_id
    local -a labels=() packets=() verify_args=()
    local -A seen=()
    while (( $# )); do
        case $1 in
            --host)
                (( $# >= 3 )) || die 'Use --host LABEL PACKET_DIRECTORY'
                label=$2
                [[ $label =~ ^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,63}$ ]] || die 'Use a host label of 1 to 64 letters, digits, periods, underscores or hyphens'
                [[ ! -v seen[$label] ]] || die "Duplicate host label: $label"
                seen[$label]=1; labels+=("$label"); packets+=("$3"); shift 3 ;;
            --allowed-signers|--identity)
                (( $# >= 2 )) && [[ -n $2 ]] || die "Missing value for $1"
                if [[ $1 == --allowed-signers ]]; then allowed=$2; else identity=$2; fi
                shift 2 ;;
            --json) format=json; shift ;;
            --fail-on-regression) gate=yes; shift ;;
            *) die "Unknown review option: $1" ;;
        esac
    done
    (( ${#labels[@]} )) || die 'Supply at least one --host LABEL PACKET_DIRECTORY'
    if [[ -n $allowed || -n $identity ]]; then
        [[ -n $allowed && -n $identity ]] || die 'Supply both --allowed-signers and --identity'
        verify_args=(--allowed-signers "$allowed" --identity "$identity")
    fi
    need jq
    temp=$(mktemp -d) || die 'Cannot stage review'
    trap 'rm -rf -- "$temp"' EXIT
    local i
    for i in "${!labels[@]}"; do
        label=${labels[i]}; path=${packets[i]}; snapshot=$temp/packet-$i
        [[ -d $path ]] || die "Cannot open packet for $label"
        mkdir -- "$snapshot"
        # Summarize the same private bytes that passed verification.
        for file in SHA256SUMS SHA256SUMS.sig audit-id.txt report.json report.html before.json changes.json; do
            [[ -e $path/$file || -L $path/$file ]] || continue
            [[ -f $path/$file && ! -L $path/$file ]] || die "Invalid $file for $label"
            cp -- "$path/$file" "$snapshot/$file" || die "Cannot stage $file for $label"
        done
        verify_evidence_command "$snapshot" "${verify_args[@]}" >/dev/null || die "Evidence verification failed for $label"
        IFS= read -r audit_id < "$snapshot/audit-id.txt"
        [[ $audit_id =~ ^audit-[0-9]{8}T[0-9]{6}Z-[A-Za-z0-9]{8}$ ]] || die "Invalid audit ID for $label"
        if [[ ! -e $snapshot/changes.json ]]; then
            [[ $gate == no ]] || die "Export $label with evidence --before ID to use the regression gate"
            printf 'null\n' > "$snapshot/changes.json"
            printf 'null\n' > "$snapshot/before.json"
        fi
        jq -ces --arg host "$label" --arg audit "$audit_id" \
            --slurpfile delta "$snapshot/changes.json" --slurpfile prior "$snapshot/before.json" '
            def valid_report:
                (.checks|type)=="array" and (.checks|length)>0 and
                (.profile=="server" or .profile=="lab") and
                all(.checks[]; (.id|test("^SB-[A-Z]+-[0-9]{3}$")) and
                    (.status as $s | ["PASS","FAIL","UNKNOWN","WAIVED"]|index($s)!=null)) and
                (([.checks[].id]|unique|length)==(.checks|length));
            if length!=1 or (.[0]|valid_report|not) then error("invalid audit report") else .[0] end |
            if ($delta|length)!=1 or ($prior|length)!=1 then error("invalid change packet") else . end |
            (if $prior[0]==null and $delta[0]==null then null else
                if ($prior[0]|valid_report|not) or ($delta[0].after!=$audit) or
                   ($prior[0].profile!=.profile) or ($prior[0].root!=.root) or
                   ($prior[0].version!=.version) or
                   (([$prior[0].checks[].id]|sort)!=([.checks[].id]|sort))
                then error("incompatible change packet") else . end |
                ($prior[0].checks|map({key:.id,value:.status})|from_entries) as $old |
                ([.checks[]|select(.status=="FAIL" and $old[.id]!="FAIL")]|length) as $failed |
                ([.checks[]|select(.status=="UNKNOWN" and $old[.id]=="PASS")]|length) as $lost |
                if $delta[0].newly_failing!=$failed or $delta[0].lost_passing_evidence!=$lost
                then error("inconsistent regression counts") else $failed+$lost end
             end) as $regressions |
            {host:$host, audit:$audit, profile, selected:(.checks|length),
             statuses:(reduce .checks[].status as $s ({PASS:0,FAIL:0,UNKNOWN:0,WAIVED:0}; .[$s]+=1)),
             failing:[.checks[]|select(.status=="FAIL")|.id],
             regressions:$regressions}
        ' "$snapshot/report.json" >> "$temp/rows" || die "Invalid report for $label"
    done
    jq -s --arg identity "$identity" '
        if (map(.audit)|unique|length)!=length then error("same audit assigned to multiple hosts") else . end |
        {verified_identity:(if $identity=="" then null else $identity end),
         hosts:sort_by(.host), failing_controls:([.[] as $h|$h.failing[]|{id:.,host:$h.host}]
             |group_by(.id)|map({id:.[0].id,hosts:(map(.host)|sort)})
             |sort_by([-(.hosts|length),.id]))}
    ' "$temp/rows" > "$temp/review.json" || die 'Cannot assemble multi-host review'
    if [[ $format == json ]]; then cat -- "$temp/review.json"; else
        jq -r '
            "Host review ("+(.hosts|length|tostring)+" packets)",
            (if .verified_identity==null then "Checksums verified. Signer identity unchecked." else "Verified signer: "+.verified_identity end),
            (.hosts[]|"\(.host)  \(.selected) checks  \(.statuses.FAIL) failed  \(.statuses.UNKNOWN) unknown  \(.statuses.WAIVED) waived  regressions=\(.regressions // "unavailable")"),
            (if (.failing_controls|length)>0 then "Failing controls by affected host count",
                (.failing_controls[]|"\(.id)  \(.hosts|length)  \(.hosts|join(", "))") else empty end)
        ' "$temp/review.json"
    fi
    if [[ $gate == yes ]] && jq -e 'any(.hosts[]; .regressions>0)' "$temp/review.json" >/dev/null; then return 1; fi
)
