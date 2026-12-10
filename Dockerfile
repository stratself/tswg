# Copied and modified from
# https://github.com/erisa/ts-derp-docker
# Thank you!

# Global arguments
ARG ALPINE_VERSION=3.25 DNSPROXY_VERSION=v0.87.1

## Build container
FROM --platform=${BUILDPLATFORM} alpine:${ALPINE_VERSION} AS builder

### Build argument(s)
ARG TARGETOS TARGETARCH
ARG TAILSCALE_VERSION=v1.106.4
ARG DNSPROXY_VERSION=v0.87.1

WORKDIR /build
WORKDIR /build/tailscale

### Prepare build: install dependencies
RUN apk -U add --no-cache git bash curl && \
    git clone --depth=1 --branch ${TAILSCALE_VERSION} https://github.com/tailscale/tailscale . && \
    mkdir binout

### Build containerboot, tailscale cli, and tailscaled
RUN GOOS=${TARGETOS} GOARCH=${TARGETARCH} ./tool/go build \
    -o ./binout -trimpath -ldflags "-w -s" \
    . ./cmd/tailscale ./cmd/tailscaled ./cmd/containerboot 

WORKDIR /build/dnsproxy
### Prepare dnsproxy build: clone repo
RUN git clone --depth=1 --branch ${DNSPROXY_VERSION} https://github.com/AdguardTeam/dnsproxy . && \
    mkdir binout

### Build dnsproxy using tailscale's go library
RUN GOOS=${TARGETOS} GOARCH=${TARGETARCH} /build/tailscale/tool/go build \
    -o ./binout -trimpath -ldflags "-w -s" .

## Runtime container
FROM alpine:${ALPINE_VERSION}

### Runtime dependancies
RUN apk add --no-cache wireguard-tools nftables dante-server

### Copy files
COPY --from=builder /build/tailscale/binout/* /usr/local/bin/
COPY --from=builder /build/dnsproxy/binout/* /usr/local/bin/
COPY --chmod=755 ./wg-quick /usr/bin/wg-quick
COPY --chmod=755 init.sh /init.sh
COPY sockd.conf /etc/sockd.conf

### Define default env vars and entrypoint
ENV TS_USERSPACE=false TS_DEBUG_FIREWALL_MODE=nftables
ENTRYPOINT ["/init.sh"]

### Add labels
LABEL org.opencontainers.image.title="tswg"
LABEL org.opencontainers.image.description="Tailscale + WireGuard exit node"
LABEL org.opencontainers.image.authors="https://github.com/stratself"
LABEL org.opencontainers.image.source="https://github.com/stratself/tswg"
