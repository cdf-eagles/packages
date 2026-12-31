#!/bin/sh
#
# Prove the repositories end to end: build two versions of two stand-in
# packages with throwaway keys, one architecture-independent and one built
# for the host's architecture (.deb and .rpm only), serve the repositories
# over HTTP, install the first version on each distribution with its
# package manager, publish the second, and check that the package manager
# upgrades to it. The first version is signed with an Ed25519 key and the
# second with the RSA key that replaces it, so each upgrade also crosses the
# key change with a client that trusts only the old key. Check that apt also
# accepts the new key alone, that the apt index carries both signatures and
# the dnf index one, and that each apk index is signed over SHA-256 only.
# Finally check that the build refuses an .apk built for one architecture
# and that apt refuses the repository when it trusts a different key.
#
# Usage: test-repository.sh
#
# Run from the repository root with nfpm, gpg, openssl, python3,
# apt-ftparchive, createrepo_c, and docker on PATH.
#
# Environment (optional, for networks that need them):
#   DOCKER_RUN_ARGS    extra arguments for docker run
#   TEST_SETUP_SCRIPT  shell script run as root in each container before the
#                      test, given the distribution name as its argument

set -eu

port=8099
url="http://127.0.0.1:${port}"
distributions="debian ubuntu almalinux9 almalinux10 alpine"

work=$(mktemp -d)
server=
cleanup() {
    for d in ${distributions}; do
        docker rm -f "packages-test-${d}" > /dev/null 2>&1 || true
    done
    if [ -n "${server}" ]; then
        kill "${server}" 2> /dev/null || true
    fi
    rm -rf "${work}"
}
trap cleanup EXIT

# Throwaway keys of the same kinds the deploy uses: OpenPGP RSA 4096 for apt
# and dnf, the OpenPGP Ed25519 key it replaces, and RSA for apk.
GNUPGHOME="${work}/gnupg"
export GNUPGHOME
mkdir -m 0700 "${GNUPGHOME}"
# make_key NAME ALGORITHM: print the new key's fingerprint and write its
# secret half to NAME.asc.
make_key() {
    gpg --quiet --batch --passphrase '' --quick-generate-key \
        "$1 <noreply@github.com>" "$2" sign 1d
    gpg --quiet --batch --armor --export-secret-keys "$1" > "${work}/$1.asc"
    gpg --list-keys --with-colons "$1" | awk -F: '/^fpr/ { print $10; exit }'
}
old_fpr=$(make_key old-test-key ed25519)
new_fpr=$(make_key new-test-key rsa4096)
openssl genrsa -out "${work}/packages-test.rsa" 2048 2> /dev/null
APK_KEY_FILE="${work}/packages-test.rsa"
SITE_URL=${url}
export APK_KEY_FILE SITE_URL

case $(uname -m) in
    x86_64 | amd64) native_arch=amd64 ;;
    aarch64 | arm64) native_arch=arm64 ;;
    *)
        echo "unsupported host architecture $(uname -m)" >&2
        exit 70
        ;;
esac

# build_packages VERSION KEY: KEY names the key that signs the .rpm files.
build_packages() {
    version=$1
    rpm_key="${work}/$2.asc"
    stage="${work}/stage-${version}"
    mkdir -p "${stage}" "${work}/in"
    printf '#!/usr/bin/env python3\nprint("packages-test v%s")\n' "${version}" > "${stage}/packages-test"
    cat > "${stage}/nfpm.yaml" <<NFPM
name: packages-test
arch: all
platform: linux
version: ${version}
maintainer: noreply@github.com
description: Stand-in package for the repository tests
license: BSD-3-Clause
depends:
  - python3
contents:
  - src: ${stage}/packages-test
    dst: /usr/bin/packages-test
    file_info:
      mode: 0755
rpm:
  signature:
    key_file: ${rpm_key}
apk:
  signature:
    key_file: ${APK_KEY_FILE}
    key_name: packages-test
NFPM
    for packager in deb rpm apk; do
        nfpm package --packager "${packager}" --config "${stage}/nfpm.yaml" \
            --target "${work}/in/" > /dev/null
    done

    printf '#!/bin/sh\necho "packages-test-native v%s"\n' "${version}" > "${stage}/packages-test-native"
    cat > "${stage}/nfpm-native.yaml" <<NFPM
name: packages-test-native
arch: ${native_arch}
platform: linux
version: ${version}
maintainer: noreply@github.com
description: Architecture-specific stand-in package for the repository tests
license: BSD-3-Clause
contents:
  - src: ${stage}/packages-test-native
    dst: /usr/bin/packages-test-native
    file_info:
      mode: 0755
rpm:
  signature:
    key_file: ${rpm_key}
NFPM
    for packager in deb rpm; do
        nfpm package --packager "${packager}" --config "${stage}/nfpm-native.yaml" \
            --target "${work}/in/" > /dev/null
    done
}

