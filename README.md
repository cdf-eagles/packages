# packages

[![CI](https://github.com/cdf-eagles/packages/actions/workflows/ci.yaml/badge.svg)](https://github.com/cdf-eagles/packages/actions/workflows/ci.yaml)
[![Deploy](https://github.com/cdf-eagles/packages/actions/workflows/deploy.yaml/badge.svg)](https://github.com/cdf-eagles/packages/actions/workflows/deploy.yaml)
[![License](https://img.shields.io/github/license/cdf-eagles/packages)](LICENSE)

Signed apt, dnf, apk, and FreeBSD pkg repositories for this account's tools, served from <https://cdf-eagles.github.io/packages/>.

| Package | Installs | For |
|---|---|---|
| [`findbig`](https://github.com/cdf-eagles/py-findbig) | A command that lists the largest files and directories under a directory | Every system below |
| [`zpool-status-exporter`](https://github.com/cdf-eagles/zpool-status-exporter) | A Prometheus exporter for ZFS. Its settings file is `/etc/default/zpool-status-exporter` with apt and `/etc/sysconfig/zpool-status-exporter` with dnf | apt and dnf on x86_64 and arm64, and FreeBSD 15 on amd64; not Alpine Linux |

## Documentation

- [Publishing](docs/publishing.md): how releases arrive, how long they stay, the site's layout, and adding a project
- [Contributing](CONTRIBUTING.md) and [changelog](CHANGELOG.md)

## Installation

The commands install findbig. For another package, change the name in the last one. `apt upgrade`, `dnf upgrade`, `apk upgrade`, and `pkg upgrade` then install new releases.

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

dnf asks to import the signing keys. Compare each fingerprint with the [published ones](#keys) before accepting.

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

FreeBSD's own repository stays enabled and provides the dependencies.

## Keys

| Key | Signs | Identity |
|---|---|---|
| `packages-signing.asc` (OpenPGP, Rivest-Shamir-Adleman (RSA), 4096 bits) | The apt and dnf repositories, and every new `.rpm` | Fingerprint `9A4F E0F3 A2CE 90CC 49D9  0F58 572D ECC9 064F 2974`, expires 2032-12-31 |
| `packages-signing-old.asc` (OpenPGP, Ed25519) | The apt repository until 2027-06-30, and each `.rpm` released before the change | Fingerprint `CFB4 69E9 9EB8 7CAA 961E  BF13 9241 DF59 F784 6543`, expires 2028-11-21 |
| `py-findbig.rsa.pub` (RSA, 4096 bits) | The apk indexes, every `.apk`, and the FreeBSD catalog | The key py-findbig publishes with each release |

The public keys are in [`keys/`](keys), and the site's `packages-signing.asc` holds both OpenPGP keys. The `.deb` and `.pkg` files are not signed themselves; the signed index or catalog that lists them is.

### Hosts set up before the RSA key

- **Debian and Ubuntu:** fetch the key file again before 2027-06-30. After that, apt refuses the repository.

  ```sh
  sudo curl -fsSLo /etc/apt/keyrings/packages-signing.asc https://cdf-eagles.github.io/packages/packages-signing.asc
  ```

- **dnf:** the next upgrade asks to import the RSA key. An unattended upgrade gets nothing from this repository until the key is accepted.

## Licenses

The files in this repository are under the [BSD 3-Clause license](LICENSE).

The served packages keep their own licenses:

- [py-findbig](https://github.com/cdf-eagles/py-findbig#licenses): BSD 3-Clause
- [zpool-status-exporter](https://github.com/cdf-eagles/zpool-status-exporter#licenses): BSD 3-Clause, with statically linked Go modules under Apache 2.0, MIT, and BSD 3-Clause

The image in `images/alpine-index/` is a build tool and is not published.
