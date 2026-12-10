ARG BASE_IMAGE=ubuntu:24.04
FROM ${BASE_IMAGE}

# CNB mounts /etc/localtime in job containers, so install tzdata at image build time.
COPY scripts/install-build-deps.sh /tmp/install-build-deps.sh
RUN bash /tmp/install-build-deps.sh \
    && rm -f /tmp/install-build-deps.sh \
    && rm -rf /var/lib/apt/lists/*
