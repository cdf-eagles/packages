#!/bin/sh
#
# Prove the FreeBSD repository end to end on a throwaway FreeBSD 15 host:
# build two versions of two stand-in packages, one for every FreeBSD 15
# architecture (FreeBSD:15:*) and one for FreeBSD:15:amd64, build and sign
# the repository with a throwaway RSA key, serve it as a file:// URL,
# install the first versions with pkg, publish the second, and check that
# pkg upgrades to them. Then check that the build refuses a package built
# for another ABI and a second version of one package, and that pkg
# refuses the catalogue when it trusts a different key.
#
# Usage: test-freebsd-repository.sh
#
# Run as root from the repository root on a FreeBSD 15 amd64 host that may
# be changed: it installs the stand-in packages. pkg reads only the test
# repository's configuration (pkg -R), so nothing is fetched from the
# network.

set -eu

if [ "$(uname -s)" != FreeBSD ] || [ "$(id -u)" -ne 0 ]; then
    echo "run as root on FreeBSD" >&2
    exit 70
fi

work=$(mktemp -d)
trap 'rm -rf "${work}"' EXIT

pkg -v
mkdir -p "${work}/repos"

openssl genrsa -out "${work}/packages-test.rsa" 2048 2> /dev/null
openssl rsa -in "${work}/packages-test.rsa" -pubout -out "${work}/packages-test.pub" 2> /dev/null
PKG_KEY_FILE="${work}/packages-test.rsa"
PKG_PUBKEY="${work}/packages-test.pub"
SITE_URL="file://${work}/site"
export PKG_KEY_FILE PKG_PUBKEY SITE_URL

# stand_in NAME VERSION ABI OUTPUT-DIR
stand_in() {
    stage="${work}/stage-$1-$2"
    mkdir -p "${stage}/root/usr/local/bin" "$4"
    printf '#!/bin/sh\necho "%s v%s"\n' "$1" "$2" > "${stage}/root/usr/local/bin/$1"
    cat > "${stage}/+MANIFEST" <<MANIFEST
name: "$1"
origin: "sysutils/$1"
version: "$2"
comment: "Stand-in package for the repository tests"
maintainer: "noreply@github.com"
www: "https://github.com/cdf-eagles/packages"
abi: "$3"
prefix: "/usr/local"
desc: "Stand-in package for the repository tests"
MANIFEST
    printf '@(root,wheel,0555) bin/%s\n' "$1" > "${stage}/plist"
    pkg create -M "${stage}/+MANIFEST" -p "${stage}/plist" -r "${stage}/root" -o "$4"
}

# check_version COMMAND VERSION
check_version() {
    got=$("/usr/local/bin/$1")
    if [ "${got}" != "$1 v$2" ]; then
        echo "FAIL freebsd: $1 printed '${got}', not v$2" >&2
        exit 1
    fi
    echo "PASS freebsd: $1 v$2"
}

build_site() {
    rm -rf "${work}/site"
    mkdir -p "${work}/site"
    sh scripts/build-freebsd-repository.sh "$1" "${work}/site"
}

# pkg reads only the test repository's configuration.
tpkg() {
    pkg -R "${work}/repos" "$@"
}

echo "== freebsd: install 1.0.0"
stand_in packages-test 1.0.0 'FreeBSD:15:*' "${work}/in-1"
stand_in packages-test-native 1.0.0 FreeBSD:15:amd64 "${work}/in-1"
build_site "${work}/in-1"
ls -l "${work}/site/freebsd/FreeBSD:15:amd64"
if [ ! -s "${work}/site/freebsd/FreeBSD:15:amd64/meta.conf" ]; then
    echo "FAIL build: no meta.conf in the repository" >&2
    exit 1
fi
cp "${work}/site/packages.conf" "${work}/repos/packages.conf"
cat "${work}/repos/packages.conf"
tpkg update -f
tpkg install -y packages-test packages-test-native
check_version packages-test 1.0.0
check_version packages-test-native 1.0.0

echo "== freebsd: upgrade to 1.0.1"
stand_in packages-test 1.0.1 'FreeBSD:15:*' "${work}/in-2"
stand_in packages-test-native 1.0.1 FreeBSD:15:amd64 "${work}/in-2"
build_site "${work}/in-2"
tpkg update -f
tpkg upgrade -y
check_version packages-test 1.0.1
check_version packages-test-native 1.0.1

echo "== build: refuse a package built for another ABI"
stand_in packages-test-other 1.0.0 FreeBSD:14:amd64 "${work}/in-abi"
mkdir -p "${work}/site-abi"
if sh scripts/build-freebsd-repository.sh "${work}/in-abi" "${work}/site-abi" > "${work}/abi.log" 2>&1; then
    echo "FAIL build: a package built for FreeBSD:14:amd64 was accepted" >&2
    exit 1
