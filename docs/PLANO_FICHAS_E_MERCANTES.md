# Fichas e mercantes de Monster Booster

## Fichas

As fichas entram no saldo ao concluir a primeira conversa com cada mímico, vencer hordas, derrotar chefes ou vender cartas para Tun. Compras em Tan e Ton gastam o saldo. As recompensas de combate entram direto na carteira.

| Origem | Recompensa | Quando creditar |
| --- | --- | --- |
| Primeira conversa concluída com Tin, Tan, Ton ou Tun | 1 ficha por mímico, até 4 | Ao concluir a apresentação e receber a despedida ou continuar para a oferta. Voltar a falar com ele conserva o crédito anterior. |
| Horda concluída | 50% de chance de receber 1 a 3 fichas, com resultado uniforme entre 1, 2 e 3 quando houver recompensa | Um sorteio por vitória válida, inclusive nas novas rodadas do altar. A abertura do booster e a recompensa de fichas são independentes. |
| Chefe derrotado | 3 fichas | Uma vez por derrota válida de Asterion, Golem Elemental, Vampiro e Dragão. Elites fazem parte da recompensa da horda. |
| Carta vendida a Tun | Preço da oferta | Ao confirmar a venda com sucesso. |

A média é de uma ficha por horda concluída a longo prazo. A derrota de um chefe concede três fichas assim que o combate registra a vitória, independentemente do resgate do booster.

## HUD e sprites

A carteira fica **no canto superior direito**. Ela aparece ao receber a primeira ficha e continua visível quando o saldo volta a zero. A pilha aparece com 50% do tamanho original, com o aviso de ganho ou gasto alinhado logo abaixo. A interface usa a fonte do HUD, filtro nearest e alinhamento pela base das quatro imagens.

| Saldo ou evento | Sprite em `assets/coins` | Uso |
| --- | --- | --- |
| 0, depois da primeira aquisição | `coin1.png` | Usar a moeda apagada com o número 0. |
| 1 | `coin1.png` | Mostrar o saldo ao lado. |
| 2 | `coin2.png` | Mostrar o saldo ao lado. |
| 3 ou 4 | `coin34.png` | Mostrar o saldo ao lado. |
| 5 ou mais | `coin5plus.png` | Mostrar o valor real mesmo acima de 5. |
| Saldo aumentou | `plus1.png` | Piscar abaixo da pilha com o ganho real. |
| Saldo diminuiu | `minus2.png` | Piscar abaixo da pilha com o gasto real. |

As pilhas têm quadro de **32 × 48 px**, com a base no mesmo Y. Os avisos têm **16 × 16 px** e ambos trazem um numeral fixo de um. Extrair o sinal nas colunas **3–7** de cada sprite e compor o valor ao lado com a fonte do HUD. Exibir, por exemplo, **+3** ou **−17**. Manter o flash breve, com dois pulsos e duração total de cerca de 0,7 s. Se vários créditos do mesmo tipo chegarem juntos, somar os valores antes de mostrar. Compras e vendas têm confirmação no diálogo e o aviso aparece no HUD quando o jogador retorna à cena.

[Sprites das fichas](../assets/coins/) · [HUD atual](../scenes/ui/player_life_hud.tscn) · [Avisos na base da tela](../scripts/cards/card_effect_controller.gd)

## Os quatro mímicos

| Mímico | Papel | Região sugerida | Tema de conversa |
| --- | --- | --- | --- |
| Tin | Guia da praça | Praça do warp central | Caminhos, comandos, outros mercantes, próximo altar pendente e portal do Vampiro após as seis vitórias. |
| Tan | Presentes e venda de boosters dos Dark Lords | Sul da floresta, entre os dois altares da esquerda | As clareiras e os altares da floresta. |
| Ton | Vende cartas avulsas | Lado direito do rio, entre as duas pontes e os dois altares | A travessia e o altar sul que libera o acesso ao Golem. |
| Tun | Compra cartas da coleção de Nox | Ao norte da praça, entre os altares do castelo | Os dois altares do castelo e o portal do Vampiro. |

