# Airly OS
# A Fedora KDE Plasma system image, built on Universal Blue's kinoite-main.
#   podman build --build-arg VARIANT=main   -t airly-os .
#   podman build --build-arg VARIANT=nvidia --build-arg IMAGE_NAME=airly-os-nvidia -t airly-os-nvidia .

ARG FEDORA_VERSION=45
# Which edition to build: base (Airly OS) | kosmik (KosmiK Airly OS) | ultra (Airly OS Ultra);
# albye (Albye Airly OS) once it exists.
ARG EDITION=base

# Airly's own parts, compiled against the exact KDE versions in the base image.
# A plugin built for another KWin or Qt version can fail to load, so install-build-deps.sh pins them.
FROM ghcr.io/ublue-os/kinoite-main:${FEDORA_VERSION} AS components
COPY components /src
RUN --mount=type=cache,dst=/var/cache/libdnf5 \
    set -eux; \
    parts="glass corners appearance display decoration dock menubar controlcentre osd search runner gestures widgets status shell actions screensaver welcome"; \
    /src/install-build-deps.sh ${parts}; \
    for part in ${parts}; do \
        cmake -S "/src/${part}" -B "/build/${part}" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr; \
        cmake --build "/build/${part}"; \
        DESTDIR=/out cmake --install "/build/${part}"; \
    done; \
    find /out -type f

# Build context: scripts and files, kept out of the final image.
# Tools an edition needs that Fedora doesn't package, built from pinned releases (none for base).
FROM ghcr.io/ublue-os/kinoite-main:${FEDORA_VERSION} AS edition-tools
ARG EDITION
COPY build_files/editions /editions
RUN --mount=type=cache,dst=/var/cache/libdnf5 /editions/build-tools.sh "${EDITION}"

FROM scratch AS ctx
COPY build_files /
COPY system_files /system_files
COPY cosign.pub /cosign.pub
COPY --from=components /out /components
COPY --from=edition-tools /out /edition-tools

# Pre-built NVIDIA open kernel modules (used by VARIANT=nvidia only).
FROM ghcr.io/ublue-os/akmods-nvidia-open:main-${FEDORA_VERSION} AS nvidia-akmods

FROM ghcr.io/ublue-os/kinoite-main:${FEDORA_VERSION}

ARG VARIANT=main
ARG IMAGE_NAME=airly-os
ARG IMAGE_VENDOR=smaran-prakash-jani
ARG IMAGE_TAG=latest
ARG EDITION

RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,dst=/var/cache \
    --mount=type=cache,dst=/var/log \
    --mount=type=tmpfs,dst=/tmp \
    --mount=type=bind,from=nvidia-akmods,source=/rpms,target=/tmp/akmods-rpms \
    VARIANT="${VARIANT}" EDITION="${EDITION}" IMAGE_NAME="${IMAGE_NAME}" IMAGE_VENDOR="${IMAGE_VENDOR}" IMAGE_TAG="${IMAGE_TAG}" \
    /ctx/build.sh

RUN bootc container lint
