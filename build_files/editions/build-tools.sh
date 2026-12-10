#!/bin/bash
# Builds the tools an edition needs that Fedora doesn't package, from pinned upstream releases,
# into /out (build.sh copies it into the image). Runs in its own build stage on the same Fedora as
# the image, so the binaries and the Python environment match it. The base edition needs none.
set -euxo pipefail
edition="$1"
mkdir -p /out
case "${edition}" in
    kosmik | ultra) ;;
    *) exit 0 ;;
esac

dnf5 -y install --setopt=install_weak_deps=False golang cargo gcc libpcap-devel python3-devel git-core \
    openssl-devel pkgconf-pkg-config

# /root links to /var/roothome, which only exists on a booted system: give the build a home of its own
# (cargo, pip and git write there).
export HOME=/tmp/build-home CARGO_HOME=/tmp/cargo-home
mkdir -p "${HOME}" "${CARGO_HOME}"

### Recon and web tools in Go (projectdiscovery, OWASP Amass) ##################
bin=/usr/libexec/airly/security/bin
export GOPATH=/tmp/go GOCACHE=/tmp/go-cache GOFLAGS=-trimpath GOBIN="/out${bin}"
CGO_ENABLED=0 go install github.com/projectdiscovery/httpx/cmd/httpx@v1.13.1
CGO_ENABLED=0 go install github.com/projectdiscovery/katana/cmd/katana@v1.9.0
CGO_ENABLED=0 go install github.com/projectdiscovery/dnsx/cmd/dnsx@v1.3.1
CGO_ENABLED=0 go install github.com/owasp-amass/amass/v5/cmd/amass@v5.1.3
CGO_ENABLED=1 go install github.com/projectdiscovery/naabu/v2/cmd/naabu@v2.8.0   # needs libpcap

### Content discovery in Rust ##################################################
# Link Fedora's OpenSSL instead of compiling a private copy: smaller, and it gets Fedora's fixes.
OPENSSL_NO_VENDOR=1 cargo install --locked --root /tmp/cargo feroxbuster --version 2.14.0
install -Dm0755 /tmp/cargo/bin/feroxbuster "/out${bin}/feroxbuster"

### Python tools, in one environment of their own ###############################
# Built at its final path so the scripts' first lines point at the right Python.
venv=/usr/lib/airly/security-venv
python3 -m venv "${venv}"
"${venv}/bin/pip" install --no-cache-dir \
    sqlmap==1.10.12 wfuzz==3.1.0 volatility3==2.28.2 ROPgadget==7.7 mitmproxy==12.3.1 \
    dnsrecon==0.10.1 fierce==1.6.0 arjun==2.2.7 \
    "netexec @ git+https://github.com/Pennyw0rth/NetExec@v1.5.1"
mkdir -p "/out$(dirname "${venv}")"
cp -a "${venv}" "/out${venv}"
for tool in sqlmap wfuzz vol ROPgadget mitmproxy mitmweb mitmdump dnsrecon fierce arjun netexec nxc; do
    if [[ -x "${venv}/bin/${tool}" ]]; then ln -sf "${venv}/bin/${tool}" "/out${bin}/${tool}"; fi
done

ls -l "/out${bin}"
