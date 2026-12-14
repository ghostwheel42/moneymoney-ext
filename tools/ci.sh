#!/usr/bin/env bash

# shellcheck disable=2312 # masked return values of $(...) are intentional

# ci.sh is the CI entry point: installs Lua and the pinned binaries of task, stylua and
# selene, then runs `task lint test`. The CI workflow and `task ci` (local, same container
# image) both call it. The image (buildpack-deps:trixie) runs as root and provides curl
# and git; Lua comes from the Debian packages.

set -euo pipefail -o errtrace
shopt -s inherit_errexit


### INIT

# renovate: datasource=github-releases depName=go-task/task
readonly TASK_VERSION="v3.55.0"
# renovate: datasource=github-releases depName=JohnnyMorganz/StyLua
readonly STYLUA_VERSION="v2.6.0"
# renovate: datasource=github-releases depName=Kampfkarren/selene
readonly SELENE_VERSION="0.33.0"

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
readonly ROOT
readonly BIN_DIR="${HOME}/.local/bin"
export PATH="${BIN_DIR}:${PATH}"


### FUNCTIONS

# arch_name prints the machine architecture in the naming of a release: go or gnu.
arch_name() { # go|gnu
    case "$(uname -m):$1" in
        arm64:go | aarch64:go) echo arm64 ;;
        arm64:gnu | aarch64:gnu) echo aarch64 ;;
        *:go) echo amd64 ;;
        *) echo x86_64 ;;
    esac
}

# install_packages installs Lua, time zone data and unzip from the Debian packages.
install_packages() {
    apt-get update -qq
    DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends \
        lua5.4 tzdata unzip >/dev/null
}

# install_zip downloads a release zip and extracts one binary into BIN_DIR.
install_zip() { # url binary
    local tmp
    tmp="$(mktemp)"
    curl -fsSL -o "${tmp}" "$1"
    unzip -o -q "${tmp}" "$2" -d "${BIN_DIR}"
    chmod +x "${BIN_DIR}/$2"
    rm -f "${tmp}"
}

# install_task downloads the pinned task release binary into BIN_DIR.
install_task() {
    curl -fsSL "https://github.com/go-task/task/releases/download/${TASK_VERSION}/task_linux_$(arch_name go).tar.gz" |
        tar -xz -C "${BIN_DIR}" task
}

# install_selene downloads the pinned selene binary; its Linux release is x86_64 only.
install_selene() {
    if [[ "$(arch_name gnu)" != x86_64 ]]; then
        echo "selene has no Linux $(arch_name gnu) release; run the job on linux/amd64" >&2
        return 1
    fi
    install_zip "https://github.com/Kampfkarren/selene/releases/download/${SELENE_VERSION}/selene-${SELENE_VERSION}-linux.zip" selene
}


### MAIN

# CI checkouts may belong to another user than the job's
git config --global --add safe.directory "${ROOT}"
mkdir -p "${BIN_DIR}"
command -v lua5.4 >/dev/null && command -v unzip >/dev/null && [[ -d /usr/share/zoneinfo ]] ||
    install_packages
[[ "$(task --version 2>/dev/null)" == "${TASK_VERSION#v}" ]] || install_task
[[ "$(stylua --version 2>/dev/null)" == "stylua ${STYLUA_VERSION#v}" ]] ||
    install_zip "https://github.com/JohnnyMorganz/StyLua/releases/download/${STYLUA_VERSION}/stylua-linux-$(arch_name gnu).zip" stylua
[[ "$(selene --version 2>/dev/null)" == "selene ${SELENE_VERSION}" ]] || install_selene
cd "${ROOT}"
task lint test
