# Contributing

Pull requests are squash merged into `main`, which accepts only signed commits. Name branches `<type>/<short-description>`, with type `feat`, `fix`, `chore`, `docs`, or `ci`.

## Checks

```sh
export PIP_UPLOADED_PRIOR_TO=P7D
python3 -m venv .venv
.venv/bin/pip install -r ci/requirements.txt
export PATH="$PWD/.venv/bin:$PATH"
pre-commit install
pre-commit run --all-files
yamllint --strict .
```

## Tests

Run each from the repository root with `sh`. The script headers list what they prove.

| Script | Needs |
|---|---|
| `scripts/test-select-release-files.sh` | `sh` and `awk` |
| `scripts/test-repository.sh` | Linux with Docker, nFPM, GnuPG, OpenSSL, Python 3, `apt-ftparchive`, and `createrepo_c` |
| `scripts/test-freebsd-repository.sh` | Root on a **throwaway** FreeBSD 15 amd64 host, because it installs packages |

Behind a proxy, `test-repository.sh` reads `DOCKER_RUN_ARGS` (extra `docker run` arguments) and `TEST_SETUP_SCRIPT` (a script run as root in each container before the test).

## Continuous integration

The continuous integration (CI) workflow, `.github/workflows/ci.yaml`, runs on pull requests to `main`, pushes to `main`, weekly, and by hand. Lint, Secret scan, Repository, and Security scan must pass before a merge.

| Job | Does |
|---|---|
| Lint | yamllint, the pre-commit hooks, and `test-select-release-files.sh` |
| Secret scan | gitleaks over the full history |
| Repository | `test-repository.sh` on Debian 13, Ubuntu 26.04, AlmaLinux 9 and 10, and Alpine Linux 3.24, then `test-freebsd-repository.sh` on FreeBSD 15.2: installs, upgrades across a change of the OpenPGP key, and refuses wrong architectures and untrusted keys |
| Security scan | Scans the source code, the dependencies, and any Dockerfiles with open-source scanners. [Security scan](https://github.com/cdf-eagles/.github/blob/main/docs/security-scan.md) says what fails and how to accept a finding |
| Snyk | Weekly and by hand; fails on a high or critical issue in `ci/requirements.txt`, a scan error, or a missing `SNYK_TOKEN` |
| Weekly report | Weekly; opens an issue when the security scan or Snyk fails |
| Tool drift | Weekly; opens an issue when gitleaks, nFPM, Python, or the Snyk command-line tool is behind its latest release |

[Publishing](docs/publishing.md#how-releases-arrive) describes the `Deploy` workflow.

### Tool versions

| Tools | Pinned in | Updated by |
|---|---|---|
| Python tools | `ci/requirements.txt` | Dependabot |
| Pre-commit hooks | `.pre-commit-config.yaml` | Dependabot |
| Actions | `.github/workflows/` | Dependabot |
| Container images | `images/` and `test/images/` | Dependabot |
| gitleaks, nFPM, the Snyk command-line tool, and Python | `.github/workflows/ci.yaml`, all but Python with a checksum | Hand |
| FreeBSD | `release:` in `ci.yaml` and `deploy.yaml` | Hand |

### Package cooldown

CI installs no Python package released less than seven days ago
(`PIP_UPLOADED_PRIOR_TO` in `ci.yaml`), and Dependabot's version updates wait the
same seven days.

Its security updates do not wait, so CI fails on one for a Python package until
the release is seven days old. To merge it sooner, push a commit to its branch
that sets `PIP_UPLOADED_PRIOR_TO` to `P0D` in `ci.yaml`, and restore `P7D` once
the release is seven days old.

### Secrets

| Secret | Holds |
|---|---|
| `SNYK_TOKEN` | The Snyk token |
| `PACKAGES_SIGNING_KEY` | The OpenPGP key that matches `keys/packages-signing.asc` |
| `PACKAGES_OLD_SIGNING_KEY` | The OpenPGP key that it replaces, which matches `keys/packages-signing-old.asc`; needed until 2027-06-30 |
| `APK_SIGNING_KEY` | The Rivest-Shamir-Adleman (RSA) key that matches `keys/py-findbig.rsa.pub`; signs the apk indexes and the FreeBSD catalog |
