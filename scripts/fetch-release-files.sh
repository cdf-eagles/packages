#!/bin/sh
#
# Download the release files listed in sources/<project>.txt that the site
# serves, check each against the SHA-256 in the list, and verify its build
# provenance attestation against the project's release workflow.
#
# Usage: fetch-release-files.sh <output-dir>
#
# Run from the repository root with gh on PATH and signed in (GH_TOKEN in CI). Prints
# the number of files fetched as its last line.
#
# Which files are served is decided by select-release-files.sh from each
# release's age, read from GitHub: the newest release of each format always,
# older ones while they are at most RETENTION_DAYS days old (default 90), and
# only the newest FreeBSD .pkg. The lists stay the full record of every
# release.

set -eu

if [ "$#" -ne 1 ]; then
    echo "usage: $0 <output-dir>" >&2
    exit 64
fi

out=$1
retention=${RETENTION_DAYS:-90}
mkdir -p "${out}"
tmp=$(mktemp -d)
trap 'rm -rf "${tmp}"' EXIT
count=0

if command -v sha256sum > /dev/null 2>&1; then
    sum="sha256sum"
else
    sum="shasum -a 256"
fi

for conf in sources/*.conf; do
    [ -e "${conf}" ] || continue
    project=$(basename "${conf}" .conf)
    list="sources/${project}.txt"
    repository=$(sed -n 's/^repository=//p' "${conf}")
    signer=$(sed -n 's/^signer_workflow=//p' "${conf}")
    if ! printf '%s\n' "${repository}" | grep -Eqx '[A-Za-z0-9-]+/[A-Za-z0-9._-]+'; then
        echo "${conf}: bad repository '${repository}'" >&2
        exit 65
    fi
    if ! printf '%s\n' "${signer}" | grep -Eqx '\.github/workflows/[A-Za-z0-9._-]+\.ya?ml'; then
        echo "${conf}: bad signer_workflow '${signer}'" >&2
        exit 65
    fi
    if [ ! -f "${list}" ]; then
        echo "${conf}: no ${list}" >&2
        exit 66
    fi

    # Check every line, and read the age of each release once.
    : > "${tmp}/lines"
    : > "${tmp}/ages"
    while read -r tag rc file sha extra; do
        case ${tag} in '' | '#'*) continue ;; *) ;; esac
        if [ -n "${extra}" ] \
            || ! printf '%s\n' "${tag}" | grep -Eqx 'v[0-9]+\.[0-9]+\.[0-9]+' \
            || ! printf '%s\n' "${rc}" | grep -Eqx "${tag}-rc\\.[0-9]+" \
            || ! printf '%s\n' "${file}" | grep -Eqx '[A-Za-z0-9._+-]+\.(deb|rpm|apk|pkg)' \
            || ! printf '%s\n' "${sha}" | grep -Eqx '[0-9a-f]{64}'; then
            echo "${list}: bad line: ${tag} ${rc} ${file} ${sha} ${extra}" >&2
            exit 65
        fi
        if [ -e "${out}/${file}" ] || awk -v f="${file}" '$3 == f { found = 1 } END { exit !found }' "${tmp}/lines"; then
            echo "${list}: ${file} is listed twice" >&2
            exit 65
        fi
        printf '%s %s %s %s\n' "${tag}" "${rc}" "${file}" "${sha}" >> "${tmp}/lines"
        if ! awk -v t="${tag}" '$1 == t { found = 1 } END { exit !found }' "${tmp}/ages"; then
            age=$(gh release view "${tag}" --repo "${repository}" --json publishedAt \
                --jq '((now - (.publishedAt | fromdateiso8601)) / 86400 | floor)')
            echo "${repository} ${tag}: published ${age} days ago"
            printf '%s %s\n' "${tag}" "${age}" >> "${tmp}/ages"
        fi
    done < "${list}"

    sh scripts/select-release-files.sh "${tmp}/lines" "${tmp}/ages" "${retention}" \
        > "${tmp}/selected"

    while read -r tag rc file sha; do
        echo "== ${repository} ${tag} ${file}"
        gh release download "${tag}" --repo "${repository}" --pattern "${file}" --dir "${tmp}"
        # shellcheck disable=SC2086
        echo "${sha}  ${tmp}/${file}" | ${sum} -c -
        gh attestation verify "${tmp}/${file}" --repo "${repository}" \
            --signer-workflow "${repository}/${signer}" \
            --source-ref "refs/tags/${rc}" > /dev/null
        echo "attestation verified: ${file}"
        mv "${tmp}/${file}" "${out}/${file}"
        count=$((count + 1))
    done < "${tmp}/selected"
done

echo "${count}"
