# Orçamentos e reservas de estoque

## Requisitos solicitados

- Lista administrativa de orçamentos, mais novos primeiro, com pesquisa, filtros, criação, edição e arquivamento; criação e edição compartilham o mesmo formulário.
- Orçamento contém cliente, itens, quantidades, valores e valor de entrega. O cliente escolhe entrega ou retirada. A forma escolhida determina se a entrega compõe o total.
- O operador pode optar por reservar as peças ao cadastrar ou editar. Quando o cliente aprovar, a reserva das peças deve ocorrer automaticamente, a partir do estoque físico da empresa, sem usar o saldo dos revendedores.
- Página acessível por link para aprovação ou recusa, observações e escolha de entrega ou retirada. A recusa exige justificativa. A página mostra as etapas aprovação, pagamento, separação, retirada/envio e recebimento.
- A reserva permanece ativa até que um administrador a cancele; o prazo é um alerta e não provoca liberação automática. O prazo em dias é configurado na página Configurações e contado a partir da data do orçamento. A tabela de orçamentos deve apresentar alerta e contador colorido.
- Após aprovação, o pedido entra na tela de separação, com cards. Ao abrir um card, um operador pode assumir a separação; essa atribuição deve ser atômica para impedir que outro operador a assuma simultaneamente. Ao concluir, ele marca o pedido como pronto.

## Ponto de partida e riscos identificados

- `jd_pdv_reservations` representa uma venda pendente e **não reserva estoque**. Não usar essa tabela como garantia de disponibilidade.
- `jd_pdv_checkout` consulta e altera `products.stock_quantity`, sem descontar as reservas de orçamento. É necessário atualizar o caminho de venda no banco, além da interface.
- Há alterações manuais de estoque e migrações de auditoria pendentes de revisão. Nenhum caminho que reduza saldo físico poderá deixá-lo menor que o saldo reservado. Não aplicar migrações antigas de estoque automaticamente: conferir o estado remoto e o guia de continuidade.
- A coluna Reservado da página Estoque está fixa em zero; deve ser alimentada com dados reais da mesma fonte usada na venda e nas reservas.

## Regras de implementação

1. Manter saldo físico e quantidade reservada separados. Disponível para venda = saldo físico menos reservas ativas; a reserva não é uma saída física nem altera o total acumulado.
2. Atualizações de reservas, aprovação, arquivamento e saída de estoque devem usar transações e bloqueios dos produtos em ordem consistente, com validação de disponibilidade no banco. O PDV e qualquer outro fluxo de saída ou ajuste de saldo devem respeitar a mesma regra para evitar venda dupla.
3. Caso a aprovação não consiga reservar todos os itens, a operação deve falhar integralmente e apresentar indisponibilidade, sem registrar aprovação nem reserva parcial.
4. Reedição de orçamento reservado deve trocar as quantidades reservadas atomicamente. O prazo vencido, arquivamento ou recusa não liberam automaticamente a reserva: o cancelamento deve ser uma ação explícita de administrador. O histórico precisa registrar autor, instante e alterações relevantes.
5. Aprovação, recusa e transições de acompanhamento precisam ser irreversíveis por repetição involuntária e registrar data/hora. O cliente só pode atuar no seu orçamento enquanto este aceitar resposta; preço e itens apresentados devem corresponder à revisão aprovada.
6. Compartilhamento precisa limitar dados retornados, permitir revogação do link e impedir acesso por adivinhação. O acesso de cliente não deve liberar consultas diretas às tabelas administrativas nem acesso a dados de outros clientes. Evitar dados sensíveis desnecessários na página.
7. A barra de etapas deve refletir estados persistidos e não presumir pagamento ou recebimento. Para retirada, o nome da etapa deve refletir a modalidade escolhida.
8. Testar concorrência de duas reservas, venda simultânea à reserva, edição de reserva, aprovação repetida, falta de estoque, recusa sem motivo, invalidação de link e proteção dos dados. Validar migrações em banco de teste antes de qualquer implantação.

## Decisões ainda necessárias

- Como proceder caso, no momento da aprovação, falte estoque. A opção conservadora é não concluir a aprovação e avisar sobre a indisponibilidade.
- Critérios das cores do contador e como tratar mudanças posteriores na configuração de prazo.
- Validade do orçamento, revisão após envio, política para pagamento/etapas e quem pode alterá-las.
- Canal de envio do link: disponibilizar copiar/compartilhar sem disparar mensagens automaticamente.

## Primeira implementação (23/12/2026)

- `202612230002_quotes.sql` cria orçamentos, reservas, aprovação pública e separação; uma proteção no banco impede que o saldo físico seja reduzido abaixo do total reservado. O PDV passa a consultar o disponível. Produtos são bloqueados em ordem ao criar ou alterar reservas, e os saldos não são baixados pela reserva.
- Telas administrativas `/orcamentos` e `/separacao`; a rota pública `/orcamento/:token` não exige login. Alterar um orçamento pendente troca o link; arquivar impede o uso do link. Apenas orçamentos pendentes são editáveis. A resposta aprovada não pode ser refeita; falta de estoque impede aprovação.
- Pagamento, envio/retirada e recebimento são marcados manualmente por administrador. Separação pode ser assumida por um administrador; somente o mesmo usuário pode marcá-la pronta. Cancelar reserva é uma ação explícita e não altera o estoque físico. O processo ainda não registra venda, pagamento financeiro, saída física ou documento fiscal.
- O prazo das configurações é aplicado aos orçamentos existentes com base na data de criação. O contador é verde com mais de 48 horas, amarelo nas últimas 48 horas e vermelho após o vencimento; não cancela reservas.
- As permissões de administração atuais do ERP limitam a separação a níveis 0 e 10. O link só é acessível pelo cliente quando o site estiver publicado em endereço que ele possa acessar; não é enviado automaticamente.
- `npm run test:quotes` testa transações e permissões com PostgreSQL local PGlite; concorrência real entre sessões, navegação e implantação no Supabase ainda precisam de validação. Aplicar as migrações em banco de testes antes do uso operacional, observando a configuração anterior de prazo e as pendências das migrações de estoque.
