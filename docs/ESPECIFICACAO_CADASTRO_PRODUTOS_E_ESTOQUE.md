# Cadastro de Produtos e Estoque — JD Ferragens

## 1. Objetivo e princípio

Esta especificação define o cadastro de produtos da JD Ferragens, tomando como referência os princípios consolidados no sistema Scaglioni Joias: catálogo centralizado, estoque físico separado do estoque em posse de revendedores, histórico auditável de movimentações, importação com prévia e regras que não permitem saldo inconsistente.

A JD trabalha com ferragens para móveis, em que medida, força, cor, acabamento, unidade de venda e embalagem alteram o item comercializado. Portanto, **cada registro de produto é um SKU vendável e controlável em estoque**. Uma corrediça 450 mm vendida em par, por exemplo, não pode compartilhar estoque com a mesma corrediça de 400 mm ou com uma unidade avulsa.

O cadastro não terá um campo livre e definitivo de nome. O sistema gerará o nome de exibição a partir da estrutura cadastrada e preservará a descrição original de origem para auditoria.

## 2. Fontes e premissas já identificadas

O arquivo-base atual é:

`outputs/jd-ferragens-categorias/Produtos_para_importacao.csv`

Ele usa separador `;` e contém as colunas:

| Coluna | Uso no sistema |
|---|---|
| `codigo_produto` | Código interno legado; identificador inicial único do produto. |
| `ncm` | Classificação fiscal do produto. |
| `categoria` | Grupo principal do catálogo. |
| `subcategoria` | Grupo dependente da categoria. |
| `descricao` | Complemento técnico/comercial do produto. |
| `forca_n` | Força, armazenada como número e exibida em N. |
| `medida_mm` | Medida principal, armazenada como número e exibida em mm. |
| `cor` | Cor do item. |
| `acabamento` | Acabamento do item. |
| `unidade` | Unidade comercial, como Unidade, Par, Kit ou Caixa. |
| `descricao_original` | Texto legado preservado para conferência e rastreabilidade. |

O arquivo contém categorias como Dobradiças, Corrediças, Pistão a gás, Suportes, Parafusos, Rodízios, Químicos e Cabideiros. Ele também mostra que a embalagem pode fazer parte da descrição, por exemplo `cx/1.000`. Isso não deve ser perdido.

## 3. Modelo de produto

### 3.1 Identificação

Campos obrigatórios no cadastro manual:

- **Código do produto**: código interno único. No primeiro carregamento, será o `codigo_produto` do CSV.
- **Categoria** e **subcategoria**.
- **Descrição técnica/comercial**.
- **Unidade de venda**.
- **Status**: ativo ou inativo.

Campos opcionais, mas estruturados:

- NCM;
- marca;
- força em N;
- medida principal em mm;
- cor;
- acabamento;
- quantidade por embalagem;
- unidade da embalagem (ex.: peças);
- código de barras;
- observações internas;
- imagens e documentos técnicos.

A descrição original do CSV será salva em `descricao_origem`, somente para consulta. Ela não substitui os campos estruturados.

### 3.2 Nome gerado

O nome exibido deve ser formado automaticamente com os dados preenchidos, ignorando campos vazios e sem criar separadores extras.

Estrutura recomendada:

`Categoria | Subcategoria | Descrição | Força | Medida | Cor | Acabamento | Unidade`

Exemplos extraídos do catálogo atual:

- `Pistão a gás | Com amortecedor | ST.2211 JD | 80N`
- `Corrediças | Telescópica comum | H42 HD | 450mm | Par`
- `Dobradiças | Reta | Calço duplo click 110 graus CH.3339 JD | 35mm`
- `Parafusos | Chipboard | 3,5 x 16 | Caixa (1.000 peças)`

O nome gerado poderá ser ajustado no futuro por regra de categoria, mas a composição estruturada será preservada.

### 3.3 Unidade de venda e embalagem

A unidade representa **como o estoque é controlado e vendido**:

- Unidade;
- Par;
- Kit;
- Caixa;
- Barra;
- outra unidade administrável.

`quantidade_por_embalagem` deve ser diferente de estoque. Exemplo: uma caixa de 1.000 parafusos é **1 unidade de estoque vendável** quando a unidade de venda for Caixa, e o campo adicional registra que ela contém 1.000 peças.

