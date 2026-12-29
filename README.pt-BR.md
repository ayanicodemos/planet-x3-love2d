# Planet X3 — Port para LÖVE2D

<p align="center">
  <a href="README.md">English</a> | <strong>Português (BR)</strong> | <a href="README.ja.md">日本語</a>
</p>

<p align="center">
  <img src="docs/screenshot.png" alt="Planet X3 rodando nativamente no Linux com LÖVE2D" width="760">
</p>

Jogue **Planet X3** — o clássico jogo de estratégia em tempo real (RTS) estilo MS-DOS criado por David Murray (*The 8-Bit Guy*) — direto em uma janela moderna no **Linux, Windows ou macOS**, sem precisar configurar DOSBox!

Este projeto é um port feito a partir da engine open-source ([`px3_ose`](https://github.com/planet-x3/px3_ose)), reescrito para **[LÖVE (Love2D)](https://love2d.org/)**. Ele lê os arquivos originais do jogo diretamente, mantém os gráficos VGA pixelados bem nítidos e ainda sintetiza a trilha sonora clássica de placa de som **AdLib (OPL2)** em tempo real.

> **Aviso sobre os arquivos do jogo:** Assim como na engine open-source original, este repositório traz **apenas o motor do jogo** — ele **não** inclui as imagens, mapas ou músicas da versão comercial do *Planet X3*. Você só precisa copiar esses arquivos da sua própria cópia do jogo (leva menos de um minuto — veja o passo a passo abaixo!).

---

## O que funciona neste port?

- **Área jogável dinâmica (Widescreen)** — Redimensione a janela ou aperte `F11` para ver muito mais do mapa de uma vez! Use a **rodinha do mouse** para dar zoom (1×–4×) ou alterne entre **Dinâmico** e **Clássico 320×200** no menu `ESC`.
- **Suporte completo a mouse + seta pixel art** — Botão esquerdo seleciona unidades e clica direto nos comandos, botão direito move/ataca/cancela e botão do meio arrasta a câmera — tudo com cursor e mira em pixel art no estilo VGA do jogo.
- **9 Modos de Cores Retrô** — Troque ao vivo a qualquer momento (`F2` ou nos menus) entre **VGA 256**, **EGA 16**, **CGA Composite**, **CGA Ciano/Magenta**, **CGA Vermelho/Verde/Amarelo**, **Hercules Verde Fósforo**, **Monitor Âmbar**, **CGA Monocromático** e **Escala de Cinza**.
- **Seletor de som ao vivo** — Troque entre **AdLib (OPL2 FM)**, **Tandy (SN76489)** e **PC Speaker** direto pelos menus, além dos efeitos sonoros originais.
- **Todos os mapas e climas** — Suporte aos 14 mapas (incluindo o mapa bônus *Six Islands*), temas *Grassy*, *Snowy* e *Desert*, e espelhamento horizontal/vertical.
- **Gameplay completo** — Construa sua base, colete minerais, gás e energia, fabrique unidades, faça varreduras de radar, lance mísseis nucleares e enfrente os Protoids.
- **Teclado + Mouse** — Todos os atalhos clássicos do DOS funcionam, e você também pode clicar direto nos menus ou no mapa com o mouse.
- **Saves compatíveis** — Salva e carrega no mesmo formato `SAVEGAME.DAT` da versão original de MS-DOS.

---

## Como jogar (Passo a passo)

### 1. Instale o LÖVE2D
Você só precisa instalar o [LÖVE](https://love2d.org/) (versão 11.4 ou mais recente):

- **Ubuntu / Debian / Linux Mint:**
  ```bash
  sudo apt update && sudo apt install love
  ```
- **Arch Linux / Manjaro:**
  ```bash
  sudo pacman -S love
  ```
- **Fedora:**
  ```bash
  sudo dnf install love
  ```
- **Windows / macOS:** Baixe o instalador em [love2d.org](https://love2d.org/).

### 2. Baixe este projeto
```bash
git clone https://github.com/ayanicodemos/planet-x3-love2d.git
cd planet-x3-love2d
```

### 3. Copie os arquivos do seu Planet X3
Rode o script auxiliar apontando para a pasta onde está a sua cópia do *Planet X3*:
```bash
chmod +x setup_assets.sh
./setup_assets.sh "/caminho/para/seu/Planet X3/PX3"
```
*(Se preferir copiar manualmente, veja a lista de arquivos em [`assets/README.md`](assets/README.md).)*

### 4. Abra o jogo!
```bash
love .
```

---

## Guia rápido de controles

| O que você quer fazer | Como fazer |
|---|---|
| **Mover unidade / cursor** | Setas do teclado (ou clique direto no mapa!) |
| **Selecionar ou mandar uma unidade** | `Enter` (ou clique esquerdo do mouse) |
| **Alternar entre suas unidades** | `Tab`, `+` ou `-` |
| **Alternar entre suas construções** | `PgDn` / `]` ou `PgUp` / `[` |
| **Atalhos rápidos** | `Shift + 0–9` para salvar, `0–9` para ir até a unidade |
| **Atacar** | `Espaço` (ataque automático) ou `M` (mira manual) |
| **Ações do Builder** | `B` Construir, `Z` Demolir, `P` Pegar, `D` Soltar, `W` Muro, `V` Ponte |
| **Produzir unidades (Fábrica / HQ)** | Selecione o prédio e aperte a letra indicada no canto inferior direito |
| **Varredura de Radar** | Selecione o Radar e aperte `M`, `H`, `T` ou `O` |
| **Silo de Míssil** | `B` Montar míssil, `X`/`Y` (+ `Shift`) ajustar alvo, `L` Lançar |
| **Cancelar tarefa atual** | `A` |
| **Menu de Pausa / Salvar / Opções** | `ESC` |
| **Trocar modo de cores retrô** | `F2` (ou `COLOR` nos menus) |
| **Tela cheia** | `F11` |

*Dica: Na tela inicial, as teclas `0` a `9` funcionam como jukebox para ouvir as músicas do jogo!*

---

## Curiosidade técnica

Se você quiser saber como uma engine escrita em Assembly 8086 para MS-DOS foi portada para Lua e LÖVE2D, dê uma olhada em [`ARCHITECTURE.md`](ARCHITECTURE.md).

---

## Créditos e Licença

- **Jogo original e engine open-source (`px3_ose`):** David Murray (8-Bit Productions LLC), Jim Leonard, Alex Semenov (shiru8bit), Benedikt Freisen e contribuidores — [github.com/planet-x3/px3_ose](https://github.com/planet-x3/px3_ose).
- **Compressão ZX7:** Einar Saukas.
- **Licença:** GNU General Public License v2.0 ou posterior ([`COPYING`](COPYING)).
