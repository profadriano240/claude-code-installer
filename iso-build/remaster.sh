#!/usr/bin/env bash
# Remasteriza a ISO oficial do Debian 13 netinst para selecionar
# automaticamente, no boot, o preseed.cfg deste repositório (via url=),
# sem exigir edição manual da linha de comando do instalador.
#
# Não automatiza particionamento/usuário/idioma — só faz o boot padrão já
# vir com "url=.../preseed.cfg" acrescentado ao append/linux das entradas de
# instalação (BIOS/isolinux e UEFI/grub).
#
# Reconstrói a ISO inteira com "xorriso -as mkisofs" (não só remapeia
# arquivos sobre a original) porque uma tentativa anterior com
# "-boot_image any keep"/"replay" mudou o tamanho total da imagem o
# suficiente para corromper o cabeçalho de backup da GPT e perder a flag
# isohybrid. Os parâmetros de boot abaixo (-b/-e/-isohybrid-*/etc.) foram
# extraídos byte a byte da ISO original com
# `xorriso -indev <iso> -report_el_torito as_mkisofs`, garantindo o mesmo
# esquema de boot BIOS+UEFI, só que recalculado para o novo tamanho.
set -euo pipefail
cd "$(dirname "$0")"

PRESEED_URL="https://raw.githubusercontent.com/profadriano240/claude-code-installer/master/preseed.cfg"
ISO_IN="debian-13.6.0-amd64-netinst.iso"
ISO_OUT="claude-code-debian-13.6.0-amd64.iso"
EXTRACT_DIR="extracted"
VOLID="Debian 13.6.0 amd64 n"

for cmd in xorriso; do
  command -v "$cmd" >/dev/null 2>&1 || { echo "ERRO: '$cmd' não instalado. Rode: sudo apt install -y xorriso" >&2; exit 1; }
done
[ -f "$ISO_IN" ] || { echo "ERRO: $ISO_IN não encontrada nesta pasta." >&2; exit 1; }

echo "==> Extraindo conteúdo completo da ISO original..."
rm -rf "$EXTRACT_DIR"
mkdir -p "$EXTRACT_DIR"
xorriso -osirrox on -indev "$ISO_IN" -extract / "$EXTRACT_DIR" >/dev/null
# ISO9660 preserva os arquivos como somente-leitura; precisamos editar alguns
chmod -R u+w "$EXTRACT_DIR"

echo "==> Injetando parâmetro de boot (url=preseed.cfg) nas entradas de instalação..."

# isolinux (BIOS legado): TODAS as entradas (txt.cfg=texto, gtk.cfg=grafico
# -- este ultimo e' o "menu default" real do isolinux -- adtxt/adgtk=avancado,
# spk/drk=acessibilidade) tem sua propria linha "append" com o kernel cmdline.
find "$EXTRACT_DIR/isolinux" -maxdepth 1 -name '*.cfg' -print0 | \
  xargs -0 sed -i -E "s#^([[:space:]]*append .*)#\1 url=${PRESEED_URL}#"

# GRUB (UEFI): entradas ficam em boot/grub/grub.cfg
sed -i -E "/linux[[:space:]].*vmlinuz/ s#\$# url=${PRESEED_URL}#" "$EXTRACT_DIR/boot/grub/grub.cfg"

echo "==> Reconstruindo a ISO híbrida (BIOS+UEFI) a partir da árvore editada..."
rm -f "$ISO_OUT"
xorriso -as mkisofs \
  -V "$VOLID" \
  -isohybrid-mbr --interval:local_fs:0s-15s:zero_mbrpt,zero_gpt,zero_apm:"$ISO_IN" \
  -partition_cyl_align on \
  -partition_offset 0 \
  -partition_hd_cyl 64 \
  -partition_sec_hd 32 \
  --mbr-force-bootable \
  -apm-block-size 2048 \
  -iso_mbr_part_type 0x00 \
  -c '/isolinux/boot.cat' \
  -b '/isolinux/isolinux.bin' \
  -no-emul-boot \
  -boot-load-size 4 \
  -boot-info-table \
  -eltorito-alt-boot \
  -e '/boot/grub/efi.img' \
  -no-emul-boot \
  -boot-load-size 7360 \
  -isohybrid-gpt-basdat \
  -isohybrid-apm-hfsplus \
  -o "$ISO_OUT" \
  "$EXTRACT_DIR" \
  >/dev/null

echo "==> Gerando checksum..."
sha256sum "$ISO_OUT" > "$ISO_OUT.sha256"

echo "==> Concluído: $ISO_OUT"
ls -lh "$ISO_OUT"
