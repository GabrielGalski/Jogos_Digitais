# Mapeamento de SFX de Nox e das armas

A base sonora é curta e limpa, no mesmo espírito da horda. Cada Manifestação recebe uma assinatura reconhecível pelo timbre e pelo ritmo. O som de dano de Nox informa perda de vida, enquanto o Sino de Ossos e a Centopeia continuam em destaque na mixagem.

## Nox

| Evento | Direção sonora | Ponto de reprodução |
| --- | --- | --- |
| Dash | Rajada seca de ar com uma raspada curta da capa ou do chão. Ataque rápido, grave discreto, final curto para as duas cargas soarem separadas. | Uma vez em `Player.dash_started`. O evento já cobre a rolagem e o avanço do Doppelgänger. Um dash recusado por falta de carga, bloqueio ou recarga fica silencioso. |
| Caminhada | Dois toques leves e secos, alternando peso entre os pés. | O deslocamento voluntário após `move_and_slide()` alimenta a cadência de exploração. Durante hordas, os passos são silenciados e a distância acumulada é zerada. Os passos também cedem espaço aos avisos de elites. Parar a cadência em repouso, dash, knockback, teleporte, pausa ou ao pressionar contra uma parede sem sair do lugar. |
| Dano recebido | Impacto curto, grave macio e um estalo no começo. Textura própria de Nox, sem cauda longa. | `Player.damage_received(amount)` com perda real de vida. Vale para impacto de projétil, contato e queda. Cura, dano bloqueado e invulnerabilidade ficam silenciosos. Se tocar junto de um `hit_player` inimigo, usar o som de Nox como feedback geral. Em elites, deixar a assinatura do inimigo à frente e baixar ou suprimir a camada genérica de Nox. |

O [módulo de áudio](../scripts/audio/nox_audio.gd) pertence ao [kit de gameplay de Nox](../scripts/combat/player_gameplay_kit.gd). Os eventos de dash, avanço a pé e dano vêm do [Player](../scripts/player.gd). O som de passo usa o deslocamento real porque a animação de Nox também pode rodar durante o dash e em outros contextos. [Modelo visual de Nox](../scripts/visual/nox_visual.gd)

## Armas de disparo individual

Cada Manifestação abaixo ganha um som de disparo próprio. Quando uma arma lança vários projéteis no mesmo disparo, a amostra representa a rajada inteira. Dessa forma, cada fragmento tem identidade dentro do som, sem concorrer por uma voz individual.

| Código | Manifestação e emissão | Som principal | Evento adicional sugerido |
| --- | --- | --- | --- |
| M01 | **Gotas de Slime** · gota única | Estalo úmido leve, com soltura elástica e subida curta. | O lançamento já identifica a arma. |
| M02 | **Massa de Slime** · projétil rápido e perfurante | Estalo úmido mais encorpado seguido de uma passagem de ar curta. | Um baque macio apenas na explosão nativa do primeiro impacto. A perfuração seguinte preserva a leitura da horda. |
| M05 | **Fragmentos de Basilisco** · cinco pedras em ângulos variados | Grupo de cliques minerais secos com pequenas diferenças de altura, reunidos num único disparo. | A rajada já carrega a textura dos fragmentos. |
| M06 | **Caçaluz** · clarão perseguidor de curto alcance | Pulso agudo de luz com uma curva ascendente curta. | A curva fica na própria amostra de disparo. A busca por um alvo não precisa de uma voz adicional. |
| M07 | **Coração de Efreeti** · cinco brasas em leque | Pancada curta de ar quente com faíscas agrupadas no final. Precisa soar como uma descarga larga e imediata. | A mesma amostra representa as cinco brasas. |
| M09 | **Prisma Fendido** · cristal que se divide em dois | Toque vítreo curto com corpo mais firme que o clarão do Caçaluz. | Um estalo duplo discreto quando o cristal realmente se divide. Um acerto de perto mantém só o som do disparo. |
| M10 | **Presas Rubras** · duas lâminas que se cruzam | Dois cortes de ar muito próximos, com um ataque mais grave e outro mais fino, reunidos na mesma amostra. | O cruzamento é comunicado pelo ritmo do disparo. |
| M11 | **Brasa em Espiral** · brasas individuais em sequência | Estalo quente, pequeno e agudo, com uma cauda curta. Uma variação leve de altura pode acompanhar a sequência. | Uma reprodução por brasa emitida. O ritmo do jogo forma a rajada. |

