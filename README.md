# anisette-image

Builds [**anisette-server-rs**](https://github.com/fdkevin0/anisette-server-rs) as
**`ghcr.io/marck/anisette-server-rs`** (amd64 and arm64) for the
[`anisette` Helm chart](https://github.com/Marck/helm-charts/tree/main/apps/anisette), which
[SideStore](https://sidestore.io) uses to sign in to Apple.

## Why this server

This repo used to build [dadoum/anisette-v3-server](https://github.com/Dadoum/anisette-v3-server).
That server runs Apple's Android library but presents itself as a Mac, and Apple now refuses that:
registering a device fails with `-29003` (*possible environment mismatch*). anisette-server-rs has the
same v3 interface and can run Apple's Windows library, which Apple still accepts (tested on
2026-12-25). The last build of the old image stays available as `ghcr.io/marck/anisette-v3-server`.

## How it works

- **Pinned upstream commit.** `UPSTREAM_REF` in the [`Dockerfile`](Dockerfile). Renovate proposes a
  newer one, never automerged: only a real sign-in proves that Apple still accepts it.
- **Patches.** [`patches/`](patches) holds fixes upstream has not merged yet. Now one:
  [accept hex identifiers](https://github.com/fdkevin0/anisette-server-rs/pull/33), which SideStore 0.7
  sends. A patch that upstream has merged is skipped, and the build log says to delete it.
- **Apple's library is not in the image.** `fetch-coreadi` downloads the iTunes installer from Apple,
  takes `CoreADI.dll` out of it and verifies the hashes from upstream's manifest. It skips all that when
  the right version is already in `/data`. The chart runs it as an init container.
- **Smoke test.** [`tests/smoke.sh`](tests/smoke.sh) runs before publishing, on both processor types, the
  way the chart runs the image. It never registers a device with Apple.
- **Weekly rebuild and check.** Every Monday the image is rebuilt without the build cache, to pick up
  Debian security fixes. `check.yml` then scans it and opens an issue if a high or critical
  vulnerability with a fix is left.
  Tick a box in that issue to let Renovate install an update it is holding back; `renovate.yml`
  passes it on.

| Tag | Meaning |
|-----|---------|
| `latest` | Newest build from `main` |
| `upstream-<short-sha>` | Newest build of that upstream commit |

The chart pins `latest` by digest, and Renovate there rolls out each new build.

## One-time setup

After the first publish, make the package public, so the cluster can pull it without a secret:
GitHub, your profile, **Packages**, `anisette-server-rs`, **Package settings**, **Change visibility**,
**Public**.

## Local build and run (podman)

```bash
podman build --build-arg CARGO_BUILD_JOBS=3 -t anisette-server-rs:local .
ENGINE=podman tests/smoke.sh anisette-server-rs:local
```

To run it, fetch the library once and start the server. It registers a new anonymous device with Apple
on its first start and keeps it in the volume:

```bash
podman run --rm -v anisette:/data --entrypoint fetch-coreadi anisette-server-rs:local
podman run --rm -v anisette:/data -p 127.0.0.1:6969:6969 anisette-server-rs:local
curl -s http://127.0.0.1:6969/v3/client_info
```

## License

anisette-server-rs is [GPL-2.0](https://github.com/fdkevin0/anisette-server-rs/blob/main/LICENSE). The
source of each image is the commit in the `Dockerfile` plus `patches/`.
