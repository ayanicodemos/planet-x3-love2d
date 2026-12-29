# Planet X3 (Port para LÖVE2D)

<p align="center">
  <a href="README.md">English</a> | <strong>Português (BR)</strong> | <a href="README.ja.md">日本語</a>
</p>

<p align="center">
  <img src="docs/screenshot.png" alt="Planet X3 rodando no Linux com LÖVE2D" width="760">
</p>

Sempre quis jogar **Planet X3** (o clássico RTS de MS-DOS do *The 8-Bit Guy*) numa janela normal no Linux, Windows ou macOS sem ter que ficar brigando com configuração de DOSBox? Foi exatamente pra isso que esse port nasceu.

Ele foi portado a partir da engine open-source em Assembly 8086 ([`px3_ose`](https://github.com/planet-x3/px3_ose)) para **[LÖVE (Love2D)](https://love2d.org/)**. Lê os arquivos originais do jogo direto da pasta, mantém o pixel art VGA bem nítido e ainda sintetiza o som de AdLib, Tandy e PC Speaker na hora.

> **Aviso rápido sobre os arquivos:** Aqui **não** tem nenhuma arte, mapa ou música da versão comercial do Planet X3. Assim como o `px3_ose`, esse repositório tem só a engine. Você só precisa copiar os arquivos da sua própria cópia do jogo (não entre em pânico, leva uns 30 segundos com o script ali embaixo).

---

## O que tem de legal aqui

* **Mapa dinâmico (Widescreen):** Redimensione a janela ou aperte `F11` pra tela cheia e o campo de jogo cresce pra ocupar o espaço todo (tipo uma TARDIS, maior por dentro). A rodinha do mouse ajusta o zoom de 1× até 4×, e se der saudade do jeitão apertado de 1990, dá pra voltar pro modo clássico `320×200` no menu `ESC`.
* **Mouse de verdade:** Botão esquerdo seleciona unidades e clica direto nos botões de comando, botão direito move/ataca/cancela e botão do meio arrasta a câmera. Até a setinha do mouse e a mira foram feitas em pixel art no estilo do jogo.
* **9 modos de cores retrô:** Aperte `F2` a qualquer hora (ou mude nos menus) pra testar VGA 256, EGA 16, CGA Composite, CGA Ciano/Magenta, CGA Vermelho/Verde/Amarelo, Hercules Verde (modo Matrix instantâneo), Monitor Âmbar, CGA Preto e Branco e Escala de Cinza.
* **Troca de placa de som ao vivo:** Dá pra alternar entre **Win95 Sound** (estéreo encorpado estilo Sound Blaster 16 / OPL3), **MSX Sound** (estilo MoonSound / OPL4 com brilho harmônico e reverb espacial), **AdLib (OPL2)**, **Tandy (SN76489)** e **PC Speaker** direto nos menus e ouvir a diferença na hora.
* **Todos os 14 mapas e climas:** Grama, neve, deserto, espelhamento de mapa e até o mapa bônus *Six Islands*.
* **Save compatível com DOS:** Lê e grava o mesmo `SAVEGAME.DAT` do jogo original.

---

## Como rodar

### 1. Instale o LÖVE2D (11.4+)
* **Ubuntu / Debian / Mint:** `sudo apt update && sudo apt install love`
* **Arch / Manjaro:** `sudo pacman -S love`
* **Fedora:** `sudo dnf install love`
* **Windows / macOS:** Baixe em [love2d.org](https://love2d.org/).

### 2. Baixe o projeto
```bash
git clone https://github.com/ayanicodemos/planet-x3-love2d.git
cd planet-x3-love2d
```

### 3. Copie os arquivos do seu Planet X3
Aponte o script pra pasta `PX3` do seu jogo:
```bash
chmod +x setup_assets.sh
./setup_assets.sh "/caminho/para/seu/Planet X3/PX3"
```
*(Se preferir fazer na mão, a lista certinha está em [`assets/README.md`](assets/README.md).)*

### 4. Só jogar!
```bash
love .
```

---

## Controles

| Ação | Tecla / Mouse |
|---|---|
| Mover unidade / cursor | Setas |
| Selecionar unidade / clicar comando | Botão esquerdo ou `Enter` |
| Mover / atacar inimigo / cancelar | Botão direito |
| Arrastar câmera | Arrastar com botão do meio |
| Zoom (no modo dinâmico) | Rodinha do mouse |
| Trocar de unidade | `Tab`, `+`, `-` |
| Trocar de prédio | `PgDn` (`]`), `PgUp` (`[`) |
| Atalhos rápidos | `Shift + 0–9` salva, `0–9` pula |
| Atirar | `Espaço` (auto) ou `M` (manual) |
| Builder | `B` Construir, `Z` Demolir, `P` Pegar, `D` Soltar, `W` Muro, `V` Ponte |
| Silo de Míssil | `B` Montar, botão direito (ou `X`/`Y`) mirar, `L` Lançar |
| Cancelar tarefa | `A` |
| Trocar modo de cores | `F2` |
| Menu / Pausa | `ESC` |
| Tela cheia | `F11` |

*Curiosidade: apertar `0` a `9` na tela inicial funciona como jukebox pra ouvir a trilha!*

---

## Por baixo dos panos

Se bater curiosidade de como 27 mil linhas de Assembly 8086 viraram Lua, dá uma olhada em [`ARCHITECTURE.md`](ARCHITECTURE.md).

## Créditos e Licença

* Jogo original e engine `px3_ose`: David Murray (8-Bit Productions LLC), Jim Leonard, Alex Semenov (shiru8bit), Benedikt Freisen e contribuidores — [github.com/planet-x3/px3_ose](https://github.com/planet-x3/px3_ose).
* Compressão ZX7: Einar Saukas.
* Licença: **GPL v2 ou posterior** (veja [`COPYING`](COPYING)).