Tan, Ton e Tun estão na paleta de entidades da camada `GameplayAreas`, em `Room_2` do LDtk. Cada um aparece em jogo na posição escolhida no editor. Tin conserva sua entidade existente e a função de guia. Cada mercante tem um ID estável, região e IDs dos altares de referência. Mudanças de posição preservam a apresentação e o estoque. Os três reaproveitam os sprites, a iluminação e a colisão do modelo de Tin, com uma tonalidade e um som de fala próprios por mercante.

Compartilhar o prompt **E**, a caixa de diálogo, os sons de fala e a suspensão do disparo. Cada mercante oferece **Altares desta região** e usa o estado real dos encontros para descrever pendências, vitórias e retornos. As direções seguem caminhos e pontes. A rodada de comércio pode acabar sem encerrar a conversa, permitindo voltar ao assunto dos altares.

[Interação de Tin](../scripts/dungeon/tin_merchant.gd) · [Diálogos e navegação regional](../scripts/dungeon/tin_dialogue.gd) · [Sprites atuais](../assets/merchant/)

## Tan · Boosters Dark Lords

Na primeira conversa, Tan dá **um booster aleatório** entre Dragão, Elementais de Calimshan e Vampiro, com chances iguais. A ficha da apresentação também é concedida. Registrar o booster como pendente antes de exibir o botão de abertura. **Abrir agora** encerra o diálogo e abre exatamente esse booster no visualizador usado pelos altares. **Abrir depois** guarda o mesmo pacote na fila de abertura. O presente é gratuito e as cartas entram na coleção quando a abertura for confirmada.

> “Esse aqui é seu. Vai lá, abre aí pra gente ver o que sai.”

Ao voltar da abertura, ou na conversa seguinte:

> “Gostou do presente? Tenho mais desses. Dá uma olhada no que eu trouxe hoje.”

| Produto | Preço em fichas |
| --- | ---: |
| Booster dos Elementais de Calimshan ou do Vampiro | 10–20 |
| Booster do Dragão | 15–20 |

Tan oferece um booster por vez e renova set e preço a cada **30 minutos**. Evitar a repetição imediata de set e preço quando houver alternativas. Cada oferta pode ser comprada uma vez. Após a venda, mostrar o tempo restante até a reposição. Sorteio, preço e compra ficam registrados no perfil para manter a oferta ao mudar de cena ou reabrir o jogo. O catálogo já restringe cada booster às cartas do próprio set e controla a raridade de abertura.

[Catálogo e sorteio dos boosters](../scripts/cards/card_effect_catalog.gd) · [Abertura e coleção](../scripts/cards/booster_rewards.gd)

## Ton · Venda de cartas avulsas

O estoque proposto tem **quatro cartas por ciclo**. Três vêm dos volumes iniciais, uma por volume, e a quarta vem de um dos três Dark Lords. A descrição reúne «3 em estoque» e «3 iniciais mais 1 Dark Lords». A divisão por sets foi usada para fechar essa primeira versão. Sugerido usar o mesmo ciclo de **30 minutos** de Tan e Tun para renovar o estoque. A carta comprada fica marcada como vendida até a próxima renovação.

| Raridade | Preço em fichas |
| --- | ---: |
| Normal | 3–5 |
| Rara | 5–10 |
| Lendária | 15–20 |

Cada oferta mostra carta, set, raridade, preço, quantidade possuída e saldo após a compra. O sorteio usa o catálogo jogável de cada set. Compras podem acrescentar duplicatas. Ao confirmar, debitar as fichas e acrescentar a cópia em uma única operação.

> “Hoje eu trouxe uma de cada volume e uma de um Dark Lord. Quer ver o preço de alguma?”

## Tun · Compra de cartas de Nox

Tun sorteia até **três cartas distintas que o jogador possui**. A cada 30 minutos ele troca a lista de cartas que procura por outra seleção feita a partir da coleção naquele momento. Se houver menos de três cartas elegíveis, apresenta a quantidade disponível. O preço sorteado fica fixo durante o ciclo. Cada oferta compra **uma cópia**.

| Raridade da carta oferecida | Tun paga em fichas |
| --- | ---: |
| Normal | 1–3 |
| Rara | 3–6 |
| Lendária | 10–15 |

> “Você tem 3 de Casca Estilhaçante. Pago 2 fichas por uma e você fica com 2.”

Para a última cópia, pedir uma confirmação específica:

> “É a sua única cópia. Se vender, vai ficar com zero. Quer mesmo fechar?”

