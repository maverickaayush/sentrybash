ARG BASE=debian:12-slim
FROM ${BASE}
RUN apt-get update && apt-get install -y --no-install-recommends bash python3 shellcheck coreutils jq openssh-client findutils grep diffutils util-linux dpkg-dev && rm -rf /var/lib/apt/lists/*
WORKDIR /src
CMD ["bash", "tests/run.sh"]
