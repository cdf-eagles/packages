# Publishing

This repository lists package files by checksum. The files themselves stay on each project's GitHub release.

## How releases arrive

1. A project's final release opens a pull request that adds its files to `sources/<project>.txt`. A GitHub App installed only on this repository opens it.
2. Continuous integration (CI) runs, and the pull request is merged by hand.
3. The `Deploy` workflow (`.github/workflows/deploy.yaml`) runs on every push to `main`, weekly, and by hand:
   1. `scripts/fetch-release-files.sh` downloads the files within the [retention](#retention). It checks each against its Secure Hash Algorithm (SHA-256) checksum, and its build provenance attestation against the project's release workflow and release candidate tag.
   2. `scripts/build-repository.sh` builds and signs the apt, dnf, and apk repositories. The apk indexes are signed over SHA-256. Until 2027-06-30 the apt index carries a second signature, by the [old OpenPGP key](#replacing-the-openpgp-key).
   3. `scripts/build-freebsd-repository.sh` builds and signs the FreeBSD catalog in a FreeBSD 15.2 virtual machine.
   4. The site is deployed to GitHub Pages.

`Deploy` refuses to sign with a secret key that does not match its public key in `keys/`. With no files listed, it deploys nothing.

## Retention

- A release stays on the site for 90 days after its publication on GitHub (`RETENTION_DAYS` in `deploy.yaml`).
- The newest release of each project stays in each format, whatever its age.
- The FreeBSD catalog holds only the newest `.pkg` of each project, because pkg reports an error for a second version.
- The lists in `sources/` keep every release.

## Replacing the OpenPGP key

`build-repository.sh` signs with `SIGNING_FPR`, and with `OLD_SIGNING_FPR` too while a replaced key is still trusted by clients.

| Client | During the overlap | Why |
|---|---|---|
| apt | The index carries both signatures | apt refuses an index that no trusted key signed, and never fetches a key by itself |
| dnf | The index carries only the new key's signature | dnf on Red Hat Enterprise Linux (RHEL) 10 and Fedora refuses two, but it fetches the key file again and asks to import the new key |

The published `packages-signing.asc` lists the new key first, because dnf on Fedora fails to import it from behind a key that it already has. The old public key stays in that file until the old key's last `.rpm` has left the site.

## Site layout

| Repository | Path | Accepts |
|---|---|---|
| apt | Suite `stable`, component `main` | `amd64`, `arm64`, and `all` |
| dnf | `rpm/` | Any architecture |
| apk | `alpine/`, with indexes for `x86_64` and `aarch64` | Architecture-independent (`noarch`) files only |
| FreeBSD pkg | `freebsd/FreeBSD:15:amd64/`, which `packages.conf` reaches as `freebsd/${ABI}` | Files built for `FreeBSD:15:amd64` or `FreeBSD:15:*` only |

The apk and FreeBSD builds refuse any other file; apt never lists one. Each `.apk` is served as `<name>-<version>.apk` from the architecture's directory for apk-tools 2 and from `noarch/` for apk-tools 3.

## Adding a project

1. Create `sources/<project>.conf`:

   ```ini
   repository=<owner>/<repository>
   signer_workflow=.github/workflows/<release workflow>.yaml
   ```

2. Create `sources/<project>.txt` with one line per file: `<tag> <release candidate tag> <file> <sha256>`.
3. Make the project's release workflow sign its `.rpm` files with the OpenPGP key, and any `.apk` with a Rivest-Shamir-Adleman (RSA) key. A `.pkg` needs no signature.
4. For a new apk key, commit the public key under `keys/`, have the build copy it to the site, and add a line to the README's Alpine Linux instructions.