Não converter automaticamente caixas em unidades. Toda conversão futura exigirá uma regra explícita de composição/desmembramento.

### 3.4 Fotos e documentos

Seguindo a referência da Scaglioni:

- múltiplas imagens por produto;
- uma imagem principal;
- documentos técnicos, ficha, catálogo ou manual;
- imagens e documentos independentes do saldo de estoque;
- upload com validação de formato e tamanho;
- remoção lógica/auditável quando necessário.

## 4. Cadastro de opções administráveis

Categorias e atributos não serão texto livre recorrente. Haverá uma administração de opções para:

- categorias;
- subcategorias vinculadas à categoria;
- unidades de venda;
- cores;
- acabamentos;
- marcas;
- unidades de embalagem;
- atributos adicionais que se tornarem recorrentes.

Toda opção terá: nome, identificador, status ativo/inativo, ordem e datas de criação/alteração. Opções inativadas não aparecem em novos cadastros, mas permanecem nos itens existentes.

A subcategoria só poderá ser escolhida após a categoria e deverá ser filtrada por ela.

## 5. Estoque: regra central

O produto deve possuir saldo por local de guarda, nunca apenas um número geral editável.

Indicadores exibidos no produto:

| Indicador | Regra |
|---|---|
| Estoque físico | Quantidade disponível no depósito/loja principal. |
| Com revendedores | Soma das quantidades sob posse de todos os revendedores. |
| Reservado | Quantidade comprometida em pedido ainda não concluído, quando esse módulo existir. |
| Disponível | Estoque físico menos reservado. |
| Estoque total | Estoque físico + com revendedores. |
| Estoque mínimo | Parâmetro do produto para alerta de reposição. |

A edição manual do saldo não será permitida diretamente no cadastro do produto. Toda alteração ocorrerá por movimentação, com usuário, data/hora, motivo, origem, destino e observação.

## 6. Revendedores

A JD terá revendedores; por isso, a estrutura seguirá o conceito de estoque por posse usado na Scaglioni, mas sem assumir que toda operação é consignação.

Cada saldo de revendedor deve conter:

- revendedor;
- produto;
- quantidade em posse;
- custo/preço de transferência aplicável àquela entrega, se houver;
- data da última movimentação;
- situação: disponível, reservada, em trânsito ou devolvida;
- vínculo com a entrega/origem;
- auditoria de quem executou a operação.

Fluxos iniciais:

1. **Envio ao revendedor**: baixa o estoque físico e aumenta o saldo do revendedor, mantendo o estoque total.
2. **Devolução do revendedor**: reduz o saldo do revendedor e aumenta o estoque físico.
3. **Venda pelo revendedor**: reduz o saldo do revendedor e reduz o estoque total.
4. **Ajuste por perda/avaria/conferência**: reduz ou corrige o saldo adequado e exige motivo.
5. **Transferência entre revendedores**: registra saída de um e entrada de outro, sem passar por saldo manual.

A regra financeira de consignação, comissão, cobrança ou venda por atacado será um módulo próprio. O cadastro e o saldo físico já devem suportar qualquer uma dessas modalidades sem misturá-las.

## 7. Página Produtos

A página **Produtos** será o catálogo e o ponto de entrada para cadastro. Ela não concentrará o extrato completo de estoque.

### Lista

Cada linha deverá mostrar:

- foto principal;
- código;
- nome gerado;
- categoria/subcategoria;
- unidade de venda;
- estoque físico;
- com revendedores;
- estoque total;
- status;
- ações: visualizar, editar, movimentar estoque e inativar.

Filtros:

- busca por código, código de barras, nome gerado ou descrição original;
- categoria e subcategoria;
- marca;
- unidade;
- cor e acabamento;
- ativo/inativo;
- sem estoque, abaixo do mínimo e com saldo em revendedores.

A coluna de estoque deve abrir a página de estoque já filtrada pelo produto.

### Formulário

O formulário terá seções:

1. Identificação e classificação;
2. Atributos técnicos;
3. Unidade de venda e embalagem;
4. Fiscal e preços;
5. Estoque inicial — apenas ao criar o produto;
6. Fotos e documentos;
7. Observações e status.

