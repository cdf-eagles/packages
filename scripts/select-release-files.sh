#!/bin/sh
#
# Choose which of a project's listed release files the site serves.
#
# Usage: select-release-files.sh <list> <ages> <retention-days>
#
# <list> holds the project's manifest lines,
# "<tag> <release candidate tag> <file> <sha256>", already checked by
# fetch-release-files.sh. <ages> holds one "<tag> <days>" line for every tag
# in <list>: the whole days since the release was published. The lines to
# serve are printed unchanged, in the order of <list>; each line left out is
# named on standard error.
#
# For each package format (the file's extension), the newest release that
# lists a file of that format is always served, whatever its age. Older
# releases are served while they are at most <retention-days> days old,
# except FreeBSD .pkg files: a pkg catalogue holds one version of each
# package (pkg update replaces an older one and reports an error), so only
# the newest .pkg is served. Releases are ordered by their vX.Y.Z tags.

set -eu

if [ "$#" -ne 3 ]; then
    echo "usage: $0 <list> <ages> <retention-days>" >&2
    exit 64
fi

list=$1
ages=$2
days=$3

case ${days} in
    '' | *[!0-9]*)
        echo "retention must be a whole number of days: '${days}'" >&2
        exit 64
        ;;
    *) ;;
esac
for f in "${list}" "${ages}"; do
    if [ ! -f "${f}" ]; then
        echo "no such file: ${f}" >&2
        exit 66
    fi
done

awk -v days="${days}" '
    # tag_key turns vX.Y.Z into a fixed-width key that sorts as text.
    function tag_key(tag,    parts) {
        split(substr(tag, 2), parts, ".")
        return sprintf("%09d%09d%09d", parts[1], parts[2], parts[3])
    }
    function format(file,    n, parts) {
        n = split(file, parts, ".")
        return parts[n]
    }
    FILENAME == ARGV[1] {
        if ($0 ~ /^[ \t]*(#|$)/) next
        if (NF != 2 || $1 !~ /^v[0-9]+\.[0-9]+\.[0-9]+$/ || $2 !~ /^[0-9]+$/) {
            printf "bad age line: %s\n", $0 > "/dev/stderr"
            bad = 1
            exit
        }
        age[$1] = $2 + 0
        next
    }
    {
        if ($0 ~ /^[ \t]*(#|$)/) next
        n++
        tag[n] = $1
        file[n] = $3
        line[n] = $0
        if (!($1 in age)) {
            printf "no age for %s\n", $1 > "/dev/stderr"
            bad = 1
            exit
        }
        f = format($3)
        if (!(f in newest) || tag_key($1) > tag_key(newest[f])) newest[f] = $1
    }
    END {
        if (bad) exit 65
        for (i = 1; i <= n; i++) {
            f = format(file[i])
            if (tag[i] == newest[f]) {
                print line[i]
            } else if (f == "pkg") {
                printf "superseded: %s (%s; a pkg catalogue holds only the newest version)\n", file[i], tag[i] > "/dev/stderr"
            } else if (age[tag[i]] <= days) {
                print line[i]
            } else {
                printf "expired: %s (%s, published %d days ago; retention %d days)\n", file[i], tag[i], age[tag[i]], days > "/dev/stderr"
            }
        }
    }
' "${ages}" "${list}"
