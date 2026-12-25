#!/usr/bin/env bash
# Tests a built image the way the chart runs it: not root, read-only, no capabilities.
# Downloads Apple's library (about 200 MB) but never registers a device with Apple.
#   tests/smoke.sh IMAGE        ENGINE=podman for a local run
set -euo pipefail

image="$1"
engine="${ENGINE:-docker}"
name="anisette-smoke-$$"
flags=(--read-only --cap-drop ALL --security-opt no-new-privileges --memory 512m
       -v "$name-tmp:/tmp" -v "$name:/data")
fail() { echo "FAIL: $*" >&2; "$engine" logs "$name" >&2 2>/dev/null || true; exit 1; }
cleanup() {
  "$engine" rm -f "$name" >/dev/null 2>&1 || true
  "$engine" volume rm "$name" "$name-tmp" >/dev/null 2>&1 || true
}
trap cleanup EXIT
# On disk, like the chart's emptyDir: in memory, unpacking would hit the memory limit.
"$engine" volume create "$name" >/dev/null
"$engine" volume create "$name-tmp" >/dev/null

# shellcheck disable=SC2016  # expands inside the container
"$engine" run --rm --entrypoint sh "$image" -c \
  'test "$(id -u)" = 10001 && test ! -e /data/CoreADI.dll' || fail "runs as root, or ships Apple's library"

"$engine" run --rm "${flags[@]}" --entrypoint fetch-coreadi "$image"
again=$("$engine" run --rm --network none "${flags[@]}" --entrypoint fetch-coreadi "$image")
grep -q "present and verified" <<< "$again" || fail "a second start downloads the library again"
"$engine" run --rm --network none "${flags[@]}" "$image" --check

"$engine" run -d --name "$name" "${flags[@]}" -p 127.0.0.1::6969 "$image" --v3-only >/dev/null
url="http://$("$engine" port "$name" 6969 | head -1)"
info=$(curl -sS --retry 15 --retry-delay 1 --retry-all-errors "$url/v3/client_info")
grep -q "<Windows;" <<< "$info" || fail "does not present itself as Windows: $info"

# The state is bogus on purpose, so a good identifier still ends in an error, just not
# in the one about the identifier. SideStore 0.7 sends hex, other clients Base64.
answer() {
  curl -sS -H 'Content-Type: application/json' -d "{\"identifier\":\"$1\",\"adi_pb\":\"AA==\"}" "$url/v3/get_headers"
}
bad=$(answer "not-an-identifier")
for id in 00112233445566778899aabbccddeeff "ABEiM0RVZneImaq7zN3u/w=="; do
  good=$(answer "$id")
  [ -n "$good" ] && [ "$good" != "$bad" ] || fail "identifier $id refused: $good"
done
echo "ok: $image"
