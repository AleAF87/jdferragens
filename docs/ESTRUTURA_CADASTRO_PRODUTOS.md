# Estrutura do cadastro de produtos

## Objetivo

O cadastro deve manter as informações do produto separadas para permitir filtros, pesquisa, organização do catálogo e evolução futura do sistema.

O campo `Nome do produto` não será digitado separadamente. A identificação exibida será formada automaticamente a partir dos campos cadastrados.

## Campos do produto

- `Categoria`: selecionada a partir das categorias administradas no sistema.
- `Subcategoria`: selecionada entre as opções vinculadas à categoria escolhida.
- `Descrição`: texto livre para complementar a identificação da peça.
- `Força`: campo numérico opcional. O sistema exibirá automaticamente a unidade `N`.
- `Medida`: campo numérico opcional. O sistema exibirá automaticamente a unidade `mm`.
- `Cor`: selecionada a partir das opções administradas no sistema.
- `Acabamento`: selecionado a partir das opções administradas no sistema.
- `Unidade`: selecionada a partir das opções administradas, como Unitário, Kit, Par e Caixa. Deve representar a unidade de comercialização do produto.
- `Código do produto`, `NCM`, preço, estoque, imagens e documentos: campos operacionais do produto.

Força e medida devem ser armazenadas como números, sem as unidades. Por exemplo, `80` será exibido como `80N` e `450` como `450mm`.

## Nome gerado

O nome exibido deve ser composto automaticamente por categoria, subcategoria, descrição e atributos preenchidos. Campos vazios não devem gerar separadores ou textos desnecessários.

Exemplos:

- `Pistão a gás | Com amortecedor | 80N`
- `Corrediças | Telescópica | Corrediça 450mm | Cinza | Niquelado`

## Administração das opções dos selects

O sistema deverá ter uma página de administração das opções utilizadas nos campos de seleção. Essa página permitirá cadastrar, editar, ativar, desativar e ordenar opções sem alteração no código-fonte.

### Opções administráveis inicialmente

- Categorias
- Subcategorias vinculadas a cada categoria
- Cores
- Acabamentos
- Unidades de comercialização (por exemplo, Unitário, Kit, Par e Caixa)
- Tipos de aplicação, quando necessário
- Outras opções que posteriormente deixarem de ser texto livre e passarem a usar seleção

Cada opção deve possuir, no mínimo:

- Nome exibido
- Identificador único
- Status ativo/inativo
- Ordem de exibição
- Data de criação e última alteração

Opções inativadas não devem aparecer em novos cadastros, mas precisam continuar vinculadas aos produtos antigos para preservar o histórico.

## Regras de interface

- O select de subcategoria deve ser filtrado pela categoria escolhida.
- Os selects devem permitir busca quando houver muitas opções.
- O cadastro de uma nova opção deve ficar restrito a usuários autorizados.
- A página de administração deve evitar exclusão física quando a opção já estiver sendo usada por produtos.
- O banco de dados deve guardar os identificadores das opções, e não apenas os textos exibidos.

## Importação de produtos

O futuro botão de importação deverá aceitar uma coluna `unidade` no CSV e associá-la a uma opção de unidade cadastrada. Na prévia da importação, o sistema deve apontar unidades vazias ou não reconhecidas para revisão, sem assumir uma unidade automaticamente. Quantidades por embalagem, quando informadas, devem ser preservadas na descrição até existir um campo próprio.
