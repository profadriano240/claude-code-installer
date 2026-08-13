#!/bin/bash
# Roda via `in-target` (chroot no sistema recem-instalado), disparado pelo
# preseed/late_command do Debian Installer. Ver README.md deste repositorio.
set +x
set -uo pipefail

PRIVATE_REPO="https://github.com/profadriano240/claude-code-setup.git"
CONSOLE=/dev/tty1

log() { echo "[claude-installer] $*" > "$CONSOLE" 2>/dev/null || true; echo "[claude-installer] $*"; }

# --- identifica o usuario recem-criado pelo instalador ---
username="$(awk -F: '$3>=1000 && $3<60000 {print $1; exit}' /etc/passwd)"
if [ -z "$username" ]; then
  log "Nenhum usuario comum encontrado em /etc/passwd; abortando instalacao do Claude Code."
  exit 0
fi
home_dir="/home/$username"

# --- pergunta (com timeout) se deve instalar agora ---
resp="s"
if read -r -t 20 -p "[claude-installer] Instalar o Claude Code agora? [S/n] (20s para responder, padrao=sim) " resp < "$CONSOLE" > "$CONSOLE" 2>&1; then
  :
else
  resp="s"
fi
case "$resp" in
  n|N|nao|não|NAO|Não) log "Pulando instalacao do Claude Code (resposta do usuario)."; exit 0 ;;
esac

log "Instalando dependencias (git, curl)..."
apt-get update -qq
apt-get install -y -qq git curl ca-certificates > /dev/null

# --- token opcional vindo do parametro de boot ccs_token=... ---
# Nunca gravado em nenhum arquivo/repositorio; lido so da linha de comando do
# kernel (que some ao reiniciar no sistema instalado).
token="$(sed -n 's/.*\bccs_token=\([^ ]*\).*/\1/p' /proc/cmdline)"

repo_dir="$home_dir/claude-code-setup"

if [ -n "$token" ]; then
  log "Clonando configuracao pessoal (repo privado)..."
  if git clone --depth 1 "https://x-access-token:${token}@github.com/profadriano240/claude-code-setup.git" "$repo_dir" > /dev/null 2>&1; then
    # remove o token do remote salvo em disco imediatamente
    git -C "$repo_dir" remote set-url origin "$PRIVATE_REPO"
    chown -R "$username:$username" "$repo_dir"
    have_private_repo=1
  else
    log "Falha ao clonar o repositorio privado (token invalido/expirado?). Prosseguindo sem config pessoal."
    have_private_repo=0
  fi
else
  log "Nenhum token informado (parametro ccs_token=... ausente) - instalando so o Claude Code, sem config pessoal."
  have_private_repo=0
fi
unset token

log "Instalando o Claude Code (binario oficial) para $username..."
su - "$username" -c 'curl -fsSL https://claude.ai/install.sh | bash' > /dev/null 2>&1 || \
  log "Aviso: instalador do Claude Code retornou erro; verifique manualmente apos o login."

if [ "${have_private_repo:-0}" = "1" ]; then
  log "Restaurando settings/memoria/hooks pessoais..."
  proj_dir="$(printf '%s' "$home_dir" | sed 's,/,-,g')"
  su - "$username" -c "
    set -e
    mkdir -p ~/.claude/plugins ~/.claude/hooks ~/.claude/projects/${proj_dir}/memory
    cp '$repo_dir/config/settings.json' ~/.claude/settings.json
    cp '$repo_dir/config/known_marketplaces.json' ~/.claude/plugins/known_marketplaces.json
    cp -r '$repo_dir'/memory/* ~/.claude/projects/${proj_dir}/memory/ 2>/dev/null || true
    cp '$repo_dir'/hooks/*.sh ~/.claude/hooks/
    chmod +x ~/.claude/hooks/*.sh
  " || log "Aviso: falha ao restaurar parte da config pessoal; confira manualmente."
fi

# --- limpeza best-effort: nao deixar o token em logs copiados para o disco ---
if [ -f /var/log/installer/syslog ]; then
  sed -i 's/ccs_token=[^ ]*/ccs_token=***REDACTED***/g' /var/log/installer/syslog 2>/dev/null || true
fi
dmesg 2>/dev/null | grep -q ccs_token && log "Aviso: ccs_token pode ter ficado no buffer do dmesg; rode 'dmesg -C' apos o boot se quiser limpar." || true

log "Concluido. Apos o primeiro login, rode 'claude' e faca '/login'."
exit 0
