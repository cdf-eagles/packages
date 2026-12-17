#!/bin/sh
#
# Build the signed FreeBSD pkg repository from the .pkg files in a directory
# of release files, into the freebsd/ folder of an existing site. Runs on
# FreeBSD only, since it needs pkg(8).
#
# Usage: build-freebsd-repository.sh <input-dir> <site-dir>
#
# Environment:
#   PKG_KEY_FILE  RSA private key (PEM) that signs the catalogue; clients
#                 trust its public key with signature_type "pubkey"
#   PKG_PUBKEY    path the clients keep that public key at, written into
#                 packages.conf
#   SITE_URL      address the site is served from, written into
#                 packages.conf
#
# The repository serves one ABI, FreeBSD:15:amd64, and takes packages built
# for it or for every FreeBSD 15 architecture (FreeBSD:15:*). A pkg client
# keeps one package of each name and origin from a repository, so the build
# refuses a second.

set -eu

if [ "$#" -ne 2 ]; then
    echo "usage: $0 <input-dir> <site-dir>" >&2
    exit 64
fi

input=$1
site=$2
: "${PKG_KEY_FILE:?PKG_KEY_FILE is not set}"
: "${PKG_PUBKEY:?PKG_PUBKEY is not set}"
: "${SITE_URL:?SITE_URL is not set}"

abi="FreeBSD:15:amd64"
repo="${site}/freebsd/${abi}"

if [ ! -d "${site}" ]; then
    echo "no site directory: ${site}" >&2
    exit 66
fi
rm -rf "${site}/freebsd"
mkdir -p "${repo}/All"
seen=$(mktemp)
trap 'rm -f "${seen}"' EXIT

for f in "${input}"/*.pkg; do
    [ -e "${f}" ] || continue
    name=$(pkg query -F "${f}" '%n')
    origin=$(pkg query -F "${f}" '%o')
    version=$(pkg query -F "${f}" '%v')
    pkgabi=$(pkg query -F "${f}" '%q')
    if [ -z "${name}" ] || [ -z "${origin}" ] || [ -z "${version}" ]; then
        echo "no name, origin, or version in ${f}" >&2
        exit 65
    fi
    case ${pkgabi} in
        "${abi}" | 'FreeBSD:15:*') ;;
        *)
            echo "${f} is built for '${pkgabi}'; only ${abi} and FreeBSD:15:* are served" >&2
            exit 65
            ;;
    esac
    while read -r seen_name seen_origin seen_file; do
        if [ "${seen_name}" = "${name}" ]; then
            echo "${name} is listed twice (${seen_file} and $(basename "${f}")); a catalogue holds one version" >&2
            exit 65
        fi
        if [ "${seen_origin}" = "${origin}" ]; then
            echo "${origin} is listed twice (${seen_file} and $(basename "${f}")); a catalogue holds one package of an origin" >&2
            exit 65
        fi
    done < "${seen}"
    printf '%s %s %s\n' "${name}" "${origin}" "$(basename "${f}")" >> "${seen}"
    cp "${f}" "${repo}/All/${name}-${version}.pkg"
done

pkg repo -q "${repo}" "${PKG_KEY_FILE}"

# ${ABI} is written as is: pkg expands it on the client.
# shellcheck disable=SC2016
abi_var='${ABI}'
cat > "${site}/packages.conf" <<CONF
packages: {
  url: "${SITE_URL}/freebsd/${abi_var}",
  signature_type: "pubkey",
  pubkey: "${PKG_PUBKEY}",
  enabled: yes
}
CONF
ls -lR "${site}/freebsd"
