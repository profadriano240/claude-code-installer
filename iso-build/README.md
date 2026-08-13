# iso-build/

Scripts para gerar a ISO publicada em [Releases](https://github.com/profadriano240/claude-code-installer/releases).
Não precisa rodar isso para *usar* o instalador — só para reproduzir/auditar como a ISO é
gerada, ou gerar uma nova versão depois de uma atualização do Debian.

## O que faz

A ISO oficial do Debian 13 netinst **não é alterada em conteúdo de instalação** — a única
mudança é que as entradas de boot de instalação (BIOS/isolinux e UEFI/grub) passam a incluir
`url=.../preseed.cfg` por padrão no `append`/`linux`, então o instalador já busca nosso
`preseed.cfg` sem precisar editar a linha de comando na tela de boot. Esse `preseed.cfg` só
registra um `late_command` (ver `../preseed.cfg` e `../late-command.sh`) — particionamento,
usuário, idioma etc. continuam 100% manuais/interativos.

## Como gerar

Dependências: `xorriso`.

```bash
cd iso-build
curl -fL -o debian-13.6.0-amd64-netinst.iso \
  https://cdimage.debian.org/debian-cd/current/amd64/iso-cd/debian-13.6.0-amd64-netinst.iso
sha256sum -c <(curl -fsSL https://cdimage.debian.org/debian-cd/current/amd64/iso-cd/SHA256SUMS | grep netinst.iso$)
./remaster.sh
```

Gera `claude-code-debian-13.6.0-amd64.iso` (+ `.sha256`) nesta pasta. Publique como asset de
uma nova [Release](https://github.com/profadriano240/claude-code-installer/releases) deste
repositório.

## Por que reaproveitar o boot da ISO original em vez de reconstruir do zero

`xorriso ... -boot_image any replay` reaproveita o catálogo de boot (El Torito BIOS + boot
UEFI) já validado da ISO oficial do Debian, em vez de reconstruir manualmente flags de
isohybrid/MBR/GPT — menos risco de gerar uma ISO que não bota em alguma combinação de
firmware/hardware.
