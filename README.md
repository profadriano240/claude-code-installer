# claude-code-installer

Repositório **público**, sem nenhum dado pessoal sensível — só a lógica para deixar uma
instalação nova do Debian 13 configurada exatamente como a máquina pessoal do Adriano está
hoje (pacotes, Claude Code, configs de sistema, GNOME, dotfiles, leitura de respostas em voz
alta).

A configuração pessoal (memória, `settings.json`, pacotes) vive à parte, no repositório
[`claude-code-setup`](https://github.com/profadriano240/claude-code-setup) — também público,
mas sem credenciais/tokens (só preferências e memória de longo prazo, em texto puro).

## Duas formas de usar

### 1. ISO pronta (recomendado — zero configuração no boot)

Baixe a ISO já remasterizada na [página de Releases](https://github.com/profadriano240/claude-code-installer/releases)
deste repositório e grave num pendrive (`dd`, Etcher, Rufus — como sempre). É a ISO oficial
do Debian 13, sem nenhuma modificação de particionamento/idioma/usuário — só o boot padrão
já vem com o `late_command` selecionado, sem precisar editar nada na tela de boot.

Ao dar boot: siga a instalação normalmente (particionamento, criação de usuário, senha,
etc. — tudo manual, como sempre). Perto do fim, automaticamente (sem perguntar nada):
- clona o repositório público `claude-code-setup`;
- configura o repositório apt do VS Code e reinstala **todos** os pacotes de
  `packages/apt-manual.txt` (mais `tlp` e `alsa-utils`, que ficam marcados como automáticos);
- restaura `system/zramswap` e `system/20auto-upgrades`, e habilita os serviços (`tlp`,
  `unattended-upgrades`, `zramswap`);
- restaura os dotfiles (`.bashrc`, `.gitconfig`, `.profile`);
- agenda a restauração das configurações do GNOME (`dconf`) para o primeiro login gráfico —
  não dá pra aplicar isso ainda dentro do `late_command` porque não existe sessão
  gráfica/dbus num chroot; um item de autostart cuida disso uma única vez e se autodestrói
  depois;
- instala o Claude Code (instalador oficial) e restaura `settings.json`,
  `known_marketplaces.json`, a memória de longo prazo e todos os hooks (inclusive o de
  auto-sync e o de leitura de respostas em voz alta);
- reinstala os pacotes pipx de `packages/pipx-list.txt` (ex.: `piper-tts`) e baixa o modelo
  de voz pt_BR, deixando a leitura de respostas em voz alta já funcionando no primeiro login.

No primeiro login: `claude` → `/login` (a autenticação continua manual, por segurança).
Gere uma nova chave SSH se precisar. Se a máquina tem sessão gráfica GNOME, as configurações
de desktop se aplicam sozinhas nesse primeiro login.

**Como a ISO remasterizada é gerada** (para reproduzir ou auditar): ver `iso-build/README.md`
neste repositório.

### 2. ISO oficial não modificada (manual)

Se preferir não confiar numa ISO de terceiros, use a ISO oficial do Debian 13 direto do
site do Debian e, na tela de boot do instalador, edite a linha de comando (`Tab` no
syslinux/isolinux clássico, ou `e` no GRUB) acrescentando:

```
url=https://raw.githubusercontent.com/profadriano240/claude-code-installer/master/preseed.cfg
```

O resto do comportamento é idêntico ao da ISO pronta.

## Observações

- A reinstalação de todos os pacotes de `packages/apt-manual.txt` pode demorar bastante em
  hardware modesto — é um `late_command` "silencioso" (só aparece uma linha de log por
  etapa), não trave achando que travou.
- Precisa de rede funcionando no fim da instalação (mesma rede já usada para baixar pacotes
  durante o netinst).
- `claude-code-setup` não tem credenciais nem segredos, mas expõe publicamente memória de
  longo prazo e preferências pessoais do Adriano — decisão consciente, feita para permitir
  a instalação 100% automática sem token.

## Conteúdo

- `preseed.cfg` — registra o `late_command`; não mexe em mais nada da instalação.
- `late-command.sh` — roda dentro do sistema novo (via `in-target`) no fim da instalação:
  Claude Code + pacotes, configs de sistema, dotfiles, GNOME e leitura de respostas em voz
  alta.
- `iso-build/` — scripts para gerar a ISO remasterizada publicada nas Releases.
