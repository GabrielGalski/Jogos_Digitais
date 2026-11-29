# Balanceamento inicial de cartas

## Papel de cada raridade

| Raridade | Papel em combate | Critério inicial de teste |
| --- | --- | --- |
| Normal | Dano e controle pontuais. Uma combinação de normais deve conseguir vencer a horda mantendo o jogador em movimento. | Usar como referência o tempo até o primeiro abate, abates aos 20 s e aos 40 s e a vida consumida. |
| Rara | Mais frequência, área, controle ou pressão dirigida. O jogador deve reconhecer quando a carta entrou em ação. | Trocar uma carta por vez. Buscar 15–30% mais abates aos 20 s nas raras ofensivas ou 15–30% menos dano recebido nas defensivas. Ganância é medida pelo tempo médio até a recompensa. |
| Lendária | Efeito que muda como Nox joga. Exemplos incluem manter pressão com uma aliada autônoma ou converter abates em três ataques de área. | Buscar um ganho claro na função da carta. Testar poder em grupo e contra chefe separadamente, incluindo combinações de três cartas fortes. |

Os percentuais acima são alvos para começar a comparar combinações. Repetir com o mesmo altar, sementes equivalentes e a mesma Manifestação na primeira rodada. Depois cruzar cada infusão com tiro simples, multitiro, perfuração, feixe e sopro. Registrar também quantas vezes cada efeito ativou e quantos alvos confirmou. As métricas aos 20 s ajudam a diferenciar as cartas mesmo quando a horda termina por tempo.

## Configuração inicial

| Carta | Valor inicial |
| --- | --- |
| Núcleos de Eletricidade, Fogo e Gelo | Recargas de 2,5 s, 1,25 s e 3,8 s. Raios e descarga mais largos, fumaça maior atrás do inimigo, espinhos maiores e marca de congelamento mais visível. |
| Mandrágora | F repele inimigos comuns na área, atordoa por 0,5 s e exibe um impacto branco translúcido. Recarga de 2,5 s. |
| Manto do Crepúsculo | F arma um bloqueio completo. A recarga de 7 s começa quando o golpe é absorvido. |
| Bater de Asas Carmesim | O dash causa uma explosão de vento à frente de Nox. A explosão causa dano em área uma vez por alvo e empurra os inimigos menores. |
| Caçaluz | Alcance dobrado e cadência +0,25%. |
| Chão Carnívoro, Ovo de Slaad, Pulso Carmesim e Acúmulo Ígneo | Mordida a cada 1,5 s quando há alvo, Slaad a cada 2 s, Pulso carrega com seis acertos, Acúmulo descarrega em três. |
| Espada do Herói | Caça alvos mais distantes, aproxima-se e golpeia mais rápido. Retoma a busca perto de onde terminou o último ataque. |
| Meteoro de Dragão | Três quedas espaçadas por ativação, com prioridade para alvos distintos. Recarga de 4,5 s. |
| Essência de Quimera | +25% de cadência. O disparo restaurador recupera 4% da vida máxima em um acerto confirmado, com intervalo mínimo de 0,8 s entre curas. |

## Distribuição por booster

| Booster | Normais | Raras | Lendárias |
| --- | ---: | ---: | --- |
| Monster Booster Vol. 1 | 3 | 2 | Doppelgänger |
| Monster Booster Vol. 2 | 3 | 2 | Espada do Herói |
| Monster Booster Vol. 3 | 3 | 2 | Essência de Quimera |
| Elementais de Calimshan | 2 | 3 | Convergência Primordial |
| Vampiro | 3 | 2 | Cortejo da Meia-Noite |
| Dragão | 2 | 2 | Meteoro de Dragão e Sopro de Dragão |

Os boosters mantêm 20% de chance de lendária na última posição. As sete lendárias representam 19,4% das 36 cartas. A primeira rodada de testes vai indicar se existe espaço para uma faixa intermediária.

## Estudo de barras de vida e números de dano

**Inimigos comuns.** Mostrar uma barra estreita sobre a silhueta a partir do primeiro dano confirmado. Mantê-la visível por cerca de 1 s após o último acerto e atualizar só quando a vida mudar. Durante hordas, limitar as barras simultâneas e priorizar alvos recentes próximos de Nox ou da mira.

**Elites.** Usar uma barra um pouco mais larga enquanto a elite estiver em combate e na tela. Para a centopeia, mostrar a vida do segmento em foco ou uma barra segmentada no corpo principal. Manter a barra principal de chefes no HUD.

**Floating Damage Numbers (FDN).** Exibir a vida efetivamente removida em cada acerto confirmado. Somar pellets, pulsos de feixe, veneno e explosões que acertarem o mesmo alvo em uma janela de 100–150 ms. Subir levemente por 0,45 s e desaparecer com contorno escuro. Branco para impacto comum, amarelo para um golpe de destaque e uma cor elemental somente quando ajudar a identificar a fonte. Deixar números e barras em opções independentes.

O ponto de partida técnico é concentrar a apresentação no evento de dano confirmado em combate. Capturar vida antes e depois do golpe, incluindo excesso no último acerto, e reutilizar um conjunto pequeno de rótulos e barras. Medir legibilidade e tempo de quadro com Efreeti, Sopro de Dragão, Quimera e três meteoros durante uma horda cheia.
