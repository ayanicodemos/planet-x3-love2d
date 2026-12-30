# Planet X3 (Port para LÖVE2D)

<p align="center">
  <a href="README.md">English</a> | <strong>Português (BR)</strong> | <a href="README.ja.md">日本語</a> | <a href="README.he.md">עברית</a>
</p>

<p align="center">
  <img src="docs/screenshot.png" alt="Tela inicial do Planet X3 no Linux com LÖVE2D" width="100%">
</p>

<p align="center">
  <img src="docs/gameplay.png" alt="Gameplay widescreen do Planet X3 com Fog of War e ícones de ação em pixel art no Linux com LÖVE2D" width="100%">
</p>

Sempre quis jogar **Planet X3** (o clássico RTS de MS-DOS do *The 8-Bit Guy*) numa janela normal no Linux, Windows ou macOS sem ter que ficar brigando com configuração de DOSBox? Foi exatamente pra isso que esse port nasceu.

Ele foi portado a partir da engine open-source em Assembly 8086 ([`px3_ose`](https://github.com/planet-x3/px3_ose)) para **[LÖVE (Love2D)](https://love2d.org/)**. Lê os arquivos originais do jogo direto da pasta, mantém o pixel art VGA bem nítido e ainda sintetiza o som de AdLib, Tandy e PC Speaker na hora.

> **Aviso rápido sobre os arquivos:** Aqui **não** tem nenhuma arte, mapa ou música da versão comercial do Planet X3. Assim como o `px3_ose`, esse repositório tem só a engine. Você só precisa copiar os arquivos da sua própria cópia do jogo (não entre em pânico, leva uns 30 segundos com o script ali embaixo).

---

## O que tem de legal aqui

<p align="center">
  <img src="docs/gameplay-snow.png" alt="Planet X3 no mapa de neve com Fog of War, Fighter Jet e barra de ícones em pixel art" width="100%">
</p>

* **Mapa dinâmico & câmera livre de RTS:** Redimensione a janela ou aperte `F11` pra tela cheia e o mapa cresce pra ocupar a tela toda (tipo uma TARDIS, maior por dentro). Role a câmera pelas **bordas da tela**, arrastando o **botão do meio** ou clicando/arrastando no **minimapa ao vivo** (`N` liga/desliga, `C` centraliza na unidade). Rodinha do mouse ajusta o zoom de 1× até 4×, e dá pra voltar pro clássico `320×200` no menu `ESC`.
* **Mouse RTS completo, barra de ícones + Auto-Ataque + Auto-Coleta + A\*:** Botão esquerdo seleciona ou **arrasta uma caixa** pra comandar um pelotão; botão direito move, **persegue e ataca inimigos automaticamente**, manda o **Builder coletar cristais/pedras sozinho pro Smelter** (esperando abrir vaga quando enche!) ou define **Rally Point** na Fábrica/HQ. No modo Modern, o painel de comandos vira uma **grade 4×2 de ícones em pixel art** (sprites reais das unidades/prédios + ícones de ação, contador de fila e tooltip de custo ao passar o mouse). Aperte `J` (ou clique na caixa de informações) pra pular direto pro alerta de ataque!
* **9 modos de cores retrô + Shader CRT configurável:** Aperte `F2` a qualquer hora pra testar VGA 256, EGA 16, CGA Composite, CGA CMY/RGY, Hercules Verde (modo Matrix instantâneo), Monitor Âmbar, CGA P&B ou Escala de Cinza — e `F3` para ativar o **shader CRT estilo Balatro** (curvatura de tubo, scanlines, máscara RGB, aberração cromática, brilho fósforo/bloom, vinheta e cintilação 60Hz), com controle individual de cada efeito na aba **Shader CRT** das Configurações.
* **5 modos de som ao vivo + volumes separados:** Alterne entre **Win95 Sound** (estéreo estilo Sound Blaster 16 / OPL3), **MSX Sound** (estilo MoonSound / OPL4 com brilho harmônico e reverb), **AdLib (OPL2)**, **Tandy (SN76489)** e **PC Speaker** nos menus, com volume independente pra Música/SFX e preferências salvas automaticamente.
* **4 idiomas (EN / PT-BR / JA / HE) + Manual de Campo Ilustrado:** Troque o idioma na hora pelas bandeiras no topo do Menu Principal ou nas Configurações — com **layout RTL completo em hebraico**, fontes pixeladas para japonês e hebraico no HUD, Manual de Campo ilustrado usando os sprites reais do jogo e menu `ESC` em HD.
* **Multiplayer de 2 a 4 Jogadores (LAN + Internet) & Protoids jogáveis:** Jogue **PvP FFA**, **PvP 2v2** ou **Co-op** de **Humanos ou Protoids**, com descoberta automática na LAN, IP direto e **Room ID de 6 dígitos** via Cloudflare Workers Relay gratuito ([`relay/`](relay/README.md)) sem precisar abrir portas. Spawns balanceados para 2–4 jogadores com campos de minérios e Gas Vents equivalentes, cores de time, Fog of War independente, chat no lobby e regras travadas pelo Host.
* **Menus Dinâmicos em HD + Seletor Visual de Mapas:** No modo Modern, os menus rodam na resolução nativa da tela com fontes nítidas, **Seletor de Mapas em 2 colunas com preview tático ao vivo** gerado direto dos arquivos `.MAP` e Lobby 4P completo (suporta fundo HD opcional em `assets/menu_hd.png`; no modo Classic o menu `320×200` do DOS continua intacto).
* **Fog of War, Caça (Fighter Jet) e Fila de Produção:** **Névoa de Guerra** opcional (deixa o Scout e o Radar muito úteis!), **Fighter Jets** construídos em Fábricas longe da água (voam sobre rios e montanhas!), **fila de criação de unidades** na Fábrica e HQ, barrinhas de progresso no mapa e velocidade **1×/1.5×/2×** (`F4`).
* **Todos os 14 mapas e climas:** Grama, neve, deserto, espelhamento de mapa e até o mapa bônus *Six Islands*.
* **Save compatível com DOS:** Lê e grava o mesmo `SAVEGAME.DAT` do jogo original.

---

## Como rodar

### 1. Instale o LÖVE2D (11.4+)
* **Ubuntu / Debian / Mint:** `sudo apt update && sudo apt install love`
* **Arch / Manjaro:** `sudo pacman -S love`
* **Fedora:** `sudo dnf install love`
* **Windows / macOS:** Baixe em [love2d.org](https://love2d.org/).

### 2. Baixe o `.love` pronto (ou clone o repositório)
* **Jeito mais fácil:** Baixe o `planet-x3-love2d.love` na aba [Releases](https://github.com/ayanicodemos/planet-x3-love2d/releases) e rode `love planet-x3-love2d.love` — na primeira vez ele cria a pasta `assets/` sozinho e deixa você apertar `O` pra abrir ela na hora!
* **Ou pelo código-fonte:**
  ```bash
  git clone https://github.com/ayanicodemos/planet-x3-love2d.git
  cd planet-x3-love2d
  ```
  *(Você também pode gerar o `.love` quando quiser rodando `./build_love.sh`.)*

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
| Mover câmera (Modern) / Andar com unidade (Classic) | Setas (ou bordas / botão do meio / minimapa no Modern) |
| Trocar controles Modern / Classic | `CTRL` em `GAME SETTINGS...` ou no menu `ESC` |
| Selecionar / caixa de grupo / clicar comando | Botão esquerdo ou arrastar (ou `Enter`) |
| Mover grupo / atacar inimigo / cancelar | Botão direito |
| Mover câmera | Bordas da tela, botão do meio ou minimapa |
| Centralizar câmera / mostrar minimapa | `C` / `N` |
| Zoom (no modo dinâmico) | Rodinha do mouse |
| Trocar de unidade | `Tab`, `+`, `-` |
| Trocar de prédio | `PgDn` (`]`), `PgUp` (`[`) |
| Atalhos rápidos | `Shift + 0–9` salva, `0–9` pula |
| Atirar | `Espaço` (auto) ou `M` (manual) |
| Builder | `B` Construir, `Z` Demolir, `P` Pegar, `D` Soltar, `W` Muro, `V` Ponte |
| Silo de Míssil | `B` Montar, botão direito (ou `X`/`Y`) mirar, `L` Lançar |
| Cancelar tarefa | `A` |
| Trocar modo de cores / Scanlines CRT | `F2` / `F3` |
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
