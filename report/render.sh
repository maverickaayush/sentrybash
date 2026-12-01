# shellcheck shell=bash
category_score() {
    local applicable=${CAT_TOTAL[$1]} passing=${CAT_PASS[$1]}
    if (( applicable > 0 )); then printf '%d' "$((100*passing/applicable))"; else printf 'null'; fi
}
score_label() {
    if [[ $1 == null ]]; then printf 'unavailable'; return; fi
    printf '%s / 100' "$1"
    if [[ -n ${2:-} ]]; then printf ' (%s)' "$2"; fi
}
coverage_summary() {
    if (( applicable_checks == 0 )); then
        printf 'Evidence coverage unavailable (all selected checks waived)'
    else
        printf 'Evidence coverage: %d of %d applicable checks (%d%%)' "$observed_checks" "$applicable_checks" "$coverage"
    fi
}
render_json() {
    local i key sep='' field value
    printf '{"version":'; json_string "$VERSION"
    printf ',"profile":'; json_string "$profile"
    printf ',"root":'; json_string "$SB_ROOT"
    printf ',"score":%s,"grade":' "$score"; json_string "$grade"
    printf ',"coverage":{"observed":%d,"applicable":%d,"percent":%s}' "$observed_checks" "$applicable_checks" "$coverage"
    printf ',"unknown_count":%d,"waived_count":%d,"checks":[' "$unknowns" "$waived"
    for ((i=0;i<count;i++)); do
        printf '%s{' "$sep"; field=''
        for key in id title category severity status observed expected reference remediation risk; do
            local -n values="R_${key}"
            value=${values[i]}
            printf '%s"%s":' "$field" "$key"; json_string "$value"; field=,
        done
        printf '}'; sep=,
    done
    printf '],"categories":{'; sep=''
    for key in "${!CAT_TOTAL[@]}"; do
        printf '%s' "$sep"; json_string "$key"
        value=$(category_score "$key")
        printf ':{"score":%s}' "$value"; sep=,
    done
    printf '}}\n'
}
render_prometheus() {
    local status category score_value=$score
    local -A statuses=()
    for status in "${R_status[@]}"; do statuses[$status]=$(( ${statuses[$status]:-0} + 1 )); done
    [[ $score_value != null ]] || score_value=NaN
    printf '# HELP sentrybash_audit_score Weighted audit score from 0 to 100.\n# TYPE sentrybash_audit_score gauge\n'
    printf 'sentrybash_audit_score{profile="%s"} %s\n' "$profile" "$score_value"
    printf '# HELP sentrybash_audit_checks Number of selected controls by result.\n# TYPE sentrybash_audit_checks gauge\n'
    for status in PASS FAIL UNKNOWN WAIVED; do
        printf 'sentrybash_audit_checks{profile="%s",status="%s"} %d\n' "$profile" "$status" "${statuses[$status]:-0}"
    done
    printf '# HELP sentrybash_category_score Weighted category score from 0 to 100.\n# TYPE sentrybash_category_score gauge\n'
    for category in "${!CAT_TOTAL[@]}"; do
        score_value=$(category_score "$category")
        [[ $score_value != null ]] || score_value=NaN
        printf 'sentrybash_category_score{profile="%s",category="%s"} %s\n' "$profile" "$category" "$score_value"
    done
}
render_brief() {
    local i level failures=0 passes=0 noun=checks
    (( count != 1 )) || noun=check
    for ((i=0;i<count;i++)); do
        case ${R_status[i]} in
            FAIL) failures=$((failures+1)) ;;
            PASS) passes=$((passes+1)) ;;
        esac
    done
    printf 'Audit summary | profile %s | score %s\n' "$profile" "$(score_label "$score")"
    printf '%d passed, %d failed, %d unknown, %d waived (%d %s)\n' "$passes" "$failures" "$unknowns" "$waived" "$count" "$noun"
    coverage_summary; printf '\n'
    for level in high medium low; do
        for ((i=0;i<count;i++)); do
            [[ ${R_status[i]} == FAIL && ${R_severity[i]} == "$level" ]] || continue
            printf '\n%s %s  ' "${level^^}" "${R_id[i]}"; text_safe "${R_title[i]}"; printf '\n  Found: '
            text_safe "${R_observed[i]}"; printf '\n  Next: '; text_safe "${R_remediation[i]}"; printf '\n'
        done
    done
    if (( unknowns > 0 )); then printf '\nUse audit without --brief to inspect the %d unknown results.\n' "$unknowns"; fi
}
render_text() {
    local i key value
    printf 'SentryBash %s | profile: %s | root: ' "$VERSION" "$profile"; text_safe "$SB_ROOT"; printf '\n'
    for ((i=0;i<count;i++)); do
        printf '%-7s %-14s ' "${R_status[i]}" "${R_id[i]}"; text_safe "${R_title[i]}"
        printf ' ['; text_safe "${R_observed[i]}"; printf ']\n'
    done
    printf 'Score: %s | checks: %d | unknown: %d | waived: %d\n' "$(score_label "$score" "$grade")" "$count" "$unknowns" "$waived"
    coverage_summary; printf '\n'
    for key in "${!CAT_TOTAL[@]}"; do
        value=$(category_score "$key")
        printf '  %-12s %s\n' "$key" "$(score_label "$value")"
    done
    if (( unknowns > 0 )); then printf 'Some checks need more evidence or manual review; see UNKNOWN rows above.\n'; fi
    printf 'Scope: local checks only; no certification or complete security guarantee.\n'
}
render_junit() {
    local i failures=0 skipped=0
    for ((i=0;i<count;i++)); do
        case ${R_status[i]} in FAIL) failures=$((failures+1));; UNKNOWN|WAIVED) skipped=$((skipped+1));; esac
    done
    printf '<?xml version="1.0" encoding="UTF-8"?>\n<testsuite name="SentryBash" tests="%d" failures="%d" skipped="%d">\n' "$count" "$failures" "$skipped"
    for ((i=0;i<count;i++)); do
        printf '<testcase classname="'; xml_string "${R_category[i]}"; printf '" name="'; xml_string "${R_id[i]} ${R_title[i]}"; printf '">'
        case ${R_status[i]} in
            FAIL) printf '<failure message="'; xml_string "${R_observed[i]}"; printf '">'; xml_string "Expected: ${R_expected[i]}"; printf '</failure>' ;;
            UNKNOWN|WAIVED) printf '<skipped message="'; xml_string "${R_observed[i]}"; printf '"/>' ;;
        esac
        printf '</testcase>\n'
    done
    printf '</testsuite>\n'
}
render_markdown() {
    local i
    printf '# SentryBash audit\n\nScore: **%s**. Profile: %s. Unknown: %d. Waived: %d.\n\n' "$(score_label "$score" "$grade")" "$profile" "$unknowns" "$waived"
    coverage_summary; printf '\n\n'
    printf 'Local evidence only; no certification or complete security guarantee.\n\n'
    for ((i=0;i<count;i++)); do
        printf '## %s — %s\n\n' "${R_id[i]}" "$(markdown_string "${R_title[i]}")"
        printf '%s · %s · %s\n\n' "${R_status[i]}" "${R_severity[i]}" "${R_category[i]}"
        printf 'Observed: %s\n\nExpected: %s\n\nRemediation: %s\n\n' "$(markdown_string "${R_observed[i]}")" "$(markdown_string "${R_expected[i]}")" "$(markdown_string "${R_remediation[i]}")"
    done
}
render_html() {
    local i key value=0 category_label status amount disabled
    local -A totals=()
    for status in "${R_status[@]}"; do totals[$status]=$(( ${totals[$status]:-0} + 1 )); done
    cat <<'HTML'
<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; img-src 'none'">
<title>SentryBash audit</title><style>
body{font:16px/1.6 system-ui,sans-serif;max-width:1050px;margin:40px auto;padding:0 24px;color:#182b36;background:#f4f7f8}h1,h2{line-height:1.2}.summary,article{background:white;padding:24px;margin:18px 0;border:1px solid #ccd9df;border-radius:8px}.status{font-weight:700}.FAIL{border-left:6px solid #ae2525}.PASS{border-left:6px solid #167057}.UNKNOWN,.WAIVED{border-left:6px solid #996200}dt{font-weight:700}dd{margin:0 0 12px;overflow-wrap:anywhere}svg{max-width:100%;height:auto}footer{margin:30px 0;color:#425b68}@media print{body{background:white;margin:0}article{break-inside:avoid}}
fieldset{border:0;padding:0;margin:1.5rem 0;min-width:0}legend{font-weight:700}
label{display:inline-flex;min-height:44px;align-items:center;gap:.4rem;margin-right:1rem;cursor:pointer}
label:focus-within{outline:2px solid #21557b;outline-offset:2px}
@media screen {
main:has(#show-FAIL:checked) article:not(.FAIL),
main:has(#show-UNKNOWN:checked) article:not(.UNKNOWN),
main:has(#show-WAIVED:checked) article:not(.WAIVED),
main:has(#show-PASS:checked) article:not(.PASS){display:none}
}
@media print{fieldset{display:none}}
</style><header><h1>SentryBash audit evidence</h1></header><main><section class="summary" aria-label="Audit summary">
HTML
    printf '<h2>Score %s</h2><p>Profile: %s · Checks: %d · Unknown: %d · Waived: %d</p>\n' "$(score_label "$score" "$grade")" "$profile" "$count" "$unknowns" "$waived"
    printf '<p>'; coverage_summary; printf '</p>'
    printf '<p>Root: '; xml_string "$SB_ROOT"; printf '</p><p>Local configuration evidence; this report does not certify compliance.</p>'
    for key in "${!CAT_TOTAL[@]}"; do
        value=$(category_score "$key")
        if [[ $value == null ]]; then
            value=0; category_label='unavailable (all selected controls waived)'
        else
            category_label="$value / 100"
        fi
        printf '<p>'; xml_string "$key"; printf ': '; xml_string "$category_label"; printf '</p>' 
        printf '<svg viewBox="0 0 100 3" role="img" aria-label="'; xml_string "$key score $category_label"; printf '"><rect width="100" height="3" fill="#d9e3e7"/><rect width="%d" height="3" fill="#167057"/></svg>' "$value"
    done
    printf '</section><fieldset><legend>Show findings</legend><label><input type="radio" name="status" checked>All (%d)</label>' "$count"
    for status in FAIL UNKNOWN WAIVED PASS; do
        amount=${totals[$status]:-0}
        disabled=''
        (( amount > 0 )) || disabled=' disabled'
        printf '<label><input type="radio" name="status" id="show-%s"%s>%s (%d)</label>' "$status" "$disabled" "$status" "$amount"
    done
    printf '</fieldset>'
    for ((i=0;i<count;i++)); do
        printf '<article class="%s"><h2>' "${R_status[i]}"; xml_string "${R_id[i]} — ${R_title[i]}"; printf '</h2><p class="status">'
        xml_string "${R_status[i]} · ${R_severity[i]} · ${R_category[i]}"; printf '</p><dl>'
        local field label
        for field in observed expected remediation reference; do
            local -n values="R_${field}"
            label=${field^}; printf '<dt>%s</dt><dd>' "$label"; xml_string "${values[i]}"; printf '</dd>'
        done
        printf '</dl></article>'
    done
    printf '</main><footer>Generated locally by SentryBash %s. Unknown evidence earns no score. Waivers are excluded.</footer></html>\n' "$VERSION"
}
render() { "render_$format"; }
write_report() {
    local output=$1 temp
    [[ $output != - ]] || { render; return; }
    [[ ! -d $output && ! -L $output ]] || die 'Report destination must be a regular file path, not a directory or symlink'
    temp=$(mktemp -- "${output}.tmp.XXXXXXXX") || die 'Cannot create report file'
    if render > "$temp" && mv -f -- "$temp" "$output"; then printf 'Report written: %s\n' "$output" >&2; else rm -f -- "$temp"; die 'Cannot write report'; fi
}
