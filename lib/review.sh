# shellcheck shell=bash
review_command() (
    local format=text gate=no allowed='' identity='' label path temp snapshot file audit_id
    local min_coverage='' policy='' inventory='' packet_dir='' max_hours='' same_scope=no host_identities=no verification=checksum
    local -a labels=() packets=() verify_args=()
    local -A seen=() policy_ids=()
    add_host() {
        local name=$1 packet=$2
        [[ $name =~ ^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,63}$ ]] || die 'Use a host label of 1 to 64 letters, digits, periods, underscores or hyphens'
        [[ ! -v seen[$name] ]] || die "Duplicate host label: $name"
        seen[$name]=1; labels+=("$name"); packets+=("$packet")
    }
    while (( $# )); do
        case $1 in
            --host)
                (( $# >= 3 )) || die 'Use --host LABEL PACKET_DIRECTORY'
                add_host "$2" "$3"; shift 3 ;;
            --min-coverage|--policy|--inventory|--packets|--max-age-hours)
                (( $# >= 2 )) && [[ -n $2 ]] || die "Missing value for $1"
                case $1 in
                    --policy) policy=$2 ;;
                    --inventory) inventory=$2 ;;
                    --packets) packet_dir=$2 ;;
                    --min-coverage)
                        [[ $2 =~ ^(0|[1-9][0-9]?|100)$ ]] || die 'Use an integer from 0 to 100 for --min-coverage'
                        min_coverage=$2 ;;
                    --max-age-hours)
                        [[ $2 =~ ^[1-9][0-9]{0,8}$ ]] || die 'Use a positive integer for --max-age-hours'
                        max_hours=$2 ;;
                esac
                shift 2 ;;
            --host-identities) host_identities=yes; shift ;;
            --require-same-scope) same_scope=yes; shift ;;
            --allowed-signers|--identity)
                (( $# >= 2 )) && [[ -n $2 ]] || die "Missing value for $1"
                if [[ $1 == --allowed-signers ]]; then allowed=$2; else identity=$2; fi
                shift 2 ;;
            --json|--markdown)
                [[ $format == text ]] || die 'Select one review format'
                format=${1#--}; shift ;;
            --fail-on-regression) gate=yes; shift ;;
            *) die "Unknown review option: $1" ;;
        esac
    done
    if [[ -n $inventory || -n $packet_dir ]]; then
        [[ -f $inventory && -r $inventory && -d $packet_dir ]] || die 'Supply --inventory FILE and --packets DIRECTORY together'
        (( ${#labels[@]} == 0 )) || die 'Choose an inventory or explicit --host arguments'
        while IFS= read -r label || [[ -n $label ]]; do
            label=${label%$'\r'}
            [[ -z $label || $label == \#* ]] || add_host "$label" "$packet_dir/$label"
        done < "$inventory"
    fi
    (( ${#labels[@]} )) || die 'Supply at least one --host LABEL PACKET_DIRECTORY'
    if [[ $host_identities == yes ]]; then
        [[ -n $allowed && -z $identity ]] || die 'Use --host-identities with --allowed-signers and without a shared --identity'
        verification=host
    elif [[ -n $allowed || -n $identity ]]; then
        [[ -n $allowed && -n $identity ]] || die 'Supply both --allowed-signers and --identity'
        verification=shared
        verify_args=(--allowed-signers "$allowed" --identity "$identity")
    fi
    need jq
    temp=$(mktemp -d) || die 'Cannot stage review'
    trap 'rm -rf -- "$temp"' EXIT
    if [[ -n $policy ]]; then
        read_policy "$policy" policy_ids
        printf '%s\n' "${!policy_ids[@]}" | jq -Rn '[inputs]|sort' > "$temp/policy.json"
    else
        printf 'null\n' > "$temp/policy.json"
    fi
    local i now captured stamp comparison
    now=$(date +%s)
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
        if [[ $verification == host ]]; then verify_args=(--allowed-signers "$allowed" --identity "$label"); fi
        verify_evidence_command "$snapshot" "${verify_args[@]}" >/dev/null || die "Evidence verification failed for $label"
        IFS= read -r audit_id < "$snapshot/audit-id.txt"
        [[ $audit_id =~ ^audit-[0-9]{8}T[0-9]{6}Z-[A-Za-z0-9]{8}$ ]] || die "Invalid audit ID for $label"
        if [[ -n $max_hours ]]; then
            stamp=${audit_id#audit-}
            captured=$(date -u -d "${stamp:0:4}-${stamp:4:2}-${stamp:6:2} ${stamp:9:2}:${stamp:11:2}:${stamp:13:2}" +%s) || die "Invalid audit timestamp for $label"
            (( captured <= now && now-captured <= max_hours*3600 )) || die "Evidence for $label falls outside the requested time window"
        fi
        comparison=yes
        if [[ ! -e $snapshot/changes.json ]]; then
            comparison=no
            [[ $gate == no ]] || die "Export $label with evidence --before ID to use the regression gate"
            printf 'null\n' > "$snapshot/changes.json"
            printf 'null\n' > "$snapshot/before.json"
        fi
        jq -ces --arg host "$label" --arg audit "$audit_id" --arg comparison "$comparison" \
            --slurpfile delta "$snapshot/changes.json" --slurpfile prior "$snapshot/before.json" '
            def valid_report:
                (.checks|type)=="array" and (.checks|length)>0 and
                (.profile=="server" or .profile=="lab") and
                (.version|type)=="string" and (.root|type)=="string" and
                all(.checks[]; (.id|test("^SB-[A-Z]+-[0-9]{3}$")) and
                    (.status as $s | ["PASS","FAIL","UNKNOWN","WAIVED"]|index($s)!=null)) and
                (([.checks[].id]|unique|length)==(.checks|length));
            if length!=1 or (.[0]|valid_report|not) then error("invalid audit report") else .[0] end |
            if ($delta|length)!=1 or ($prior|length)!=1 then error("invalid change packet") else . end |
            (if $comparison=="no" then null else
                if ($prior[0]|valid_report|not) or ($delta[0].after!=$audit) or
                   ($prior[0].profile!=.profile) or ($prior[0].root!=.root) or
                   ($prior[0].version!=.version) or
                   (([$prior[0].checks[].id]|sort)!=([.checks[].id]|sort))
                then error("incompatible change packet") else . end |
                ($prior[0].checks|map({key:.id,value:.status})|from_entries) as $old |
                [.checks[]|select((.status=="FAIL" and $old[.id]!="FAIL") or
                    (.status=="UNKNOWN" and $old[.id]=="PASS"))|{id,from:$old[.id],to:.status}] as $changes |
                if $delta[0].newly_failing!=([$changes[]|select(.to=="FAIL")]|length) or
                   $delta[0].lost_passing_evidence!=([$changes[]|select(.to=="UNKNOWN")]|length)
                then error("inconsistent regression counts") else $changes end
             end) as $regressions |
            {host:$host, audit:$audit, profile, version, ids:([.checks[].id]|sort), selected:(.checks|length),
             statuses:(reduce .checks[].status as $s ({PASS:0,FAIL:0,UNKNOWN:0,WAIVED:0}; .[$s]+=1)),
             failing:[.checks[]|select(.status=="FAIL")|.id],
             regressions:(if $regressions==null then null else ($regressions|length) end),
             regression_details:$regressions} |
            .coverage=(if .selected==.statuses.WAIVED then null else
                (100*(.statuses.PASS+.statuses.FAIL)/(.selected-.statuses.WAIVED)|floor) end)
        ' "$snapshot/report.json" >> "$temp/rows" || die "Invalid report for $label"
    done
    jq -s --arg identity "$identity" --arg verification "$verification" --arg scope "$same_scope" --slurpfile policy "$temp/policy.json" \
        --arg gate "$gate" --argjson minimum "${min_coverage:-null}" '
        (group_by(.audit)|map(select(length>1)|map(.host)|join(", "))) as $duplicates |
        if ($duplicates|length)>0 then error("same audit assigned to: "+($duplicates|join("; "))) else . end |
        .[0] as $reference |
        (map(select([.version,.profile,.ids]!=[$reference.version,$reference.profile,$reference.ids])|.host)) as $different |
        if $scope=="yes" and ($different|length)>0 then
            error("version, profile or check selection differs from "+$reference.host+": "+($different|join(", ")))
        else . end |
        if $policy[0]!=null then
            (map(select(.ids!=$policy[0]) |
                .host+" (missing: "+(($policy[0]-.ids)|join(", "))+"; extra: "+((.ids-$policy[0])|join(", "))+")")) as $mismatches |
            if ($mismatches|length)>0 then error("required policy mismatch: "+($mismatches|join("; "))) else . end
        else . end |
        map(del(.ids)) |
        {verification:$verification, verified_identity:(if $identity=="" then null else $identity end),
         hosts:sort_by(.host), failing_controls:([.[] as $h|$h.failing[]|{id:.,host:$h.host}]
             |group_by(.id)|map({id:.[0].id,hosts:(map(.host)|sort)})
             |sort_by([-(.hosts|length),.id]))} |
        .gate={min_coverage:$minimum,fail_on_regression:($gate=="yes"),violations:[
            .hosts[] |
            (if $gate=="yes" and .regressions>0 then {host,reason:"regression"} else empty end),
            (if $minimum!=null and (.coverage==null or .coverage<$minimum)
             then {host,reason:"insufficient_coverage"} else empty end)]} |
        .gate.decision=(if $gate=="no" and $minimum==null then "informational"
            elif (.gate.violations|length)>0 then "hold" else "pass" end)
    ' "$temp/rows" > "$temp/review.json" || die 'Cannot assemble multi-host review'
    if [[ $format == json ]]; then cat -- "$temp/review.json"
    elif [[ $format == markdown ]]; then
        jq -r '
            "# Linux rollout review", "",
            ("Packets reviewed: "+(.hosts|length|tostring)+". Verification: "+.verification+"."),
            ("Gate: "+.gate.decision+"."),
            (.gate.violations[]|"- `\(.host)` · \(.reason)"),
            "", "| Host | Selected | Failed | Unknown | Waived | Evidence coverage (%) | Regressions |",
            "| --- | ---: | ---: | ---: | ---: | ---: | ---: |",
            (.hosts[]|"| `\(.host)` | \(.selected) | \(.statuses.FAIL) | \(.statuses.UNKNOWN) | \(.statuses.WAIVED) | \(.coverage // "unavailable") | \(.regressions // "unavailable") |"),
            (if any(.hosts[]; .regressions>0) then "", "## Regressions", "",
                (.hosts[] as $h | $h.regression_details[]? | "- `\($h.host)` · `\(.id)` · \(.from) → \(.to)") else empty end),
            (if (.failing_controls|length)>0 then "", "## Failing controls", "",
                (.failing_controls[]|"- `\(.id)` · "+(.hosts|map("`"+.+"`")|join(", "))) else empty end)
        ' "$temp/review.json"
    else
        jq -r '
            "Host review ("+(.hosts|length|tostring)+" packets)",
            (if .verification=="host" then "Verified a signer authorized for each host label."
             elif .verification=="shared" then "Verified signer: "+.verified_identity
             else "Checksums verified. Signer identity unchecked." end),
            ("Gate: "+.gate.decision),
            (.gate.violations[]|"  \(.host)  \(.reason)"),
            (.hosts[]|"\(.host)  selected=\(.selected)  \(.statuses.FAIL) failed  \(.statuses.UNKNOWN) unknown  \(.statuses.WAIVED) waived  evidence(%)=\(.coverage // "unavailable")  regressions=\(.regressions // "unavailable")"),
            (.hosts[] as $h | $h.regression_details[]? | "  \($h.host)  \(.id)  \(.from) -> \(.to)"),
            (if (.failing_controls|length)>0 then "Failing controls by affected host count",
                (.failing_controls[]|"\(.id)  \(.hosts|length)  \(.hosts|join(", "))") else empty end)
        ' "$temp/review.json"
    fi
    if jq -e '.gate.decision=="hold"' "$temp/review.json" >/dev/null; then return 1; fi
)
