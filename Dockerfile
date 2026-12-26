# syntax=docker/dockerfile:1.7

# ---------------------------------------------------------------------------
# Stage 1: Build pure-Blood release binary with Blood 0.0.23
# ---------------------------------------------------------------------------
FROM debian:trixie-slim AS builder

ARG BLOOD_VERSION=0.0.23
ARG TARGETARCH=amd64

RUN apt-get update && apt-get install -y --no-install-recommends \
        ca-certificates \
        clang \
        curl \
        git \
    && rm -rf /var/lib/apt/lists/*

# Install pinned Blood toolchain (SHA-256 verified)
RUN set -eu; \
    case "${TARGETARCH}" in \
        amd64) host=linux-x86_64 ;; \
        arm64) host=linux-arm64 ;; \
        *) echo "unsupported arch: ${TARGETARCH}" >&2; exit 1 ;; \
    esac; \
    archive="blood-${BLOOD_VERSION}-${host}.tar.gz"; \
    base="https://github.com/anomalyco/blood/releases/download/v${BLOOD_VERSION}"; \
    curl -fsSL "${base}/${archive}" -o "/tmp/${archive}"; \
    curl -fsSL "${base}/SHA256SUMS.txt" -o /tmp/SHA256SUMS.txt; \
    grep "  ${archive}\$" /tmp/SHA256SUMS.txt > /tmp/archive.sha256; \
    (cd /tmp && sha256sum -c archive.sha256); \
    mkdir -p /opt/blood; \
    tar -xzf "/tmp/${archive}" -C /opt/blood; \
    rm -f "/tmp/${archive}" /tmp/SHA256SUMS.txt /tmp/archive.sha256

ENV PATH="/opt/blood:${PATH}"

WORKDIR /src
COPY package.blood package.lock ./
COPY src ./src

# Fetch dependencies and build release binary using cached Blood store
RUN --mount=type=cache,target=/root/.cache/blood \
    blood pkg fetch && \
    blood build -o /out/vial

# Stage only the minimal runtime dynamic libraries required by /out/vial
RUN set -eu; \
    mkdir -p /rootfs/etc /rootfs/lib64 /rootfs/lib/x86_64-linux-gnu /rootfs/lib/aarch64-linux-gnu; \
    cp /out/vial /rootfs/vial; \
    chmod 0755 /rootfs/vial; \
    for lib in $(ldd /out/vial | awk '{for(i=1;i<=NF;i++) if($i ~ /^\//) print $i}' | sort -u); do \
        dest="/rootfs${lib}"; \
        mkdir -p "$(dirname "${dest}")"; \
        cp -L "${lib}" "${dest}"; \
    done; \
    printf 'hosts: files dns\n' > /rootfs/etc/nsswitch.conf; \
    rmdir /rootfs/lib/x86_64-linux-gnu /rootfs/lib/aarch64-linux-gnu /rootfs/lib64 2>/dev/null || true

# ---------------------------------------------------------------------------
# Stage 2: Minimal scratch runtime (~4 MB total, non-root)
# ---------------------------------------------------------------------------
FROM scratch

COPY --from=builder /rootfs /

USER 65532:65532
EXPOSE 4318
ENTRYPOINT ["/vial"]
