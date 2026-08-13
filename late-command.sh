#!/bin/bash
# Roda via `in-target` (chroot no sistema recem-instalado), disparado pelo
# preseed/late_command do Debian Installer. Ver README.md deste repositorio.
set +x
set -uo pipefail

CONFIG_REPO="https://github.com/profadriano240/claude-code-setup.git"
CONSOLE=/dev/tty1

log() { echo "[claude-installer] $*" > "$CONSOLE" 2>/dev/null || true; echo "[claude-installer] $*"; }

# --- identifica o usuario recem-criado pelo instalador ---
username="$(awk -F: '$3>=1000 && $3<60000 {print $1; exit}' /etc/passwd)"
if [ -z "$username" ]; then
  log "Nenhum usuario comum encontrado em /etc/passwd; abortando instalacao do Claude Code."
  exit 0
fi
home_dir="/home/$username"

log "Instalando o Claude Code + configuracao pessoal automaticamente (sem prompt)..."

log "Instalando dependencias (git, curl)..."
apt-get update -qq
apt-get install -y -qq git curl ca-certificates > /dev/null

repo_dir="$home_dir/claude-code-setup"

log "Clonando configuracao pessoal (repositorio publico, sem segredos)..."
if git clone --depth 1 "$CONFIG_REPO" "$repo_dir" > /dev/null 2>&1; then
  chown -R "$username:$username" "$repo_dir"
  have_config_repo=1
else
  log "Falha ao clonar $CONFIG_REPO (sem rede?). Prosseguindo so com o binario do Claude Code."
  have_config_repo=0
fi

if [ "${have_config_repo:-0}" = "1" ]; then
  log "Configurando repositorio do VS Code (necessario para o pacote 'code')..."
  apt-get install -y -qq wget gpg > /dev/null 2>&1
  wget -qO- https://packages.microsoft.com/keys/microsoft.asc | gpg --dearmor > /usr/share/keyrings/microsoft.gpg
  cat > /etc/apt/sources.list.d/vscode.sources << 'VSCODE_EOF'
Types: deb
URIs: https://packages.microsoft.com/repos/code
Suites: stable
Components: main
Architectures: amd64
Signed-By: /usr/share/keyrings/microsoft.gpg
VSCODE_EOF

  log "Reinstalando pacotes de $repo_dir/packages/apt-manual.txt (pode demorar)..."
  apt-get update -qq
  # tlp e alsa-utils costumam ficar marcados como "automatico" (dependencia),
  # por isso nao aparecem em apt-manual.txt - garantidos explicitamente aqui.
  # alsa-utils (aplay) e necessario para o hook de leitura de respostas em voz alta.
  apt-get install -y -qq tlp alsa-utils $(cat "$repo_dir/packages/apt-manual.txt") > /dev/null 2>&1 || \
    log "Aviso: algum pacote pode ter falhado ao instalar; confira manualmente apos o login."

  log "Restaurando configuracoes de sistema (zram, auto-upgrades)..."
  [ -f "$repo_dir/system/zramswap" ] && cp "$repo_dir/system/zramswap" /etc/default/zramswap
  [ -f "$repo_dir/system/20auto-upgrades" ] && cp "$repo_dir/system/20auto-upgrades" /etc/apt/apt.conf.d/20auto-upgrades
  systemctl enable tlp unattended-upgrades zramswap.service > /dev/null 2>&1 || true

  log "Restaurando dotfiles..."
  [ -f "$repo_dir/dotfiles/bashrc" ] && cp "$repo_dir/dotfiles/bashrc" "$home_dir/.bashrc"
  [ -f "$repo_dir/dotfiles/gitconfig" ] && cp "$repo_dir/dotfiles/gitconfig" "$home_dir/.gitconfig"
  [ -f "$repo_dir/dotfiles/profile" ] && cp "$repo_dir/dotfiles/profile" "$home_dir/.profile"
  chown "$username:$username" "$home_dir/.bashrc" "$home_dir/.gitconfig" "$home_dir/.profile" 2>/dev/null || true

  if [ -f "$repo_dir/desktop/gnome-settings.dconf" ]; then
    # dconf precisa de uma sessao grafica (dbus) que nao existe no late_command
    # (chroot sem sessao) - por isso fica agendado para rodar uma unica vez no
    # primeiro login grafico, via autostart, e se autodestroi depois.
    log "Agendando restauracao das configuracoes do GNOME para o primeiro login..."
    mkdir -p "$home_dir/.config/claude-code-setup" "$home_dir/.config/autostart"
    cp "$repo_dir/desktop/gnome-settings.dconf" "$home_dir/.config/claude-code-setup/gnome-settings.dconf"
    cat > "$home_dir/.config/claude-code-setup/apply-dconf.sh" << 'DCONF_EOF'
#!/bin/sh
dconf load / < "$HOME/.config/claude-code-setup/gnome-settings.dconf"
rm -f "$HOME/.config/autostart/claude-code-setup-dconf.desktop"
rm -rf "$HOME/.config/claude-code-setup"
DCONF_EOF
    chmod +x "$home_dir/.config/claude-code-setup/apply-dconf.sh"
    cat > "$home_dir/.config/autostart/claude-code-setup-dconf.desktop" << 'DESKTOP_EOF'
[Desktop Entry]
Type=Application
Exec=sh -c "$HOME/.config/claude-code-setup/apply-dconf.sh"
X-GNOME-Autostart-enabled=true
Name=Restaurar configuracoes do GNOME (roda uma vez so)
NoDisplay=true
DESKTOP_EOF
    chown -R "$username:$username" "$home_dir/.config/claude-code-setup" "$home_dir/.config/autostart"
  fi
fi

log "Instalando o Claude Code (binario oficial) para $username..."
su - "$username" -c 'curl -fsSL https://claude.ai/install.sh | bash' > /dev/null 2>&1 || \
  log "Aviso: instalador do Claude Code retornou erro; verifique manualmente apos o login."

if [ "${have_config_repo:-0}" = "1" ]; then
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

  if [ -s "$repo_dir/packages/pipx-list.txt" ]; then
    log "Reinstalando pacotes pipx (ex.: piper-tts, para leitura de respostas em voz alta)..."
    su - "$username" -c "
      while read -r pkg; do [ -n \"\$pkg\" ] && pipx install \"\$pkg\"; done < '$repo_dir/packages/pipx-list.txt'
      mkdir -p ~/.local/share/piper-voices
      venv=~/.local/share/pipx/venvs/piper-tts
      if [ -x \"\$venv/bin/python\" ]; then
        \"\$venv/bin/python\" -m piper.download_voices --download-dir ~/.local/share/piper-voices pt_BR-faber-medium
      fi
    " > /dev/null 2>&1 || log "Aviso: falha ao reinstalar pacotes pipx / baixar voz do Piper; confira manualmente."
  fi
fi

log "Concluido. Apos o primeiro login, rode 'claude' e faca '/login'."
exit 0
