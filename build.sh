#!/bin/sh
# Roda DENTRO do container debian:trixie armhf (runner arm do GHA).
# RetroArch do Debian (versao fixa, fonte intocado) + patches/ deste repo;
# empacota so o binario como tvbox-s805-retroarch (dpkg-divert do Debian).
set -eux
VER=1.20.0+dfsg-2
R=/w
export DEBIAN_FRONTEND=noninteractive
sed -i 's/^Types: deb$/Types: deb deb-src/' /etc/apt/sources.list.d/debian.sources
apt-get update -q
apt-get install -y -q --no-install-recommends dpkg-dev devscripts fakeroot ca-certificates
apt-get build-dep -y -q "retroarch=$VER"

mkdir -p /b && cd /b
apt-get source -q "retroarch=$VER"
cd retroarch-*/
for p in $R/patches/*.patch; do
  echo "== $p"; patch -p1 --no-backup-if-mismatch < "$p"
done
grep -n "drm_fill_alpha();" gfx/drivers_context/drm_ctx.c

export DEB_BUILD_OPTIONS="nocheck parallel=$(nproc)"
dpkg-buildpackage -b -uc -us -j"$(nproc)"

# pacote fino: so o binario, por cima do retroarch do Debian
P=/b/pkg
BIN=/usr/bin/retroarch
mkdir -p $P/DEBIAN $P/usr/lib/tvbox-s805-retroarch
dpkg-deb -x /b/retroarch_*_armhf.deb /b/x
install -D -m 0755 /b/x$BIN $P$BIN
cp $R/patches/*.patch $P/usr/lib/tvbox-s805-retroarch/
for s in preinst postrm; do install -m 0755 $R/pkg/$s $P/DEBIAN/$s; done
V="1.20.0+s805.$(cd $R && ls patches | wc -l)"
cat > $P/DEBIAN/control <<EOF
Package: tvbox-s805-retroarch
Version: $V
Architecture: armhf
Maintainer: tvbox-wrapfirst
Depends: retroarch (= $VER), tvbox-s805-drivers
Description: RetroArch for the S805 (MXQ): KMS on an ARGB8888-only plane
 Debian's RetroArch $VER, untouched, with only /usr/bin/retroarch replaced
 (dpkg-divert) by a build of the same source plus a small KMS patch: the
 Meson8b scanout plane takes only ARGB8888, so the framebuffer is registered
 as ARGB and its alpha channel is kept opaque (no dark outlines).
EOF
mkdir -p $R/out
dpkg-deb --root-owner-group -b $P $R/out/tvbox-s805-retroarch_${V}_armhf.deb
dpkg-deb -I $R/out/tvbox-s805-retroarch_*.deb
