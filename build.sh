#!/bin/sh
# Roda DENTRO do container debian:trixie da caixa (runner arm do GHA).
# RetroArch do Debian (versao fixa, fonte intocado) + patches/ deste repo;
# empacota so o binario por cima do retroarch do Debian (dpkg-divert).
#   CAIXA=s805: armhf, tvbox-s805-retroarch (plano so ARGB: patches/0001)
#   CAIXA=gxl:  arm64, tvbox-gxl-retroarch, so OpenGL ES (--disable-opengl):
#     o arm64 do Debian liga tambem o OpenGL de desktop, as chamadas gl* iam
#     para a libGL do glvnd, que nao ve o contexto EGL da libmali
#     (glGetString nulo, "GLSL stock programs failed to compile");
#     sem Qt tambem: o Qt5 arm64 do Debian puxa a libGL (OpenGL de desktop)
set -eux
CAIXA=${CAIXA:-s805}
VER=1.20.0+dfsg-2
R=/w
case $CAIXA in
s805) ARCH=armhf PKG=tvbox-s805-retroarch DRV=tvbox-s805-drivers ;;
gxl)  ARCH=arm64 PKG=tvbox-gxl-retroarch  DRV=tvbox-gxl-drivers ;;
# rk322x: the same armhf build as the S805 (the ARGB patch is harmless on the
# RK322x VOP, tested there), packed against the RK322x driver package
rk322x) ARCH=armhf PKG=tvbox-rk322x-retroarch DRV=tvbox-rk322x-drivers ;;
*) echo "CAIXA desconhecida: $CAIXA" >&2; exit 2 ;;
esac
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
if [ "$CAIXA" = gxl ]; then
  # sem a interface Qt: o Qt5 do Debian arm64 e de OpenGL de desktop e puxa a
  # libGL do glvnd, que vem antes da libmali na busca de simbolos (o
  # libGLESv2.so.2 da caixa e o gbm-shim, que delega a libmali)
  sed -i 's/^\(\tCONFIG_EXTRA_FLAGS=--disable-cg --enable-opengles\)$/\1 --disable-opengl --disable-qt/' debian/rules
  grep -n "disable-opengl --disable-qt" debian/rules
fi

export DEB_BUILD_OPTIONS="nocheck parallel=$(nproc)"
dpkg-buildpackage -b -uc -us -j"$(nproc)"

# pacote fino: so o binario, por cima do retroarch do Debian
P=/b/pkg
BIN=/usr/bin/retroarch
mkdir -p $P/DEBIAN $P/usr/lib/$PKG
dpkg-deb -x /b/retroarch_*_$ARCH.deb /b/x
install -D -m 0755 /b/x$BIN $P$BIN
cp $R/patches/*.patch $P/usr/lib/$PKG/
for s in preinst postrm; do
  sed "s/tvbox-s805-retroarch/$PKG/g" $R/pkg/$s > $P/DEBIAN/$s
  chmod 0755 $P/DEBIAN/$s
done
# r2: depends on the source version, so Debian's binNMUs (+b1) satisfy it
V="1.20.0+$CAIXA.$(cd $R && ls patches | wc -l)r2"
if [ "$CAIXA" = gxl ]; then
  DESC="RetroArch for the S905W/S905X: OpenGL ES only
 Debian's RetroArch $VER, untouched, with only /usr/bin/retroarch replaced
 (dpkg-divert) by a build of the same source without desktop OpenGL, so its
 GL calls reach libmali (GLES) instead of glvnd's libGL."
elif [ "$CAIXA" = rk322x ]; then
  DESC="RetroArch for the RK322x: KMS with the vendor Mali-400
 Debian's RetroArch $VER, untouched, with only /usr/bin/retroarch replaced
 (dpkg-divert) by the same armhf build as tvbox-s805-retroarch (its small KMS
 patch keeps the framebuffer opaque; harmless on the RK322x VOP)."
else
  DESC="RetroArch for the S805 (MXQ): KMS on an ARGB8888-only plane
 Debian's RetroArch $VER, untouched, with only /usr/bin/retroarch replaced
 (dpkg-divert) by a build of the same source plus a small KMS patch: the
 Meson8b scanout plane takes only ARGB8888, so the framebuffer is registered
 as ARGB and its alpha channel is kept opaque (no dark outlines)."
fi
cat > $P/DEBIAN/control <<EOF
Package: $PKG
Version: $V
Architecture: $ARCH
Maintainer: tvbox-wrapfirst
Depends: retroarch (>= $VER), retroarch (<< ${VER%-*}-3~), $DRV
Description: $DESC
EOF
mkdir -p $R/out
dpkg-deb --root-owner-group -b $P $R/out/${PKG}_${V}_$ARCH.deb
dpkg-deb -I $R/out/${PKG}_*.deb