O ponto principal é a confirmação de `ManifestationController.fire_once()`, depois de `_emit_projectiles()`. Para um adaptador de áudio, emitir uma vez o código da Manifestação e a posição da boca da arma. `BoosterShooter.shot_fired` já representa a mesma emissão e não carrega o código. Para o M09, o gancho específico é `_emit_split_shards()`. Para o M02, usar `_blast()` para identificar a explosão nativa, pois o sinal genérico de impacto também pode representar contato com parede, perfuração ou ricochete. [Controlador das Manifestações](../scripts/combat/manifestations/manifestation_controller.gd) · [Projétil procedural](../scripts/combat/manifestations/procedural_projectile.gd)

## Armas contínuas

| Código | Manifestação | Entrada | Sustentação | Saída |
| --- | --- | --- | --- | --- |
| M04 | **Olho de Beholder** · feixe preciso | Clique elétrico curto com uma subida fina. | Zumbido liso e focado, baixo, com oscilação discreta. | Corte elétrico seco, como um foco que se apaga. |
| M08 | **Sopro de Dragão** · chama contínua em leque | Ignição quente e mais grave, com um sopro que ganha corpo. | Corrente de ar quente com crepitação espaçada. Manter a intensidade sob controle durante o uso prolongado. | Ar perdendo pressão e duas ou três faíscas curtas. |

Usar a transição do estado `firing` para iniciar e soltar o canal. Uma voz de sustentação por Nox, com entrada e saída curtas. A sustentação para quando o jogador solta o ataque, perde a capacidade de atirar, troca de arma, morre ou abre um menu que suspende o gatilho. Mudanças de alvo, contatos, ricochetes e pulsos de dano mantêm a mesma voz do canal. Tratar também a exclusão direta em `_stop_channel()`, inclusive ao trocar de cena. [Estado do canal](../scripts/combat/manifestations/procedural_channel.gd) · [Controlador das Manifestações](../scripts/combat/manifestations/manifestation_controller.gd)

## Sound Concurrency e mixagem

- **Nox.** Separar passos, dash e dano. Um passo por vez. Um dash novo substitui a cauda do anterior, preservando o ataque dos dois usos. Dano fica acima dos passos e dos efeitos comuns de impacto.
- **Disparos.** Reservar inicialmente duas vozes curtas para disparos de Nox. Quando ambas estiverem ocupadas, cortar a cauda mais antiga para preservar o ataque mais novo. Impactos adicionais de M02 e M09 podem compartilhar uma voz de baixa prioridade, agrupando eventos próximos do mesmo tipo.
- **Contínuos.** Uma sustentação por vez. Os sons de entrada e saída podem compartilhar uma voz curta. Se o jogador reacender o canal rapidamente, iniciar a sustentação nova sem deixar a anterior tocando em paralelo.
- **Horda e elites.** Manter a organização de `HordeSFX` e `EliteSFX`. Separar o áudio do jogador em `NoxSFX` e `WeaponSFX` para ajustar a mixagem. Durante o aviso do Sino ou a aproximação da Centopeia, reduzir primeiro passos, caudas e sustentação de arma. Preservar a identificação do disparo e o feedback de dano. [Controle de vozes da horda](../scripts/audio/horde_audio.gd) · [Buses atuais](../default_bus_layout.tres)
- **Combinações de cartas.** Infusões e mutações preservam a assinatura da arma. Efeitos secundários só ganham voz própria quando houver um evento de gameplay a comunicar, como uma explosão ou um ricochete. A prioridade e a concorrência são verificadas no conjunto completo de três cartas.

## Organização e teste de implementação

| Pasta proposta | Conteúdo |
| --- | --- |
| `assets/audio/player/nox/` | `dash.wav`, `step_01.wav`, `step_02.wav`, `hurt.wav` |
| `assets/audio/weapons/manifestations/<codigo>/` | `fire.wav` para cada arma individual. `first_blast.wav` em M02 e `split.wav` em M09. |
| `assets/audio/weapons/manifestations/m04/` e `m08/` | `start.wav`, `loop.wav` e `release.wav`, com sustentação editada para repetir sem emenda audível. |

Validar primeiro M01 e M05 para comparar um disparo único com uma descarga de cinco projéteis. Em seguida, testar a identificação de M04 e M08 com o gatilho segurado e em trocas rápidas de arma. O teste completo deve incluir dois dashes seguidos, andar contra parede, dano confirmado e bloqueado, pausa com canal ativo e uma horda com Elite. Repetir a checagem no mundo aberto e nas arenas de chefes.

O catálogo atual tem **oito Manifestações de disparo individual e duas contínuas**. O Grito de Banshee (M03) permanece como carta de estudo e fica fora desta primeira produção. [Catálogo de cartas](CARTAS.md) · [Modelos jogáveis](../scripts/cards/card_effect_catalog.gd)
