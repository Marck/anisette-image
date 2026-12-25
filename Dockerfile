# anisette-server-rs with only the Windows backend, built from a pinned upstream commit.
# Apple's CoreADI.dll is not in the image: bin/fetch-coreadi downloads it from Apple.
FROM docker.io/library/rust:1.100.1-slim-trixie@sha256:ad7ede69a91f2774ba938f9beeb7971568f056854f269b7be7b27cfb4d72062e AS build
RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates clang cmake g++ git libclang-dev make ninja-build pkg-config \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /src
# renovate: datasource=git-refs depName=fdkevin0/anisette-server-rs currentValue=main
ARG UPSTREAM_REF=f79e7f43e3bdc27815588d760df126802adbd799
RUN git init -q \
    && git fetch -q --depth 1 https://github.com/fdkevin0/anisette-server-rs.git "$UPSTREAM_REF" \
    && git checkout -q FETCH_HEAD \
    && rm rust-toolchain.toml
COPY patches /patches
# A patch that upstream has merged is skipped, so a bump of UPSTREAM_REF keeps building.
RUN for p in /patches/*.patch; do \
      if git apply -R --check "$p" 2>/dev/null; then echo "$p: already upstream, delete it"; \
      else git apply -v "$p" || exit 1; fi; \
    done
ARG CARGO_BUILD_JOBS
RUN cargo test --locked --release -p anisette \
    && cargo build --locked --release -p anisette-server -p adi-windows \
      --bin anisette-server --example import_itunes

FROM docker.io/library/debian:trixie-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979
RUN apt-get update \
    && apt-get upgrade -y \
    && apt-get install -y --no-install-recommends 7zip ca-certificates curl \
    && rm -rf /var/lib/apt/lists/* \
    && useradd --uid 10001 --no-create-home --shell /usr/sbin/nologin anisette \
    && install -d -m 0700 -o anisette -g anisette /data
COPY --from=build /src/target/release/anisette-server /src/target/release/examples/import_itunes /usr/local/bin/
COPY --from=build /src/assets/manifests/windows-*.json /usr/share/anisette/windows.json
COPY --from=build /src/LICENSE /usr/share/doc/anisette-server-rs/LICENSE
COPY --chmod=0755 bin/fetch-coreadi /usr/local/bin/
ENV ANISETTE_BACKEND=windows \
    ANISETTE_LISTEN=0.0.0.0:6969 \
    ANISETTE_STATE_DIR=/data/state \
    ANISETTE_WINDOWS_BINARY=/data/CoreADI.dll
USER 10001:10001
EXPOSE 6969
ENTRYPOINT ["anisette-server"]