Se a última cópia estiver equipada, apresentar também o aviso de que o slot ficará vazio após a venda. Como o livro hoje reconhece algumas cartas iniciais por regra própria, unificar primeiro a posse do livro, do equipamento e da carteira de cartas. A migração deve registrar as cópias iniciais uma única vez e permitir que a quantidade chegue a zero quando o jogador as vender.

## Estado e gravação

Usar um serviço compartilhado para carteira, catálogo de ofertas e transações. Aproveitar o perfil que já guarda a coleção e os boosters pendentes para que saldo, estoque e posse sejam gravados juntos. Perfis antigos começam com zero fichas, HUD oculto e apresentações comerciais pendentes. Manter o progresso de altares com a regra atual da sessão.

| Dado persistente | Conteúdo |
| --- | --- |
| Carteira | Saldo inteiro e se Nox já ganhou alguma ficha. |
| Mercante | Apresentação concluída, ficha entregue e, em Tan, ID do booster dado. |
| Oferta | ID, mercante, ciclo, mercadoria ou carta, preço e estado. |
| Ciclo comercial | Momento da próxima renovação e ofertas daquele ciclo. Usar 30 minutos corridos como ponto de partida. Ao reabrir o jogo, renovar apenas se o ciclo tiver vencido. |
| Recompensa | ID da vitória ou da transação que gerou o crédito, para impedir créditos duplicados por sinais repetidos. |

**Fluxo de uma oferta** · Disponível → revisão → confirmação → concluída. Na confirmação, conferir se a oferta ainda é a mesma, se está no prazo, se o preço confere e se há saldo ou cópia suficiente. Uma mudança de quantidade que transformou a oferta em venda da última cópia exige nova confirmação. Ao aceitar duas vezes, a segunda chamada encontra a oferta concluída.

Se Tun verificar que a carta já saiu da coleção, marcar a oferta como indisponível, atualizar a tela e responder:

> “Essa carta não está mais no seu fichário. Achou que eu não ia conferir?”

Cancelar a operação e conservar saldo e inventário nesse caso. Se a oferta só venceu, informar a renovação do catálogo. Ao confirmar uma compra ou venda válida, gravar saldo, coleção, fila de boosters e estado da oferta juntos, depois atualizar o HUD e o feedback. Se a gravação falhar, manter o estado anterior e permitir tentar novamente.

### Integração com as vitórias

- Para hordas, creditar ao confirmar uma vitória válida do encontro ou pedestal, uma vez por rodada. Usar o evento de combate real para distinguir vitórias de atalhos, restauração de estado e repetição do sinal.
- Para Asterion, Golem Elemental, Vampiro e Dragão, creditar no evento que já confirma a derrota do chefe. Usar o identificador da luta para impedir dupla entrega. O Dragão continua com um booster por derrota. As fichas são um crédito separado.
- Para Tan, estender a abertura dos pendentes para aceitar o ID específico do presente. A opção **Abrir agora** precisa funcionar mesmo que já existam outros boosters na fila. Ao adiar ou sair antes de confirmar a abertura, manter o pacote disponível. Ao confirmar, acrescentar as cartas e retirar o pacote da fila em uma gravação.

### Verificação antes de integrar

1. Conferir a carteira oculta em perfil novo, os quatro sprites nas viradas de saldo, zero após a primeira compra e avisos com valores de dois dígitos.
2. Confirmar uma ficha por primeira conversa, inclusive ao falar novamente e reabrir o jogo. Tan entrega exatamente um presente. Testar **Abrir agora** com a fila já ocupada e **Abrir depois** após recarregar.
3. Conferir os limites de preço, o estoque de Ton por set, o preço mínimo do Dragão e a renovação aos 30 minutos sem re-sorteio ao reabrir diálogo ou jogo.
4. Confirmar a proteção contra gasto sem saldo, dupla confirmação, venda da última cópia, oferta vencida e carta que saiu da coleção entre revisão e confirmação.
5. Simular vitórias com semente conhecida para verificar os 50% das hordas, os ganhos de 1–3 e as três fichas por chefe. Repetir sinais e recarregar a cena para conferir a entrega única.
6. Revisar a carteira junto aos atalhos e avisos atuais, em mais de uma resolução, e conferir os diálogos de rota quando um altar já venceu e está pronto para ser repetido.
