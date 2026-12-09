# retroarch-s805

RetroArch do Debian (trixie, `1.20.0+dfsg-2`) para o S805 (MXQ) com kernel
mainline, no padrão wrap first: o fonte do Debian é baixado intocado, os
ajustes ficam em `patches/`, o build é no GitHub Actions e o pacote
`tvbox-s805-retroarch` troca só o binário `/usr/bin/retroarch` (dpkg-divert);
cores, assets e o resto continuam do Debian. Remover o pacote devolve o original.

## Por quê

No Meson8b o plano de vídeo só aceita ARGB8888: o OSD não tem como ignorar o
byte X (testado no hardware: `OSD_REPLACE_EN` não existe). O RetroArch pede
XRGB8888 e parava em "Failed to create FB"; oferecer XRGB no kernel fazia o
alpha que sobra no buffer virar contorno escuro em tudo (revertido).

`patches/0001`: registra o mesmo buffer como ARGB8888 quando XRGB é recusado
e, antes de cada troca de quadro, põe o canal alpha em 1 (estado do GL
preservado). Menu, cores e shaders ficam opacos; os cores não precisam de
nada, quem desenha na tela é o RetroArch.

## Build

`retroarch.yml` (manual): container `debian:trixie` armhf no runner arm,
`apt-get source`, patches, `dpkg-buildpackage`, artefato `tvbox-s805-retroarch`.
Nada é compilado localmente; tudo sai do GitHub Actions.

Depende de `tvbox-s805-drivers` (libmali + gbm-shim) do tvbox-wrapfirst.
