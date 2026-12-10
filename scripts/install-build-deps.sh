#!/usr/bin/env bash
set -euo pipefail

apt-get update
DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
	bc build-essential busybox bzip2 ca-certificates clang cpio curl device-tree-compiler \
	file flex g++ gawk gcc-multilib g++-multilib gettext git \
	libelf-dev libncurses-dev libssl-dev patch perl python3 \
	python3-pyelftools python3-setuptools rsync subversion swig \
	time u-boot-tools unzip util-linux wget xsltproc xz-utils zlib1g-dev zstd
