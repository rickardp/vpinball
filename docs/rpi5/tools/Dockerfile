# Native arm64 build environment for the Raspberry Pi 5 target (matches upstream's sbc CI job).
# Ubuntu 26.04 = glibc 2.43, same as Batocera 44.
FROM ubuntu:26.04
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential git curl ca-certificates pkg-config autoconf automake libtool python3 \
    cmake nasm bison zlib1g-dev libdrm-dev libgbm-dev libglu1-mesa-dev libegl-dev libgl1-mesa-dev \
    libwayland-dev libwayland-egl-backend-dev libudev-dev libx11-dev libxcursor-dev libxi-dev libxss-dev \
    libxtst-dev libxkbcommon-dev libxrandr-dev libasound2-dev libgpiod-dev \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /src