Ao editar um produto já existente, o estoque não será alterado dentro do formulário. O botão **Movimentar estoque** encaminhará ao fluxo específico.

## 8. Página Estoque

A página **Estoque** será separada da página Produtos. Ela será responsável por posição, ajustes, inventário e histórico.

Deve permitir:

- visão consolidada por produto;
- detalhamento por local e por revendedor;
- entrada, saída, transferência e ajuste;
- histórico com filtros por produto, período, tipo, usuário, local e revendedor;
- alerta de estoque mínimo;
- inventário/conferência futura.

Essa separação evita misturar os filtros de catálogo com os filtros operacionais de saldo, preservando clareza e desempenho.

## 9. Importar CSV

O botão **Importar CSV** ficará na página Produtos e abrirá um fluxo em etapas, equivalente ao padrão seguro da Scaglioni:

1. seleção do arquivo;
2. leitura automática de CSV UTF-8, com suporte a separador `;`;
3. validação de cabeçalhos e prévia;
4. classificação de cada linha: **novo**, **atualização possível**, **conflito** ou **erro**;
5. confirmação explícita;
6. gravação e relatório final.

### Mapeamento inicial obrigatório

O importador deve reconhecer as onze colunas do arquivo-base listadas na seção 2. A ausência de `codigo_produto`, `categoria`, `subcategoria` ou `descricao` deve gerar erro de linha.

### Regras de segurança

- `codigo_produto` será a chave de comparação da primeira importação.
- Código duplicado dentro do arquivo bloqueia as linhas envolvidas.
- Se o código já existir, o sistema mostrará diferenças e exigirá que o operador escolha atualizar ou ignorar; nunca sobrescreverá automaticamente.
- Categoria, subcategoria, cor, acabamento e unidade inexistentes podem ser criados na importação **somente após aparecerem na prévia e serem confirmados**.
- Campos vazios não devem apagar dados existentes em uma atualização.
- Estoque só poderá ser importado em um arquivo que possua coluna de quantidade e modo de operação claramente selecionado (saldo inicial, entrada ou ajuste). O CSV atual não tem quantidade; logo, ele criará/atualizará catálogo, **sem movimentar estoque**.
- Toda execução gera relatório com totais, erros, itens criados, itens atualizados e itens ignorados.

### Importação inicial do arquivo existente

Para o arquivo atual:

- criar as categorias, subcategorias, cores, acabamentos e unidades existentes;
- criar os SKUs usando o código legado;
- manter NCM, força, medida e descrição original;
- não gerar saldo inicial, preço ou estoque mínimo quando esses dados não existirem;
- sinalizar unidades vazias para revisão posterior, sem adivinhar a unidade de venda.

## 10. Integridade, permissões e auditoria

- Código do produto único.
- Código de barras único quando informado.
- Não excluir fisicamente produto que possua movimentação, pedido, venda ou saldo de revendedor.
- Inativar produto impede novo uso, mas preserva histórico.
- Apenas perfis autorizados podem criar produto, importar CSV, alterar cadastro sensível ou movimentar estoque.
- Toda operação relevante terá log: usuário, data/hora, entidade, ação, antes/depois e motivo quando aplicável.
- Estoque não pode ficar negativo, exceto se uma regra administrativa futura for criada explicitamente.

## 11. Ordem de implementação

1. Estrutura de dados, autenticação e permissões;
2. Opções administráveis e carga inicial do CSV;
3. Página Produtos e formulário de cadastro;
4. Importador CSV com prévia e relatório;
5. Página Estoque, movimentações e auditoria;
6. Cadastro de revendedores e saldos por revendedor;
7. Entrega, devolução, venda e transferência entre revendedores;
8. Pedidos, financeiro e demais módulos.

## 12. Critério de aceite da primeira entrega

A primeira entrega estará pronta quando for possível:

- importar o CSV existente com prévia e sem criar saldo indevido;
- encontrar qualquer produto por código ou nome;
- cadastrar e editar um produto com os atributos do catálogo atual;
- visualizar estoque físico, com revendedores e total;
- registrar uma movimentação auditável;
- enviar produto a um revendedor e devolvê-lo, atualizando os saldos corretamente;
- impedir exclusão e alteração inconsistente de produtos já movimentados.
