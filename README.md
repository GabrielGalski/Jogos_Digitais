# Monster Booster

Monster Booster é um roguelike de ação em visão superior que mistura combate bullet hell, exploração de masmorras e construção de combinações com cartas de monstros.

Nox, um pequeno monstro ambicioso, invade os domínios dos Dark Lords para conquistar seus poderes. Seu Booster Shooter transforma as cartas equipadas em ataques e habilidades: cada combinação muda a maneira de enfrentar hordas, elites e chefes.

As cartas têm três funções:

- **Manifestação:** define a forma do ataque.
- **Infusão:** acrescenta consequências ao ataque, ao acerto ou à eliminação.
- **Mutação:** altera habilidades e reações do próprio personagem.

Entre os confrontos, câmaras seguras oferecem espaço para abrir boosters, reorganizar a combinação e negociar cartas com Tin. A coleção faz parte da aventura: descobrir um poder também significa descobrir outra maneira de jogar.

A identidade visual combina pixel art, cenários em vinho e roxo escuro e poderes de cores intensas. O contraste destaca o combate sem abandonar a atmosfera estranha e bem-humorada do mundo.

## Documentação

- [One-page - visão geral do jogo](docs/ONE_PAGE.md)
- [GDD — proposta e regras do jogo](docs/GDD.md)
- [TDD — estrutura técnica](docs/TDD.md)
- [Guia — trabalho no projeto e mapas LDtk](docs/GUIA.md)

## Builds de distribuição

Use o Godot 4.7.1 com os templates da mesma versão. Os [presets de exportação](export_presets.cfg) geram Windows x86-64, Linux x86-64 e WebGL 2 em `builds/`.

| Destino | Preset | Arquivo de entrada |
| --- | --- | --- |
| Windows | `Windows x86_64` | `builds/windows/Monster Booster.exe` |
| Ubuntu 26.04 para PC de 64 bits | `Linux x86_64` | `builds/linux/Monster Booster.x86_64` |
| itch.io | `Web itch.io` | `builds/web/index.html` |

Nos builds de desktop, distribua o executável junto do `Monster Booster.pck` da mesma exportação. Um `.tar.gz` preserva a permissão de execução no Linux. Para o itch.io, compacte os arquivos gerados em `builds/web/` com `index.html` na raiz do ZIP e configure o projeto como HTML5. Teste o build Web via HTTP local antes de usar a prévia do itch.io.

Projeto de Gabriel Galski Machado.
