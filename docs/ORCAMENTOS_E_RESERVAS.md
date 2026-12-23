# Orçamentos e reservas de estoque

## Requisitos solicitados

- Lista administrativa de orçamentos, mais novos primeiro, com pesquisa, filtros, criação, edição e arquivamento; criação e edição compartilham o mesmo formulário.
- Orçamento contém cliente, itens, quantidades, valores e valor de entrega. O cliente escolhe entrega ou retirada. A forma escolhida determina se a entrega compõe o total.
- O operador pode optar por reservar as peças ao cadastrar ou editar. Quando o cliente aprovar, a reserva das peças deve ocorrer automaticamente, a partir do estoque físico da empresa, sem usar o saldo dos revendedores.
- Página acessível por link para aprovação ou recusa, observações e escolha de entrega ou retirada. A recusa exige justificativa. A página mostra as etapas aprovação, pagamento, separação, retirada/envio e recebimento.

## Ponto de partida e riscos identificados

- `jd_pdv_reservations` representa uma venda pendente e **não reserva estoque**. Não usar essa tabela como garantia de disponibilidade.
- `jd_pdv_checkout` consulta e altera `products.stock_quantity`, sem descontar as reservas de orçamento. É necessário atualizar o caminho de venda no banco, além da interface.
- Há alterações manuais de estoque e migrações de auditoria pendentes de revisão. Nenhum caminho que reduza saldo físico poderá deixá-lo menor que o saldo reservado. Não aplicar migrações antigas de estoque automaticamente: conferir o estado remoto e o guia de continuidade.
- A coluna Reservado da página Estoque está fixa em zero; deve ser alimentada com dados reais da mesma fonte usada na venda e nas reservas.

## Regras de implementação

1. Manter saldo físico e quantidade reservada separados. Disponível para venda = saldo físico menos reservas ativas; a reserva não é uma saída física nem altera o total acumulado.
2. Atualizações de reservas, aprovação, arquivamento e saída de estoque devem usar transações e bloqueios dos produtos em ordem consistente, com validação de disponibilidade no banco. O PDV e qualquer outro fluxo de saída ou ajuste de saldo devem respeitar a mesma regra para evitar venda dupla.
3. Caso a aprovação não consiga reservar todos os itens, a operação deve falhar integralmente e apresentar indisponibilidade, sem registrar aprovação nem reserva parcial.
4. Reedição de orçamento reservado deve trocar as quantidades reservadas atomicamente. Arquivamento, recusa e eventual cancelamento devem liberar a reserva conforme o estado. O histórico precisa registrar autor, instante e alterações relevantes.
5. Aprovação, recusa e transições de acompanhamento precisam ser irreversíveis por repetição involuntária e registrar data/hora. O cliente só pode atuar no seu orçamento enquanto este aceitar resposta; preço e itens apresentados devem corresponder à revisão aprovada.
6. Compartilhamento precisa limitar dados retornados, permitir revogação do link e impedir acesso por adivinhação. O acesso de cliente não deve liberar consultas diretas às tabelas administrativas nem acesso a dados de outros clientes. Evitar dados sensíveis desnecessários na página.
7. A barra de etapas deve refletir estados persistidos e não presumir pagamento ou recebimento. Para retirada, o nome da etapa deve refletir a modalidade escolhida.
8. Testar concorrência de duas reservas, venda simultânea à reserva, edição de reserva, aprovação repetida, falta de estoque, recusa sem motivo, invalidação de link e proteção dos dados. Validar migrações em banco de teste antes de qualquer implantação.

## Decisões ainda necessárias

- Prazo de reserva antes da aprovação e regra de expiração/liberação automática.
- Como proceder caso, no momento da aprovação, falte estoque. A opção conservadora é não concluir a aprovação e avisar sobre a indisponibilidade.
- Validade do orçamento, revisão após envio, política para pagamento/etapas e quem pode alterá-las.
- Canal de envio do link: disponibilizar copiar/compartilhar sem disparar mensagens automaticamente.

Este documento descreve trabalho ainda não implementado; não indica que as reservas do sistema estão operacionais.
