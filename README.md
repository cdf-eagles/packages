[![CI](https://github.com/cdf-eagles/packages/actions/workflows/ci.yaml/badge.svg)](https://github.com/cdf-eagles/packages/actions/workflows/ci.yaml)
[![Deploy](https://github.com/cdf-eagles/packages/actions/workflows/deploy.yaml/badge.svg)](https://github.com/cdf-eagles/packages/actions/workflows/deploy.yaml)

# packages

Signed apt, dnf, apk, and FreeBSD pkg repositories for this account's tools, served from GitHub Pages at <https://cdf-eagles.github.io/packages/>. Once a repository is added, the system's package manager installs the tools and offers each new release as an upgrade.

| Package | Installs | Source |
|---|---|---|
| `findbig` | the command `findbig`, which lists the largest files and directories under a directory, and its manual page (`man findbig`) | [py-findbig](https://github.com/cdf-eagles/py-findbig) |
| `zpool-status-exporter` | the Prometheus exporter for ZFS `zpool-status-exporter`, its systemd units, its settings file (`/etc/default/zpool-status-exporter` on Debian and Ubuntu, `/etc/sysconfig/zpool-status-exporter` with dnf), and its manual page (`man 8 zpool-status-exporter`); served for apt and dnf on x86_64 and arm64 and for FreeBSD 15 on amd64, not for Alpine Linux | [zpool-status-exporter](https://github.com/cdf-eagles/zpool-status-exporter) |

## Installation

The commands below install findbig; install any other package in the table the same way, by its name.

### Debian and Ubuntu

```sh
sudo install -d -m 0755 /etc/apt/keyrings
sudo curl -fsSLo /etc/apt/keyrings/packages-signing.asc https://cdf-eagles.github.io/packages/packages-signing.asc
sudo curl -fsSLo /etc/apt/sources.list.d/packages.sources https://cdf-eagles.github.io/packages/packages.sources
sudo apt update
sudo apt install findbig
```

### Red Hat Enterprise Linux (RHEL), Rocky Linux, AlmaLinux, and Fedora

```sh
sudo curl -fsSLo /etc/yum.repos.d/packages.repo https://cdf-eagles.github.io/packages/packages.repo
sudo dnf install findbig
```

dnf asks once to import the signing key; check its fingerprint against the one below before accepting.

### Alpine Linux

```sh
sudo wget -qO /etc/apk/keys/py-findbig.rsa.pub https://cdf-eagles.github.io/packages/py-findbig.rsa.pub
echo https://cdf-eagles.github.io/packages/alpine | sudo tee -a /etc/apk/repositories
sudo apk update
sudo apk add findbig
```

### FreeBSD 15 (amd64)

```sh
sudo mkdir -p /usr/local/etc/ssl/pkg /usr/local/etc/pkg/repos
sudo fetch -o /usr/local/etc/ssl/pkg/py-findbig.rsa.pub https://cdf-eagles.github.io/packages/py-findbig.rsa.pub
sudo fetch -o /usr/local/etc/pkg/repos/packages.conf https://cdf-eagles.github.io/packages/packages.conf
sudo pkg update
sudo pkg install findbig
```

`packages.conf` adds a repository named `packages` beside FreeBSD's own, which still provides the dependencies, such as `python3` for findbig.

`apt upgrade`, `dnf upgrade`, `apk upgrade`, and `pkg upgrade` then install new releases.

## Keys

| Key | Signs | Identity |
|---|---|---|
| `packages-signing.asc` (OpenPGP, Ed25519) | the apt `InRelease` and `Release.gpg`, the dnf `repomd.xml`, and every `.rpm` | fingerprint `CFB4 69E9 9EB8 7CAA 961E  BF13 9241 DF59 F784 6543`, expires 2028-11-21 |
| `py-findbig.rsa.pub` (RSA 4096) | each `APKINDEX.tar.gz`, every `.apk`, and the FreeBSD catalogue | the key py-findbig publishes with each release |

Both public keys are committed under `keys/`. The deploy refuses to sign with a secret key that does not match them. apt checks only the signed `InRelease`, so the `.deb` files themselves are not signed.

## How releases arrive

1. A project's final release opens a pull request here that adds one line per package file to `sources/<project>.txt`: the release tag, the release candidate tag its files were built under, the file name, and the file's SHA-256. The pull request comes from a GitHub App installed only on this repository.
2. CI runs on the pull request, and it is merged by hand.
3. The `Deploy` workflow runs on every push to `main` and weekly. It chooses the files to serve by the retention below (`scripts/select-release-files.sh`), downloads each from its project's GitHub release, checks it against its SHA-256, and verifies its build provenance attestation against the project's release workflow and release candidate tag (`scripts/fetch-release-files.sh`). It then builds the apt suite, the dnf repository, and the apk indexes and signs them (`scripts/build-repository.sh`), builds and signs the FreeBSD catalogue in a FreeBSD 15.1 virtual machine (`scripts/build-freebsd-repository.sh`), and deploys the site to GitHub Pages. With no files listed it builds nothing and deploys nothing.

No package file is stored in this repository; the GitHub releases remain the source of every file.

### Retention

A release stays on the site for 90 days after it was published on GitHub (`RETENTION_DAYS` in `deploy.yaml`); the newest release of each project is kept in each format whatever its age. The FreeBSD catalogue holds only the newest `.pkg` of each project, because pkg keeps one version of a package from a repository and reports an error for a second. The weekly deploy removes releases that pass the retention even when nothing is pushed. The lists in `sources/` keep every release, and every file stays on its project's GitHub release.

The site holds one apt suite, `stable`, with one component, `main`; a dnf repository under `rpm/`; apk indexes for `x86_64` and `aarch64` under `alpine/`; and one FreeBSD pkg repository under `freebsd/FreeBSD:15:amd64/`, which `packages.conf` reaches as `freebsd/${ABI}`. apk-tools 2 downloads packages from the architecture's directory and apk-tools 3 from `noarch/`, so both hold a copy of each `.apk`, named `<name>-<version>.apk` as apk expects. The dnf repository and the apt suite hold every architecture's packages, and the package manager installs those that match the host; an `.apk` must be architecture-independent (`noarch`), and a `.pkg` built for `FreeBSD:15:amd64` or for every FreeBSD 15 architecture (`FreeBSD:15:*`); the builds refuse any other.

### Adding a project

* `sources/<project>.conf` names the project's repository (`repository=`) and the release workflow that attests its files (`signer_workflow=`).
* `sources/<project>.txt` lists its files as above.
* The project's release workflow signs its `.rpm` with the OpenPGP key and any `.apk` with an RSA key whose public key is committed under `keys/` and copied to the site; a second apk key also needs a line in the Alpine instructions. A `.pkg` is not signed itself: the catalogue that lists it is.

## Continuous integration

`.github/workflows/ci.yaml` runs on every pull request to `main`, every push of `main`, weekly, and by hand. `main` requires the `Lint`, `Secret scan`, `Repository`, and `Snyk` checks.

| Job | Runner | Does |
|---|---|---|
| `Lint` | Ubuntu 24.04 | `yamllint --strict`, then the pre-commit hooks: workflow and Dependabot schema checks, actionlint, shellcheck over the scripts, whitespace and private-key checks, and ripsecrets; then `scripts/test-select-release-files.sh`, which checks the retention against fixed lists |
| `Secret scan` | Ubuntu 24.04 | gitleaks over the full history of an unshallow clone |
| `Repository` | Ubuntu 24.04 | `scripts/test-repository.sh`: builds two versions of two stand-in packages with nFPM and throwaway keys, one architecture-independent and one `.deb` and `.rpm` pair built for the runner's architecture, serves the repositories over HTTP, installs the first version and upgrades to the second on Debian 13, Ubuntu 26.04, AlmaLinux 9 and 10, and Alpine Linux 3.24 (the architecture-independent one only), then checks that the build refuses an `.apk` built for one architecture and that apt refuses the suite when it trusts a different key; then `scripts/test-freebsd-repository.sh` in a FreeBSD 15.1 virtual machine does the same with pkg for two stand-in `.pkg` packages, checks that the build refuses a package built for another ABI and a second package of one name or origin, and checks that pkg refuses the catalogue when it trusts a different key |
| `Snyk` | Ubuntu 24.04 | installs the Python tools pinned in `ci/requirements.txt` and tests them with the Snyk command-line interface (CLI); fails on any high or critical dependency issue, a scan error, or a missing `SNYK_TOKEN` secret |
| `Tool drift` | Ubuntu 24.04 | weekly only: opens an issue when a pinned tool that Dependabot cannot update falls behind |

`.github/workflows/deploy.yaml` holds the `Deploy` workflow described above. It reads the `PACKAGES_SIGNING_KEY` (OpenPGP) and `APK_SIGNING_KEY` (RSA) secrets; the RSA key also signs the FreeBSD catalogue, and is copied into the virtual machine's workspace only while the catalogue is built. Only its `deploy` job can write to GitHub Pages.

## Contributing

* Work reaches `main` only through squash-merged pull requests from branches named `<type>/<short-description>`, with type one of `feat`, `fix`, `chore`, `docs`, or `ci`.
* Set up the checks:
  * `python3 -m venv .venv`
  * `.venv/bin/pip install -r ci/requirements.txt`
  * `PATH="$PWD/.venv/bin:$PATH" pre-commit install`
  * `PATH="$PWD/.venv/bin:$PATH" pre-commit run --all-files` and `PATH="$PWD/.venv/bin:$PATH" yamllint --strict .`
  * The `pre-push` hook runs gitleaks over the commits being pushed, so install it (`brew install gitleaks`).
* `scripts/test-repository.sh` runs on Linux with Docker, nFPM, GnuPG, `apt-ftparchive`, and `createrepo_c`. Behind a proxy, `DOCKER_RUN_ARGS` adds `docker run` arguments and `TEST_SETUP_SCRIPT` names a script run as root in each container before the test. `scripts/test-freebsd-repository.sh` runs as root on a throwaway FreeBSD 15 amd64 host, since it installs packages, and `scripts/test-select-release-files.sh` runs anywhere with `sh` and `awk`.

## Licenses

The files in this repository are under the [BSD 3-Clause license](LICENSE).

The packages the repository serves are built by their own projects and keep their own licenses, each described in that project's README: [py-findbig](https://github.com/cdf-eagles/py-findbig#licenses) (BSD 3-Clause) and [zpool-status-exporter](https://github.com/cdf-eagles/zpool-status-exporter#licenses) (BSD 3-Clause, with statically linked Go modules under Apache 2.0, MIT, and BSD 3-Clause). The image in `images/alpine-index/` is a build tool only and is not published.