as_root() {
    # shellcheck disable=SC2086
    docker exec --user 0 "packages-test-$1" sh -euxc "$2"
}

# check_version DISTRIBUTION VERSION [COMMAND]
check_version() {
    command=${3:-packages-test}
    got=$(docker exec --user nobody "packages-test-$1" "${command}")
    if [ "${got}" != "${command} v$2" ]; then
        echo "FAIL $1: ${command} printed '${got}', not v$2" >&2
        exit 1
    fi
    echo "PASS $1: ${command} v$2"
}

# check_versions DISTRIBUTION VERSION: Alpine has no native stand-in.
check_versions() {
    check_version "$1" "$2"
    case $1 in
        alpine) ;;
        *) check_version "$1" "$2" packages-test-native ;;
    esac
}

build_packages 1.0.0 old-test-key
SIGNING_FPR=${old_fpr}
export SIGNING_FPR
sh scripts/build-repository.sh "${work}/in" "${work}/site"

# apk names a SHA-256 signature .SIGN.RSA256.<key> and a SHA-1 one
# .SIGN.RSA.<key>.
echo "== build: sign the apk indexes over SHA-256"
for arch in x86_64 aarch64; do
    signatures=$(tar --ignore-zeros -tzf "${work}/site/alpine/${arch}/APKINDEX.tar.gz" \
        | grep '^\.SIGN\.' || true)
    if [ "${signatures}" != .SIGN.RSA256.packages-test.rsa.pub ]; then
        echo "FAIL build: the ${arch} apk index holds the signatures '${signatures}'" >&2
        exit 1
    fi
    echo "PASS build: the ${arch} apk index is signed over SHA-256"
done

python3 -m http.server "${port}" --bind 127.0.0.1 --directory "${work}/site" \
    > "${work}/http.log" 2>&1 &
server=$!
sleep 1

for d in ${distributions}; do
    echo "== ${d}: install 1.0.0"
    docker build --quiet --tag "packages-test-${d}" "test/images/${d}" > /dev/null
    # shellcheck disable=SC2086
    docker run --detach --network host ${DOCKER_RUN_ARGS:-} \
        --name "packages-test-${d}" "packages-test-${d}" sleep 3600 > /dev/null
    for f in packages-signing.asc packages.sources packages.repo packages-test.rsa.pub; do
        docker cp "${work}/site/${f}" "packages-test-${d}:/tmp/${f}"
    done
    if [ -n "${TEST_SETUP_SCRIPT:-}" ]; then
        docker cp "${TEST_SETUP_SCRIPT}" "packages-test-${d}:/tmp/setup.sh"
        as_root "${d}" "sh /tmp/setup.sh ${d}"
    fi
    case ${d} in
        debian | ubuntu)
            as_root "${d}" 'mkdir -p /etc/apt/keyrings
                cp /tmp/packages-signing.asc /etc/apt/keyrings/
                cp /tmp/packages.sources /etc/apt/sources.list.d/
                apt-get update
                apt-get install -y --no-install-recommends packages-test packages-test-native'
            ;;
        almalinux*)
            as_root "${d}" 'cp /tmp/packages.repo /etc/yum.repos.d/
                dnf install -y packages-test packages-test-native'
            ;;
        alpine)
            as_root "${d}" "cp /tmp/packages-test.rsa.pub /etc/apk/keys/
                echo '${url}/alpine' >> /etc/apk/repositories
                apk update
                apk add packages-test"
            ;;
        *) exit 70 ;;
    esac
    check_versions "${d}" 1.0.0
done

