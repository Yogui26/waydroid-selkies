# syntax=docker/dockerfile:1
#
# Waydroid (Android in LXC) streamed to the browser through Selkies.
# Base: https://github.com/linuxserver/docker-baseimage-selkies (Wayland / labwc mode)

# Pinned to the last base known to work with Waydroid (labwc session).
# Newer bases (2026-12-04+) replace labwc with the built-in selkies WM: not validated yet.
# Update: replace the digest after testing a newer debiantrixie build.
ARG BASE_IMAGE=ghcr.io/linuxserver/baseimage-selkies:debiantrixie@sha256:fd79232cd3b1ce0810ab84494fc0cc79e297981fd42101d74aab673f969574cb
FROM ${BASE_IMAGE}

# Codename of the repo.waydro.id package set matching the base image
ARG WAYDROID_DISTRO=trixie
# casualsnek/waydroid_script (ARM translation: libhoudini / libndk), pinned
ARG WAYDROID_SCRIPT_COMMIT=4a50dabd97fcb632a608b1421105258862a5b994

LABEL org.opencontainers.image.title="waydroid-selkies" \
      org.opencontainers.image.description="Waydroid in the browser via linuxserver baseimage-selkies (Wayland mode)"

ENV TITLE=Waydroid \
    PIXELFLUX_WAYLAND=true \
    START_DOCKER=false \
    WAYDROID_SYSTEM_TYPE=VANILLA \
    WAYDROID_FORCE_SOFTWARE_RENDERING=false \
    WAYDROID_ARM_TRANSLATION=none

RUN \
  echo "**** add waydroid repo ****" && \
  apt-get update && \
  DEBIAN_FRONTEND=noninteractive apt-get install --no-install-recommends -y \
    ca-certificates \
    curl \
    git \
    python3-venv && \
  curl -fsSL --proto '=https' --tlsv1.2 \
    https://repo.waydro.id/waydroid.gpg \
    -o /usr/share/keyrings/waydroid.gpg && \
  echo "deb [signed-by=/usr/share/keyrings/waydroid.gpg] https://repo.waydro.id/ ${WAYDROID_DISTRO} main" \
    > /etc/apt/sources.list.d/waydroid.list && \
  echo "**** install waydroid + runtime deps ****" && \
  apt-get update && \
  DEBIAN_FRONTEND=noninteractive apt-get install --no-install-recommends -y \
    dbus-bin \
    dnsmasq-base \
    iproute2 \
    iptables \
    kmod \
    lxc \
    nftables \
    python3-gbinder \
    python3-gi \
    waydroid && \
  echo "**** install waydroid_script (ARM translation) ****" && \
  git clone https://github.com/casualsnek/waydroid_script.git /opt/waydroid_script && \
  git -C /opt/waydroid_script checkout -q "${WAYDROID_SCRIPT_COMMIT}" && \
  rm -rf /opt/waydroid_script/.git && \
  python3 -m venv /opt/waydroid_script/venv && \
  /opt/waydroid_script/venv/bin/pip install --no-cache-dir \
    -r /opt/waydroid_script/requirements.txt && \
  echo "**** labwc: no title bar on the Waydroid window (already maximized by base rules) ****" && \
  sed -i 's#</windowRules>#  <windowRule identifier="*aydroid*" serverDecoration="no" />\n  </windowRules>#' \
    /defaults/labwc.xml && \
  echo "**** cleanup ****" && \
  apt-get autoclean && \
  rm -rf \
    /var/lib/apt/lists/* \
    /var/tmp/* \
    /tmp/*

COPY /root /

# 3001 = HTTPS web UI (Selkies)
EXPOSE 3001

# Waydroid images, overlays and LXC config (must be a real volume: overlayfs inside)
VOLUME /var/lib/waydroid
