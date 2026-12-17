#!/bin/sh
#
# Test select-release-files.sh: which listed release files the site serves.
#
# Usage: test-select-release-files.sh
#
# Run from the repository root. Needs only sh and awk.

set -eu

work=$(mktemp -d)
trap 'rm -rf "${work}"' EXIT
fails=0

sum=0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef

cat > "${work}/list" <<LIST
# A comment and a blank line are skipped.

v1.2.0 v1.2.0-rc.1 tool-1.2.0-1.x86_64.rpm ${sum}
v1.2.0 v1.2.0-rc.1 tool-1.2.0.pkg ${sum}
v1.10.0 v1.10.0-rc.2 tool-1.10.0-1.x86_64.rpm ${sum}
v1.10.0 v1.10.0-rc.2 tool-1.10.0.pkg ${sum}
v1.3.0 v1.3.0-rc.1 tool-1.3.0-1.x86_64.rpm ${sum}
v1.3.0 v1.3.0-rc.1 tool-1.3.0.pkg ${sum}
v1.3.0 v1.3.0-rc.1 tool_1.3.0_all.deb ${sum}
LIST

# check NAME EXPECTED-EXIT EXPECTED-STDOUT-FILE [STDERR-TEXT] -- runs the script
# on ${work}/list and ${work}/ages with retention ${retention}.
check() {
    name=$1
    want_rc=$2
    want_out=$3
    want_err=${4:-}
    set +e
    sh scripts/select-release-files.sh "${work}/list" "${work}/ages" "${retention}" \
        > "${work}/out" 2> "${work}/err"
    rc=$?
    set -e
    if [ "${rc}" -ne "${want_rc}" ]; then
        echo "FAIL ${name}: exit ${rc}, not ${want_rc}"
        cat "${work}/err"
        fails=$((fails + 1))
        return
    fi
    if ! cmp -s "${want_out}" "${work}/out"; then
        echo "FAIL ${name}: wrong lines"
        diff "${want_out}" "${work}/out" || true
        fails=$((fails + 1))
        return
    fi
    if [ -n "${want_err}" ] && ! grep -qF "${want_err}" "${work}/err"; then
        echo "FAIL ${name}: standard error lacks '${want_err}'"
        cat "${work}/err"
        fails=$((fails + 1))
        return
    fi
    echo "PASS ${name}"
}

# v1.10.0 is the newest release: tags compare by number, not as text.
retention=90
cat > "${work}/ages" <<AGES
v1.2.0 200
v1.10.0 500
v1.3.0 30
AGES
grep -E 'tool-1\.10\.0|tool-1\.3\.0-1|tool_1\.3\.0' "${work}/list" > "${work}/want"
check "newest kept at any age, recent kept, old expired, one .pkg" 0 "${work}/want" \
    "expired: tool-1.2.0-1.x86_64.rpm (v1.2.0, published 200 days ago; retention 90 days)"
check "superseded .pkg named" 0 "${work}/want" \
    "superseded: tool-1.3.0.pkg (v1.3.0; a pkg catalogue holds only the newest version)"

# The newest release of each format is kept: v1.3.0 is the only .deb.
retention=10
grep -E 'tool-1\.10\.0|tool_1\.3\.0' "${work}/list" > "${work}/want"
check "newest of each format kept" 0 "${work}/want"

# The retention boundary is inclusive.
retention=200
grep -E 'tool-1\.2\.0-1|tool-1\.10\.0|tool-1\.3\.0-1|tool_1\.3\.0' "${work}/list" > "${work}/want"
check "a release exactly at the retention is kept" 0 "${work}/want"

# A tag with no age fails closed.
retention=90
printf 'v1.2.0 200\nv1.10.0 500\n' > "${work}/ages"
: > "${work}/want"
check "a missing age is refused" 65 "${work}/want" "no age for v1.3.0"

printf 'v1.2.0 200\nv1.10.0 5x\nv1.3.0 30\n' > "${work}/ages"
check "a bad age line is refused" 65 "${work}/want" "bad age line: v1.10.0 5x"

printf 'v1.2.0 200\nv1.10.0 500\nv1.3.0 30\n' > "${work}/ages"
retention=9x
check "a bad retention is refused" 64 "${work}/want" "retention must be a whole number"

if [ "${fails}" -ne 0 ]; then
    echo "SELECT TEST FAIL: ${fails} failed"
    exit 1
fi
echo "SELECT TEST PASS"
