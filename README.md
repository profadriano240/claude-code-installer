# claude-code-installer

Repositório **público**, sem nenhum dado pessoal — só a lógica para instalar o
[Claude Code](https://claude.com/claude-code) automaticamente junto com uma instalação
nova do Debian 13, a partir do pendrive de instalação oficial (sem modificar a ISO).

A configuração pessoal (memória, `settings.json`, pacotes) vive à parte, no repositório
privado [`claude-code-setup`](https://github.com/profadriano240/claude-code-setup) —
este repositório aqui nunca tem acesso a ele além do que for passado via token de boot
(veja abaixo).

## Como funciona

1. Você grava a **ISO oficial e não modificada** do Debian 13 num pendrive (`dd`, Etcher,
   Rufus — como sempre).
2. Ao dar boot no pendrive, na tela de boot do instalador, edita a linha de comando
   (`Tab` no syslinux/isolinux clássico, ou `e` no GRUB) e acrescenta:

   ```
   url=https://raw.githubusercontent.com/profadriano240/claude-code-installer/master/preseed.cfg ccs_token=SEU_TOKEN_AQUI
   ```

   Isso faz o instalador buscar `preseed.cfg` deste repositório. Esse arquivo **não
   automatiza nada da instalação em si** — partição de disco, usuário, idioma, tudo
   continua manual, exatamente como uma instalação normal do Debian. Ele só registra um
   `late_command`, que roda no fim, já dentro do sistema novo (via `in-target`).
3. Você segue a instalação normalmente (particionamento, criação do seu usuário, etc.).
4. Perto do fim, antes do primeiro reboot, aparece no terminal (tty1):
   `Instalar o Claude Code agora? [S/n]` (20s de espera, padrão sim). Se aceitar:
   - instala `git`/`curl`;
   - se um `ccs_token` foi passado, clona o repositório privado `claude-code-setup` e
     restaura `settings.json`, `known_marketplaces.json`, a memória de longo prazo e os
     hooks de auto-sync — exatamente como o `restore.sh` faz manualmente hoje;
   - instala o Claude Code (instalador oficial `curl -fsSL https://claude.ai/install.sh`)
     para o usuário recém-criado.
5. No primeiro login, `claude` → `/login` (a parte de autenticação continua manual, por
   segurança).

Sem `ccs_token`, o fluxo acima ainda funciona — só que instala apenas o binário do
Claude Code, sem configuração pessoal (você faria o `restore.sh` manual depois).

## Gerando o `ccs_token` (leia antes de usar)

O token é lido **só** do parâmetro de boot (`/proc/cmdline`) — nunca é salvo em nenhum
arquivo, repositório ou `.git/config` (o script troca a URL do remote assim que clona).
Ainda assim, ele passa pela linha de comando do kernel, que pode ficar registrada em
`/var/log/installer/syslog` do sistema novo ou no buffer do `dmesg` — o script tenta
higienizar isso automaticamente, mas trate como best-effort, não garantia.

Por isso:

1. Gere um **fine-grained personal access token** em
   github.com → Settings → Developer settings → Fine-grained tokens:
   - **Repository access**: só `claude-code-setup` (nenhum outro repo).
   - **Permissions**: `Contents` → **Read-only**. Nada mais.
   - **Expiration**: o mais curto que o GitHub permitir (7 dias, por exemplo) — você só
     precisa dele durante a instalação.
2. Use o token no parâmetro de boot na hora da instalação.
3. **Revogue o token manualmente logo depois** (mesma tela do GitHub), mesmo com a
   expiração curta configurada.

## Conteúdo

- `preseed.cfg` — registra o `late_command`; não mexe em mais nada da instalação.
- `late-command.sh` — roda dentro do sistema novo (via `in-target`) no fim da instalação.
