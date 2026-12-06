# Vanguard OS
# A Fedora KDE Plasma system image, built on Universal Blue's kinoite-main.
#   podman build --build-arg VARIANT=main   -t vanguard-os .
#   podman build --build-arg VARIANT=nvidia --build-arg IMAGE_NAME=vanguard-os-nvidia -t vanguard-os-nvidia .

ARG FEDORA_VERSION=45

# Build context: scripts and files, kept out of the final image.
FROM scratch AS ctx
COPY build_files /
COPY system_files /system_files
COPY cosign.pub /cosign.pub

# Pre-built NVIDIA open kernel modules (used by VARIANT=nvidia only).
FROM ghcr.io/ublue-os/akmods-nvidia-open:main-${FEDORA_VERSION} AS nvidia-akmods

FROM ghcr.io/ublue-os/kinoite-main:${FEDORA_VERSION}

ARG VARIANT=main
ARG IMAGE_NAME=vanguard-os
ARG IMAGE_VENDOR=smaran-prakash-jani
ARG IMAGE_TAG=latest

RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    --mount=type=bind,from=nvidia-akmods,source=/rpms,target=/tmp/akmods-rpms \
    VARIANT="${VARIANT}" IMAGE_NAME="${IMAGE_NAME}" IMAGE_VENDOR="${IMAGE_VENDOR}" IMAGE_TAG="${IMAGE_TAG}" \
    /ctx/build.sh

RUN bootc container lint