build_packages 1.0.1 new-test-key
SIGNING_FPR=${new_fpr}
OLD_SIGNING_FPR=${old_fpr}
export OLD_SIGNING_FPR
sh scripts/build-repository.sh "${work}/in" "${work}/site"

# check_signers FINGERPRINTS SIGNATURE [SIGNED-FILE]: the signature file holds
# one good signature of each key, in any order, and no other.
check_signers() {
    want=$(printf '%s\n' "$1" | xargs -n 1 | sort | xargs)
    shift
    name=${1#"${work}/site/"}
    signers=$(gpg --batch --status-fd 1 --verify "$@" 2> /dev/null \
        | awk '$2 == "VALIDSIG" { print $3 }' | sort | xargs)
    if [ "${signers}" != "${want}" ]; then
        echo "FAIL build: ${name} is signed by '${signers}', not '${want}'" >&2
        exit 1
    fi
    echo "PASS build: ${name} is signed by ${want}"
}

echo "== build: sign with both keys for apt and with the new key for dnf"
apt_dir="${work}/site/deb/dists/stable"
dnf_dir="${work}/site/rpm/repodata"
check_signers "${old_fpr} ${new_fpr}" "${apt_dir}/InRelease"
check_signers "${old_fpr} ${new_fpr}" "${apt_dir}/Release.gpg" "${apt_dir}/Release"
check_signers "${new_fpr}" "${dnf_dir}/repomd.xml.asc" "${dnf_dir}/repomd.xml"

for d in ${distributions}; do
    echo "== ${d}: upgrade to 1.0.1"
    case ${d} in
        debian | ubuntu)
            as_root "${d}" 'apt-get update && apt-get upgrade -y' ;;
        almalinux*)
            as_root "${d}" 'dnf upgrade -y --refresh' ;;
        alpine)
            as_root "${d}" 'apk update && apk upgrade' ;;
        *) exit 70 ;;
    esac
    check_versions "${d}" 1.0.1
done

echo "== build: refuse an .apk built for one architecture"
mkdir -p "${work}/apk-arch/in"
sed 's/^arch: .*/arch: amd64/' "${work}/stage-1.0.1/nfpm.yaml" > "${work}/apk-arch/nfpm.yaml"
nfpm package --packager apk --config "${work}/apk-arch/nfpm.yaml" \
    --target "${work}/apk-arch/in/" > /dev/null
if sh scripts/build-repository.sh "${work}/apk-arch/in" "${work}/apk-arch/site" > "${work}/apk-arch.log" 2>&1; then
    echo "FAIL build: an .apk built for x86_64 was accepted" >&2
    exit 1
fi
if ! grep -q "only noarch .apk files are supported" "${work}/apk-arch.log"; then
    cat "${work}/apk-arch.log" >&2
    echo "FAIL build: the build failed for a reason other than the .apk architecture" >&2
    exit 1
fi
echo "PASS build: refused an .apk built for x86_64"

echo "== debian: accept the repository with the new key alone"
gpg --batch --armor --export "${new_fpr}" > "${work}/new.asc"
docker cp "${work}/new.asc" packages-test-debian:/etc/apt/keyrings/packages-signing.asc
as_root debian 'rm -rf /var/lib/apt/lists/* && apt-get update -o APT::Update::Error-Mode=any'
echo "PASS debian: apt accepted the repository with the new key alone"

echo "== debian: refuse a repository signed by an untrusted key"
gpg --quiet --batch --passphrase '' --quick-generate-key \
    "untrusted key <noreply@github.com>" ed25519 sign 1d
gpg --batch --armor --export "untrusted key" > "${work}/untrusted.asc"
docker cp "${work}/untrusted.asc" packages-test-debian:/etc/apt/keyrings/packages-signing.asc
if as_root debian 'apt-get update -o APT::Update::Error-Mode=any' > "${work}/untrusted.log" 2>&1; then
    echo "FAIL debian: apt accepted the repository with an untrusted key" >&2
    exit 1
fi
if ! grep -q "^[EW]:.*127\.0\.0\.1:${port}/deb" "${work}/untrusted.log"; then
    cat "${work}/untrusted.log" >&2
    echo "FAIL debian: apt failed for a reason other than the signature" >&2
    exit 1
fi
echo "PASS debian: apt refused the repository with an untrusted key"

echo "REPOSITORY TEST PASS"
