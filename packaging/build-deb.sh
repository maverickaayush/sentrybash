#!/usr/bin/env bash
set -Eeuo pipefail
ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
mkdir -p -- "$ROOT/dist"
BUILD=$(mktemp -d -- "$ROOT/dist/.package-XXXXXXXX")
trap 'rm -rf -- "$BUILD"' EXIT
STAGE=$BUILD/root
python3 "$ROOT/packaging/build.py" "$BUILD"
VERSION=$("$BUILD/sentrybash" --version); VERSION=${VERSION##* }
mkdir -p "$STAGE/usr/lib/systemd/system" "$STAGE/DEBIAN" "$STAGE/usr/bin" "$STAGE/usr/share/doc/sentrybash" "$STAGE/usr/share/man/man1" "$STAGE/usr/share/bash-completion/completions"
install -m 644 "$ROOT/packaging/sentrybash-watch.service" "$ROOT/packaging/sentrybash-watch.timer" "$ROOT/packaging/sentrybash-digest.service" "$ROOT/packaging/sentrybash-digest.timer" "$ROOT/packaging/sentrybash-ssh-guard.service" "$ROOT/packaging/sentrybash-ssh-guard-recover.service" "$STAGE/usr/lib/systemd/system/"
install -m 755 "$BUILD/sentrybash" "$STAGE/usr/bin/sentrybash"
install -m 644 "$ROOT/README.md" "$STAGE/usr/share/doc/sentrybash/README.md"
install -Dm644 "$ROOT/examples/policies/account-files.policy" "$STAGE/usr/share/sentrybash/examples/account-files.policy"
install -m755 "$ROOT/examples/maintenance.sh" "$ROOT/examples/rollout.sh" "$ROOT/examples/monitor-trial.sh" "$STAGE/usr/share/sentrybash/examples/"
gzip -n -c "$ROOT/packaging/sentrybash.1" > "$STAGE/usr/share/man/man1/sentrybash.1.gz"
install -m 644 "$ROOT/packaging/completion.bash" "$STAGE/usr/share/bash-completion/completions/sentrybash"
cat > "$STAGE/DEBIAN/control" <<CONTROL
Package: sentrybash
Version: $VERSION
Architecture: all
Maintainer: SentryBash Project
Depends: bash (>= 5.0), coreutils, findutils, grep, diffutils, util-linux, awk
Suggests: jq, openssh-client
Section: admin
Priority: optional
Description: Offline Linux configuration audits and signed rollout reviews
 Evaluate Linux configuration policies, compare recorded audits, verify signed
 evidence and review regression gates across multiple hosts. Includes local
 drift monitoring, expiring waivers and reversible file changes.
CONTROL
# Stable file timestamps and gzip metadata make repeated builds reproducible.
EPOCH=${SOURCE_DATE_EPOCH:-1796043600}
find "$STAGE" -print0 | xargs -0 touch -h -d "@$EPOCH"
PACKAGE="sentrybash_${VERSION}_all.deb"
SOURCE_DATE_EPOCH=$EPOCH dpkg-deb --root-owner-group --build "$STAGE" "$BUILD/$PACKAGE"
(cd -- "$BUILD" && sha256sum "$PACKAGE" >> SHA256SUMS)
exec {publish_lock}<"$ROOT/dist"
flock -x "$publish_lock"
for artifact in sentrybash "$PACKAGE" SHA256SUMS; do
    mv -fT -- "$BUILD/$artifact" "$ROOT/dist/$artifact"
done
printf 'Built %s/dist/%s\n' "$ROOT" "$PACKAGE"
