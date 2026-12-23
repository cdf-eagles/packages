# Changelog

- 2026-12-23
  - The README says that zpool-status-exporter is served for apt too, and for dnf and apt on arm64, since its release 1.5.0, and names its settings file on Debian and Ubuntu. Found internally from backlog item 845.
- 2026-12-17
  - A signed FreeBSD pkg repository for FreeBSD 15 on amd64 joins the site (`freebsd/${ABI}`, set up with `packages.conf`), so `pkg install findbig` and `pkg install zpool-status-exporter` work and `pkg upgrade` offers each new release. The `Deploy` workflow builds the catalogue in a FreeBSD 15.1 virtual machine and signs it with the apk RSA key (`APK_SIGNING_KEY`), and the lists add the `.pkg` of findbig v0.7.0 and zpool-status-exporter v1.2.1. The build refuses a package for another ABI and a second package of one name or origin, since pkg keeps one package of each origin from a repository. Found internally from backlog item 782.
  - Releases leave the site 90 days after they were published (`RETENTION_DAYS`), except the newest release of each project in each format; the FreeBSD catalogue holds only the newest `.pkg`. `Deploy` also runs weekly so expired releases go without a push, and the lists in `sources/` still record every release. Found internally from backlog item 782.
  - Continuous integration (CI) tests the retention against fixed lists in the `Lint` job, and the `Repository` job proves the FreeBSD repository end to end in a FreeBSD 15.1 virtual machine: two stand-in packages install and upgrade, and pkg refuses the catalogue under an untrusted key.
- 2026-12-06
  - Continuous integration (CI) pins the Snyk command-line tool 1.1309.1 (by version and checksum) in place of 1.1308.4, the newest releases the CI runners can install. Found internally from backlog item 637.
- 2026-12-05
  - The README's Licenses section names the repository's license and points to the license of each project whose packages it serves. Found internally from backlog item 712.
- 2026-11-23
  - Continuous integration (CI) retries each pinned tool download (`--retry 8 --retry-delay 30 --retry-max-time 300 --retry-all-errors`) for up to about five minutes, so a passing error from GitHub's release download service, such as the 504 replies of 2026-11-08, no longer fails the job before its checks run; the SHA-256 check after each download is unchanged. Found internally from backlog item 516.
- 2026-11-22
  - zpool-status-exporter joins as the second source, with its `.rpm` for x86_64 only (`sources/zpool-status-exporter.conf` and `.txt`). The build refuses an `.apk` that is not architecture-independent, and the repository test adds a stand-in `.deb` and `.rpm` built for the runner's architecture. Found internally from backlog item 632.
  - The AlmaLinux 9 repository test runs on AlmaLinux 9.7 again: Dependabot had raised its image to AlmaLinux 10.3, so AlmaLinux 9 went untested, and it now ignores major updates of that image. The README names Ubuntu 26.04, the image Dependabot raised the Ubuntu test to.
  - The repository starts as a signed apt, dnf, and apk repository served from GitHub Pages, with py-findbig as its first source. Releases are listed in `sources/`; each deploy downloads the listed files, checks them against their SHA-256 and their build provenance attestations, then builds and signs the indexes. Found internally from backlog item 580.
  - Continuous integration (CI) lints the YAML, the workflows, and the shell scripts, scans the full history for secrets with gitleaks, tests the CI tool pins with Snyk, and proves the repositories end to end: a stand-in package installs and upgrades on Debian 13, Ubuntu 24.04, AlmaLinux 9 and 10, and Alpine Linux 3.24, and apt refuses the repository under an untrusted key.