fi
if ! grep -q "is built for 'FreeBSD:14:amd64'" "${work}/abi.log"; then
    cat "${work}/abi.log" >&2
    echo "FAIL build: the build failed for a reason other than the ABI" >&2
    exit 1
fi
echo "PASS build: refused a package built for FreeBSD:14:amd64"

echo "== build: refuse a second package with the same origin"
mkdir -p "${work}/in-origin" "${work}/site-origin"
stand_in packages-test-renamed 1.0.0 'FreeBSD:15:*' "${work}/in-origin"
sed -i '' 's|^origin: .*|origin: "sysutils/packages-test"|' "${work}/stage-packages-test-renamed-1.0.0/+MANIFEST"
rm -f "${work}/in-origin"/*.pkg
pkg create -M "${work}/stage-packages-test-renamed-1.0.0/+MANIFEST" -p "${work}/stage-packages-test-renamed-1.0.0/plist" \
    -r "${work}/stage-packages-test-renamed-1.0.0/root" -o "${work}/in-origin"
cp "${work}/in-2"/packages-test-1.0.1.pkg "${work}/in-origin/"
if sh scripts/build-freebsd-repository.sh "${work}/in-origin" "${work}/site-origin" > "${work}/origin.log" 2>&1; then
    echo "FAIL build: two packages with the origin sysutils/packages-test were accepted" >&2
    exit 1
fi
if ! grep -q "sysutils/packages-test is listed twice" "${work}/origin.log"; then
    cat "${work}/origin.log" >&2
    echo "FAIL build: the build failed for a reason other than the shared origin" >&2
    exit 1
fi
echo "PASS build: refused a second package with the origin sysutils/packages-test"

echo "== build: refuse a second version of one package"
mkdir -p "${work}/in-two" "${work}/site-two"
cp "${work}/in-1"/packages-test-1.0.0.pkg "${work}/in-2"/packages-test-1.0.1.pkg "${work}/in-two/"
if sh scripts/build-freebsd-repository.sh "${work}/in-two" "${work}/site-two" > "${work}/two.log" 2>&1; then
    echo "FAIL build: two versions of packages-test were accepted" >&2
    exit 1
fi
if ! grep -q "packages-test is listed twice" "${work}/two.log"; then
    cat "${work}/two.log" >&2
    echo "FAIL build: the build failed for a reason other than the second version" >&2
    exit 1
fi
echo "PASS build: refused a second version of packages-test"

echo "== freebsd: refuse a catalogue signed by an untrusted key"
# pkg update reports a bad signature and exits 0 ("All repositories are up
# to date"), keeping any catalogue it verified before, so a fresh package
# database (PKG_DBDIR) holds no earlier one: with the untrusted key nothing
# can be queried from it, and the same steps with the right key are the
# control. Messages: "signature verification failure"
# (libpkg/pkgsign_ossl.c) and "Invalid signature" (libpkg/pkg_repo.c).
# fresh_query KEY-FILE NAME: update a fresh database trusting KEY-FILE's
# public half, then query packages-test from it.
fresh_query() {
    mkdir -p "${work}/db-$2"
    openssl rsa -in "$1" -pubout -out "${PKG_PUBKEY}" 2> /dev/null
    set +e
    pkg -o PKG_DBDIR="${work}/db-$2" -R "${work}/repos" update -f > "${work}/$2-update.log" 2>&1
    echo "pkg update ($2) rc=$?"
    pkg -o PKG_DBDIR="${work}/db-$2" -R "${work}/repos" rquery -U -r packages '%n-%v' packages-test \
        > "${work}/$2-query.log" 2>&1
    echo "pkg rquery ($2) rc=$?"
    set -e
    cat "${work}/$2-update.log" "${work}/$2-query.log"
}
openssl genrsa -out "${work}/untrusted.rsa" 2048 2> /dev/null
fresh_query "${work}/untrusted.rsa" untrusted
if ! grep -Eqi 'invalid signature|signature verification fail' "${work}/untrusted-update.log"; then
    echo "FAIL freebsd: pkg update gave no signature error with an untrusted key" >&2
    exit 1
fi
if grep -qx 'packages-test-1.0.1' "${work}/untrusted-query.log"; then
    echo "FAIL freebsd: a catalogue signed by an untrusted key was taken" >&2
    exit 1
fi
fresh_query "${PKG_KEY_FILE}" trusted
if grep -Eqi 'invalid signature|signature verification fail' "${work}/trusted-update.log" \
    || ! grep -qx 'packages-test-1.0.1' "${work}/trusted-query.log"; then
    echo "FAIL freebsd: a fresh database did not take the catalogue with the right key" >&2
    exit 1
fi
echo "PASS freebsd: pkg refused the catalogue with an untrusted key and took it with the right one"

echo "FREEBSD REPOSITORY TEST PASS"
