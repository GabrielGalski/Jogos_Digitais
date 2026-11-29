# Monster Booster · Plano de decoração da Room_2

A praça do warp central é a referência de escala. As duas graminhas novas do `grass_tileset.png` funcionam bem porque aparecem como detalhes isolados e deixam o piso respirar. O bosque a oeste da praça pode funcionar como um jardim antigo, com um trecho de cerca, uma entrada visível e copas deslocadas em vez de um contorno de árvores igualmente espaçadas.

## Onde usar cada família

| Área | Elementos principais | Como distribuir |
| --- | --- | --- |
| Praça central | Graminhas estáticas, pedras baixas, postes existentes | Conservar a área de chegada livre. Fazer dois pequenos grupos em lados diferentes da praça, com distância irregular e espaço em volta do warp. |
| Jardim a oeste | Árvores atuais, cerca parcial, ruína baixa | Manter o espaço delimitado como na referência. Agrupar copas em dois cantos, deixar uma abertura maior e usar a ruína para mudar o contorno. Colocar um detalhe no fundo do jardim e deixar o acesso legível. |
| Castelo ao norte | Lajes quebradas, fragmentos de alvenaria, marco rúnico | Concentrar os detalhes nos encontros de parede e nas entradas. Preservar o espaço junto às escadas e no interior das arenas. |
| Rio e pontes | Seixos e pedras baixas | Concentrar as pedras perto de uma margem ou de uma saída de ponte. Deixar a linha de água à vista e preservar toda a largura das travessias. |
| Floresta ao sul | Moitas existentes, mato animado, raízes e troncos | Guardar as moitas e o mato animado para a floresta. Fazer manchas com tamanhos diferentes ao lado das copas. Separar as manchas por clareiras e manter abertas as áreas dos pedestais. |
| Covil do dragão | Crosta, pedras escuras e marcas de queimado | Usar os detalhes na aproximação e em segmentos da borda. Manter o centro livre para ler o dragão e os avisos dos ataques. |

## Assets para desenhar

Prioridade é abrir opções com poucas peças. Postes, cercas, árvores, moitas e as duas graminhas estáticas já dão a base.

| Prioridade | Asset | Quantidade e escala sugeridas | Destino principal |
| --- | --- | --- | --- |
| 1 | Laje quebrada e fragmento de ruína | Duas lajes rente ao chão e um fragmento baixo. Base de 16 × 16 ou 32 × 16 px. | Castelo; um fragmento isolado no jardim. |
| 1 | Pedras e seixos | Uma pedrinha isolada e dois grupos irregulares de seixos. Cada peça cabe em 16 × 16 px. | Rio e pontes. Uma variação mais roxa pode entrar perto da praça. |
| 1 | Marco rúnico baixo | Um marco de 16 × 24 ou 16 × 32 px. Duas ou três plaquinhas ou símbolos trocáveis, com leitura à escala do jogo. | Só nas bifurcações em que a direção do portal fica ambígua. |
| 2 | Raiz ou tronco caído | Uma raiz rente ao chão e um tronco curto, até 32 × 16 px na base. | Floresta ao sul. |
| 2 | Pedra chamuscada e rachadura de brasa apagada | Duas peças de chão em 16 × 16. Vinho escuro, cinza e acento quente discreto. | Exclusivas da chegada e da borda do covil. |

Usar fundo transparente e uma base alinhada à grade de 16 px. Para peças altas, deixar a copa ou o topo acima da célula de pé. Lajes, seixos e raízes baixas podem ser pintura de chão. Qualquer peça que funcione como obstáculo deve ter os pés e a silhueta bem definidos para colocar a colisão fora da passagem.

## Ritmo e sinalização

- **Postes guiam até os portais.** Luz quente marca a entrada de um caminho, a saída de uma ponte ou a próxima decisão. Uma sequência longa de postes iguais perde força. Se o próximo destino já estiver claro, deixar o trecho vazio. Usar um marco rúnico só onde houver duas rotas plausíveis. O símbolo do altar ou do warp continua indicando o destino e o estado da interação.
- **Vegetação estática aparece em pontos escolhidos.** Usar uma graminha sozinha ou um grupo de duas a três com deslocamentos diferentes. Deixar um trecho vazio maior entre grupos. Aplicar isso perto do warp e das bordas, sem voltar a preencher o mapa por porcentagem.
- **Mato animado e moitas ficam concentrados no sul.** A pintura atual tem quase metade dos tiles dessas duas famílias fora do sul. Na passada de decoração, começar removendo os excessos fora da floresta e abrir clareiras antes de compor novos grupos no sul.
- **Arestas de combate ficam livres.** Preservar o corredor dos caminhos, escadas e pontes. Manter campo de visão e espaço de esquiva ao redor dos pedestais e do dragão. Os postes entram fora da faixa de passagem.

## Ordem de aplicação

1. Fazer um piloto na praça e no jardim oeste, usando as duas graminhas, árvores atuais e um trecho de cerca. Conferir a leitura na distância real da câmera.
2. Revisar a rota dos postes do warp central até as decisões de caminho. Testar a rota à primeira vista e desenhar o marco rúnico somente onde a luz não resolver a ambiguidade.
3. Reduzir moitas e mato animado fora da floresta. A partir das bordas e das copas já pintadas, compor grupos assimétricos ao sul e deixar o espaço entre eles livre.
4. Aplicar lajes no castelo e seixos no rio. Dar ao covil a sua única família de detalhes queimados. Revisar os percursos em movimento e durante uma horda.
