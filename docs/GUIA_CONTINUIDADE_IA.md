# JD Ferragens — Guia de continuidade para IAs

**Última atualização:** 15/12/2026  
**Repositório:** `AleAF87/jdferragens`  
**Objetivo:** fonte de continuidade para qualquer IA que edite este sistema, incluindo VS Code Codex.

## Regra obrigatória para toda IA

Antes de alterar o projeto, leia este documento e as especificações relacionadas em `docs/`. Depois de qualquer mudança relevante (código, banco, segurança, arquitetura, regra de negócio ou implantação), atualize este documento no mesmo conjunto de alterações/commit.

A atualização precisa registrar:
- o que foi alterado e em quais arquivos;
- decisões novas e regras que não podem ser inferidas pelo código;
- migrações e configuração manual exigidas;
- o que foi verificado e o que continua pendente;
- riscos/limitações conhecidos.

Não marque como implementado algo que só foi planejado, nem diga que migração, deploy, teste ou publicação ocorreu sem evidência. Não sobrescreva alterações locais do usuário. Faça commit e push quando autorizado pela tarefa/workflow; neste projeto, o usuário pediu que as alterações de código sejam sempre publicadas em commits GitHub para que possa vê-las.

### Codificação e acentuação

- Preserve os arquivos em UTF-8 ao editar e mantenha acentos e pontuação portuguesa corretamente. Nunca substitua caracteres acentuados por `?`.
- Após editar textos em português, confira o diff e procure por `?` indevidos antes de concluir.

## Visão do produto

ERP web da JD Ferragens para Móveis: clientes, fornecedores, produtos, preços/descontos, estoque, compras, orçamento, pedidos/vendas, financeiro, entrega, relatórios, auditoria, controle de acesso e portal de cliente. Especificação funcional de referência: `docs/ESPECIFICACAO_CADASTRO_PRODUTOS_E_ESTOQUE.md`, `docs/ESTRUTURA_CADASTRO_PRODUTOS.md` e arquivo Library mestre `JD_Ferragens_Especificacao_Codex.md` (se disponível no contexto da tarefa).

Prioridades de negócio já aprovadas:
- margem = (preço - custo) / preço; proteger margem mínima em camada confiável;
- vendas guardam snapshot de custo/preço/desconto/margem; documentos antigos não mudam com o cadastro atual;
- estoque físico JD é separado do estoque virtual do cliente;
- alterações de estoque e eventos críticos geram histórico/auditoria;
- cadastros históricos são arquivados, não removidos;
- cliente só acessa seus próprios dados;
- acesso administrativo só após aprovação por responsável; solicitante nunca se aprova.

## Stack e estado observado

- Front-end: React 18, Vite, React Router, lucide-react.
- Repositório tem arquivos Firebase legados em `src/lib/firebase.js` e dependência Firebase em `package.json`. A decisão do projeto mudou para Supabase; a migração ainda não deve ser considerada concluída apenas por haver valores Supabase em `.env.example`.
- Backend desejado: Supabase PostgreSQL, Supabase Auth, RLS e Edge Functions.
- Arquivos: Cloudinary; manter segredo só em função/servidor.
- Endereços: ViaCEP para busca de CEP; API IBGE para estados/municípios.
- Estado inicial tem telas de Dashboard, Cadastro e Estoque; dados de produto/estoque ainda são mocks em memória.

## Autenticação e solicitação de acesso — decisão aprovada

- Login por CPF + senha. Supabase Auth autentica por e-mail/senha; função segura resolve CPF para e-mail internamente. Não mostrar e-mail derivado do CPF ao cliente.
- Cadastro público é uma solicitação pendente. Não permitir autoatribuição ou autopromoção a administrador.
- Administrador: dados pessoais básicos. Perfil de administrador é atribuído por pessoa autorizada na aprovação.
- Revendedor: dados pessoais + CNPJ, razão social e endereço da empresa.
- Cliente: dados pessoais; empresa é opcional. Se marcar que possui empresa, CNPJ, razão social e endereço da empresa são obrigatórios.
- Campos pessoais obrigatórios: nome completo, CPF, nascimento, e-mail, telefone, endereço (CEP, logradouro, número ou “Sem número”, bairro, estado e cidade), senha, confirmação e aceite da política.
- Complemento e nome fantasia são opcionais.
- CPF é armazenado normalizado, só 11 dígitos, com unicidade.
- CNPJ só dígitos, 14, quando aplicável.
- Cidades devem ser filtradas por estado; CEP preenche logradouro/bairro/UF/cidade e foca número.
- Durante consulta do CEP: overlay com fundo desfocado, spinner e texto “Buscando CEP...”.
- Solicitações exibem estado: pendente/aprovada/recusada. Mensagens de consulta CPF não devem revelar e-mail.
- MFA TOTP (Google Authenticator) está planejado para fase posterior, não ativo agora.

## Arquivos e implementação parcial conhecidos

No GitHub, commits recentes desta conversa adicionaram:
- `src/RequestAccess.jsx`: formulário; chamadas pretendidas para Edge Function `access-gateway`.
- `src/request-access.css`: layout e overlay de CEP.
- `src/main.jsx`: rota `/solicitar-acesso` e ligação “Solicitar acesso” abaixo de “Acessar painel”.
- `src/supabase.js`: configuração do cliente Supabase (verificar existência/commit atual antes de editar).
- `supabase/functions/access-gateway/index.ts`: operações `check-cpf`, `submit`, `login`.
- `supabase/migrations/202612150001_access_requests.sql` e `202612150002_access_request_fields.sql`.
- `.env.example`: variáveis Supabase e Cloudinary.

**Importante: implementação não foi validada como ponta a ponta.** O workspace local pode estar atrás do GitHub (há diferenças observadas entre checkout local e commits remotos). Antes de editar, sincronize/inspecione GitHub e working tree; não faça reset destrutivo. Revise nomes e schemas exatos das tabelas existentes, migrações sequenciais e compatibilidade das Edge Functions.

## Pendências críticas antes de disponibilizar cadastro/login

1. Conferir tabela `access_requests` real no Supabase e integrar as migrações de forma segura/idempotente. SQL existente pode não cobrir colunas e constraints de projeto existente; validar antes de executar.
2. Revisar Edge Function: validar CPF (incluindo dígitos verificadores, não só comprimento), CNPJ, idade/data, endereço, telefone, confirmação de política e campos da empresa; evitar criação de usuário Auth antes de validações que podem falhar; rollback e erros coerentes.
3. A consulta `check-cpf` e `submit` não podem permitir enumeração em massa. Adicionar rate limit/CAPTCHA quando abrir publicamente. Não retornar dados pessoais; mensagens devem ser genéricas e não enumeráveis.
4. Definir forma de verificação do e-mail. Usuário pendente não acessa. A aprovação deve ser feita por endpoint admin autenticado, checando role em tabela/protegido por RLS; nunca confiar em campo enviado pelo navegador.
5. Implementar administração de solicitações (listar pendentes, ver detalhe, aprovar/recusar). Na aprovação, criar/vincular `profiles`, atribuir role segura, e marcar status com trilha de auditoria.
6. Finalizar login: chamar função segura, aceitar sessão Supabase Auth, persistir sessão via SDK, proteger rotas validando sessão/usuário/permissões. Remover Firebase legada só após confirmar não haver outros usos.
7. Recuperação de senha por e-mail fica adiada; enquanto isso, o e-mail é apenas dado de contato consultável na página `Usuários`.
8. Configurar Supabase secrets para Edge Function: `SUPABASE_URL`, `SUPABASE_ANON_KEY` (ou publishable equivalente aceito) e `SUPABASE_SERVICE_ROLE_KEY` no runtime; nunca colocar service role no Vite. Conferir secret names da plataforma.
9. Configurar ambiente de build/deploy com `VITE_SUPABASE_URL`, `VITE_SUPABASE_PUBLISHABLE_KEY`, `VITE_CLOUDINARY_CLOUD_NAME`; `.env.local` não é versionado. O usuário informou o Project URL, a chave publishable e o cloud name no chat; consultar contexto atual, não copiar segredos para Git.
10. Confirmar hospedagem/roteamento SPA para refresh em `/solicitar-acesso`; criar fallback apropriado na plataforma (ex. Netlify `_redirects` ou configuração equivalente) e validar build/deploy.
11. Publicar (deploy) migrations e função no projeto Supabase pelo fluxo escolhido; a chave publishable não autoriza operações administrativas. Registrar exatamente comandos e ações manuais não executadas.
12. Não prometer produção até testar cadastro duplicado, CPF inválido, CNPJ opcional/obrigatório por tipo, CEP, confirmação, RLS, aprovação, login e acesso isolado.
13. Em 15/12/2026, o usuário implantou `access-gateway` pelo Supabase CLI; o endpoint passou a receber POSTs. O preflight retornou 404 antes do deploy. Confirmar OPTIONS e os fluxos completos após qualquer mudança. As migrações foram executadas pelo usuário após a tabela ausente ser identificada; validar o estado real antes de novas alterações.

## Formulário de solicitação de acesso

- Os campos de senha e confirmação devem oferecer controle acessível para mostrar/ocultar cada valor.
- Celular/WhatsApp deve aceitar DDD de dois dígitos e número de 8 ou 9 dígitos, com máscara brasileira `(DD) XXXX-XXXX` ou `(DD) XXXXX-XXXX`; envie os dígitos normalizados ao backend quando persistir o telefone.

## Variáveis e segredos

Arquivo local de ambiente: `.env.local` na raiz junto do `package.json`. Modelo versionado: `.env.example`. Garantir `.gitignore` ignora `.env*, *.local` conforme padrão Vite.

Permitidas no browser:
- `VITE_SUPABASE_URL`
- `VITE_SUPABASE_PUBLISHABLE_KEY`
- `VITE_CLOUDINARY_CLOUD_NAME`

Somente função/servidor:
- `SUPABASE_SERVICE_ROLE_KEY`
- `CLOUDINARY_API_SECRET`
- quaisquer credenciais administrativas/SMTP.

Nunca solicite ou imprima segredos em chat, logs ou commits. Chaves públicas são configuração do app, mas RLS correta continua obrigatória.

## Rodapé e versão

- Todas as páginas devem exibir o rodapé compartilhado com `©`, ano corrente, `DreamRocket Tech`, `Todos os direitos reservados` e a versão do sistema.
- A versão inicial é `1.0.0` e sua fonte oficial é o campo `version` do `package.json`; o rodapé lê esse valor diretamente.
- A cada conjunto de alterações de código, incremente somente o terceiro componente numérico uma vez (por exemplo, `1.0.0` → `1.0.1` → `1.0.2`; após `1.0.9`, usar `1.0.10`). Mantenha `package-lock.json` sincronizado. Alterações exclusivamente documentais não exigem incremento.
- Novas rotas devem permanecer dentro do layout compartilhado para exibir o mesmo rodapé.

## Fluxo de trabalho para próxima IA

1. Leia este documento e os docs específicos do módulo.
2. Consulte branch e commits atuais do GitHub; compare com o checkout local e preserve alterações existentes.
3. Faça a alteração completa dentro do escopo; não deixe botão/função fingindo sucesso.
4. Atualize este documento junto com a implementação.
5. Rode build/lint ou verificação proporcional à mudança; informe o resultado verdadeiro.
6. Faça commit e push conforme a autorização do usuário, e informe SHA/link.
7. Liste claramente qualquer tarefa manual restante no Supabase/deploy.

## Histórico das atualizações deste guia

- 15/12/2026: adicionados controles de visibilidade de senha, máscara/validação de celular e mensagens de falha de rede em `src/RequestAccess.jsx`; ajustada resposta OPTIONS e cabeçalhos CORS em `supabase/functions/access-gateway/index.ts`; versão `1.0.3`. `npm run build` passou e `git diff --check` passou. O endpoint remoto não pôde ser alcançado deste ambiente; publicar a função e verificar o preflight permanece pendente.
- 15/12/2026: corrigidos textos de login e estados de autenticação em `src/main.jsx` que haviam sido gravados com `?` no lugar de acentos; documentada a regra de preservar UTF-8 e revisar pontuação/acentos.
- 15/12/2026: ajustado o layout em `src/styles.css` para reservar espaço ao rodapé dentro da altura da tela; versão atualizada para `1.0.1`. O conteúdo comprido continua acessível por rolagem. Build verificado; verificação visual em navegador pendente.
- 15/12/2026: criado rodapé compartilhado em `src/main.jsx` e `src/styles.css`, com copyright DreamRocket Tech e versão inicial `1.0.0` centralizada em `package.json`; regra de incremento documentada. `npm run build` concluído; verificação visual das páginas pendente.
- 15/12/2026: criação inicial; consolidada visão funcional, regras aprovadas de acesso por CPF, componentes adicionados e pendências de integração/segurança.

## Atualização da configuração CORS do gateway (15/12/2026)
- Criado `supabase/config.toml` com `verify_jwt = false` para `access-gateway`, permitindo que o preflight OPTIONS chegue ao handler. Isso torna o endpoint invocável publicamente; rate limit/CAPTCHA e prevenção de enumeração continuam necessários antes do uso em produção.
- Incluídos cabeçalhos de rastreamento na lista CORS da função.
- O deploy ainda é necessário. Este ambiente não tem Supabase CLI nem token de deploy, e a conexão de saída ao endpoint do projeto não estava disponível; o comportamento remoto não foi verificado.

## Atualização de login, favicon e verificação do endpoint (15/12/2026)
- No cadastro de acesso, CPF passou a aparecer antes do nome completo.
- Adicionados favicons SVG e ICO JD e metadados básicos do documento para remover a solicitação de favicon inexistente.
- A consulta OPTIONS ao projeto Supabase respondeu 404 `NOT_FOUND`; a Edge Function não está implantada. Deploy remoto continua pendente por ausência de CLI e sessão/credencial Supabase neste ambiente.

## Indicador de consulta do CPF e diagnóstico (15/12/2026)
- A consulta no blur do CPF agora ativa o overlay desfocado com a mensagem `Buscando CPF...`; a busca de CEP continua exibindo `Buscando CEP...`.
- Teste remoto somente leitura com CPF fictício confirmou HTTP 500 e a resposta da função `Não foi possível verificar o CPF agora.`, emitida quando o SELECT em `access_requests` retorna erro. Isso aponta para tabela/coluna ou migração ausente/incompatível; verificar no Supabase antes de considerar a consulta resolvida.
- `supabase/.temp/` foi adicionado ao `.gitignore` para não versionar metadados locais do CLI. Versão `1.0.6`; build passa.

## Controle de acesso por CPF no cadastro (15/12/2026)
- O formulário de solicitação inicia exibindo somente CPF. Após consulta `check-cpf`, CPF livre revela os campos na ordem CPF, nome completo, tipo de acesso e demais dados; CPF existente mostra apenas `CPF já cadastrado, contate o administrador.`.
- Se a consulta falhar, manter o formulário bloqueado/oculto, não exibir mensagem de erro ao usuário e escrever o erro no console. Alterar o CPF reinicia a verificação.
- Versão `1.0.7`; validar com build antes da publicação.

## Liberação condicional do cadastro por CPF (15/12/2026)
- `src/RequestAccess.jsx`: somente CPF fica visível no início; CPF livre revela os demais campos em ordem CPF, nome completo e tipo de acesso. CPF encontrado em `access_requests` exibe `CPF já cadastrado, contate o administrador`.
- Erros/respostas inválidas da verificação mantêm os dados ocultos e não mostram mensagem ao usuário; o detalhe vai ao console. Alterar CPF limpa os dados anteriores e exige nova consulta.
- O bloqueio de duplicidade consulta `access_requests`; o schema de `clients` não foi confirmado, portanto validar se também precisa impedir CPFs já existentes nessa tabela. Versão `1.0.7`; build concluído.

## Níveis de acesso - proposta inicial (15/12/2026)

| Nível | Papel | Alcance inicial |
|---:|---|---|
| 0 | Superuser | Controle total do sistema; reservado ao proprietário/titular técnico. |
| 10 | Administrador | Administração geral do ERP, sem poder conceder nível 0. |
| 30 | Revendedor | Operações e dados permitidos ao revendedor. |
| 50 | Cliente | Acesso restrito aos próprios dados e operações de cliente. |

- Número menor representa maior autoridade. Os níveis 11-19 ficam disponíveis para papéis administrativos especializados, como permissões limitadas por módulo; 31-39 e 51-59 podem ser usados para especializações de revendedor e cliente. As faixas 1-9, 20-29 e 40-49 ficam reservadas.
- Um subnível (por exemplo 11 ou 12) não herda automaticamente todas as permissões do nível 10. Cada papel deve ter uma lista explícita de permissões. Não autorizar somente comparando `nivel <= X`; a API/RLS deve conferir o papel e as permissões do usuário no banco.
- Guardar o papel em perfil/tabela protegida, nunca em campo que o usuário possa alterar no navegador. A criação/elevação de acesso precisa ocorrer por fluxo confiável; nenhum usuário pode conceder a si próprio o nível 0.
- Hierarquia aprovada como base inicial. A migração `202612150003_profile_access_levels.sql` adiciona `profiles.access_level`, protege role/level contra autoalteração e mapeia `admin` para 10 e `customer` para 50; `manager` e `employee` ficam sem nível até revisão de permissões. A integração das checagens em todas as rotas e políticas RLS continua pendente.

## Bootstrap inicial do Superuser (15/12/2026)
- O proprietário informou que sua solicitação administrativa está pendente e forneceu os IDs da solicitação e do Auth user. Não salvar esses IDs pessoais no repositório.
- Migração `supabase/migrations/202612150003_profile_access_levels.sql` cria `profiles.access_level`, mapeia apenas `admin` (10) e `customer` (50), deixa papéis legados sem mapeamento como NULL e impede `anon`/`authenticated` de alterar `role` ou `access_level`.
- `supabase/manual/BOOTSTRAP_FIRST_SUPERUSER.sql` é o procedimento transacional manual. Substituir placeholders pelos IDs confirmados; exige uma solicitação pendente do tipo `administrativo`; cria/atualiza perfil `role=admin`, `access_level=0` e aprova somente essa solicitação. A execução no SQL Editor fica auditada pelo projeto, com `reviewed_by` nulo por ser bootstrap sem aprovador anterior.
- O Auth user foi observado com e-mail não confirmado. O bootstrap SQL não altera tabelas internas do Auth; confirmar o e-mail na administração de Authentication antes do primeiro login.
- Versão do projeto `1.0.8`; migração e bootstrap ainda precisam ser executados pelo proprietário no Supabase.

## Administração de usuários e confirmação de e-mail (17/12/2026)
- Criada a rota `/usuarios`, acessível pelo menu somente quando a função `access-gateway` confirma nível `0` (Superuser) ou `10` (Administrador) e perfil ativo.
- A tela lista usuários do Supabase Auth em páginas de 50, com nome, e-mail, papel/nível e estado da confirmação. CPF não é retornado à interface.
- O botão `Verificar e-mail` aparece para contas ainda não confirmadas. Ao clicar, o gateway solicita `auth.resend` do tipo `signup`; a pessoa precisa abrir a mensagem recebida e seguir o link para confirmar. Contas já confirmadas mostram `E-mail verificado`.
- Segurança obrigatória no servidor: cada ação administrativa valida o token com Auth e consulta `profiles` usando chave de serviço; exige `active=true` e nível inteiro de 0 a 10. Nunca confiar apenas no menu ou em dados enviados pelo navegador. A chave de serviço permanece exclusivamente nos secrets do Edge Function.
- Para ativar a alteração, publicar a função com `npx supabase functions deploy access-gateway --project-ref ayjxodcdokgfxhybauad` e publicar o novo build do site. Configurar no Supabase Auth a URL do site e o envio de e-mail/SMTP; o gateway deixa o Supabase usar a URL de confirmação configurada no projeto.
- O usuário informou que a consulta atual retornou `perfil_existe=false` e `email_confirmado=false` para sua conta. Portanto, o bootstrap do Superuser ainda precisa criar o perfil correto antes que o menu e as ações administrativas fiquem disponíveis. A confirmação do e-mail é uma etapa separada.
- Versão `1.0.9`. `npm run build` concluído com sucesso; o bundle em produção não foi publicado e a Edge Function não foi implantada por esta alteração.

## Diagnóstico do login e mensagens específicas (17/12/2026)
- O frontend agora apresenta a mensagem JSON devolvida pelo `access-gateway`, inclusive quando a Edge Function responde com status HTTP de erro.
- CPF inexistente e senha incorreta continuam compartilhando `CPF ou senha incorretos` para não ampliar a enumeração de contas.
- Se o Auth retornar `email_not_confirmed`, orientar a confirmação do endereço. Se a senha estiver correta e o pedido estiver pendente ou não aprovado, informar esse estado especificamente; falhas de consulta e indisponibilidade do Auth também possuem mensagens distintas.
- Para ativar, publicar o novo bundle e reimplantar `access-gateway`. Versão `1.0.10`.

## Confirmação de e-mail removida (17/12/2026)
- Esta seção substitui a configuração de confirmação descrita acima. Novos usuários são criados pelo `access-gateway` com `email_confirm=true` e podem entrar sem receber link de confirmação.
- Removidos da página `Usuários` o status de confirmação e o botão de reenvio; removida também a ação `resend-email-verification` da Edge Function. A página continua restrita a perfis ativos de nível 0 ou 10 e mostra o status ativo/inativo da conta.
- No projeto Supabase hospedado, desativar `Confirm Email` em **Authentication → Sign In / Providers → Email** para alinhar a configuração Auth. O fluxo do app cria contas apenas pela Edge Function com chave administrativa; não usa `signUp` público.
- Contas já existentes e ainda não confirmadas podem precisar de regularização única em Authentication → Users; verificar o estado antes do próximo login. A alteração não muda senhas nem solicitações de acesso.
- Publicar a Edge Function e o site para aplicar as mudanças. Build local concluído; versão `1.0.11`.

## Login por CPF e e-mail somente para consulta (17/12/2026)
- O identificador de login exibido ao usuário é CPF + senha. O gateway consulta o e-mail cadastrado internamente apenas para autenticar no Supabase Auth.
- O e-mail permanece como dado de contato e pode ser consultado na página administrativa `Usuários`; não é usado como identificador de entrada, confirmação nem recuperação de senha.
- Recuperação de senha e configuração SMTP ficam adiadas. Removido do login o placeholder `Esqueci minha senha`.
- Versão `1.0.12`; build local concluído.

## Espaçamento do login (17/12/2026)
- Adicionado espaçamento entre o campo de senha e o botão principal; incluída uma linha divisória abaixo do botão, antes das opções de solicitação de acesso.
- Versão `1.0.13`.

## Identidade visual da logo JD (17/12/2026)
- Incluída `public/jd-ferragens-logo.png`, versão PNG com transparência para a marca enviada pelo usuário.
- A logo aparece no cartão de login e na identificação da sidebar. A sidebar tem fundo azul institucional; a logo fica dentro de um cartão branco para manter contraste. No login, o fundo claro permite usar a transparência diretamente. O favicon também passou a usar fundo branco e símbolo azul.
- Versão `1.0.14`.

## Atualização do sistema visual (17/12/2026)
- Adicionado `src/modern-ui.css`, importado após as folhas existentes para padronizar superfícies, espaçamento, tipografia, foco, estados hover e responsividade nas telas do ERP.
- A direção visual usa espaçamento generoso, cards arredondados, sombras leves, cabeçalho translúcido e animações discretas, preservando a identidade azul/branca da JD. Inspira-se em padrões de acabamento atuais e clareza de iOS, sem replicar literalmente a interface da Apple.
- Versão `1.0.15`.

## Barra lateral e identidade do usuário (17/12/2026)
- Logo reduzida; menu recolhido centraliza os ícones e mantém a marca visível. O cabeçalho e a barra lateral exibem o nome da conta autenticada.
- Versão `1.0.16`.

## Recolhimento da barra lateral (17/12/2026)
- Botão circular na borda da sidebar, com ícones de abrir e fechar e estado salvo no navegador, seguindo a referência Scaglioni. Removido o texto redundante da marca.
- Versão `1.0.17`.

## Largura da barra lateral (17/12/2026)
- Barra lateral expandida reduzida para 220 px; em telas pequenas respeita também o limite de 70% da largura.
- Versão `1.0.18`.

## Nome na barra lateral (17/12/2026)
- O cartão do usuário na barra lateral exibe apenas o primeiro nome; o cabeçalho continua exibindo o nome completo.
- Versão `1.0.19`.

## Ações nos produtos (18/12/2026)
- Cadastro e Estoque oferecem visualização, edição e exclusão com confirmação. Os produtos ainda são dados temporários em memória, sem persistência no Supabase; as alterações são perdidas ao recarregar. Movimentações reais e permissões de produto ainda precisam ser implementadas no servidor.
- Versão `1.0.20`.

## Categorias e subcategorias (18/12/2026)
- Tela administrativa /categorias cadastra, edita e remove opções por desativação, preservando histórico. Selects dependentes no cadastro de produto e edição no estoque. Escrita limitada por RLS a perfis ativos nível 0 a 10.
- Aplicar manualmente `supabase/migrations/202612180001_product_taxonomy.sql` no SQL Editor do projeto hospedado antes de usar; não foi aplicada automaticamente. Produtos ainda são temporários e guardam nomes; futura persistência deve referenciar IDs e proteger histórico.
- Versão `1.0.21`.

## Organização visual de categorias (18/12/2026)
- Tela /categorias apresenta categorias pesquisáveis e painel de subcategorias da categoria selecionada; criação e edição usam formulários identificados. Em telas pequenas os painéis ficam empilhados. As operações e permissões existentes foram preservadas.
- Versão `1.0.22`.

## Remoção de opções de categoria (18/12/2026)
- Remover uma categoria ou subcategoria desativa a opção dos selects, sem apagar a informação de produtos existentes. Ao integrar produtos persistentes ao banco, manter referências históricas e impedir exclusão em cascata; dados de produto atuais ainda são temporários em memória.
- Versão `1.0.23`.

## Arquivamento de categorias (18/12/2026)
- Categorias e subcategorias arquivadas permanecem visíveis com nome riscado e podem ser reativadas. O arquivamento usa `active=false` e conserva os registros; categorias arquivadas ocultam suas subcategorias dos selects sem alterar o estado individual delas. Índices únicos existentes impedem duplicatas inclusive arquivadas.
- Versão `1.0.24`.

## Identificação da ação de arquivo (18/12/2026)
- Os controles de categorias e subcategorias exibem ícone de arquivo e texto Arquivar ou Reativar. Versão `1.0.25`.

## Códigos sequenciais de produtos (18/12/2026)
- Nova regra aprovada: código interno gerado no cadastro no banco a partir de 10000; segue crescendo além de cinco dígitos. As instruções anteriores de usar codigo_produto legado como código interno precisam de revisão na importação.
- Preparados scripts manuais `supabase/manual/PREVIA_RENUMERACAO_PRODUTOS.sql` e `RENUMERAR_PRODUTOS_E_GERAR_CODIGOS.sql`. Ainda não executados nem testados em banco; conferir previamente referências indiretas, triggers, integrações e aprovar a correspondência código antigo/novo. O script guarda backup e bloqueia referências por chave estrangeira ao código.
- Persistência da tela de produtos e importador ainda não implementados; não apresentar o contador como integrado ao frontend. Produtos atuais na tela são temporários.

## Remoção dos produtos de exemplo (18/12/2026)
- Removidos os cinco produtos fictícios que eram carregados no estado inicial da aplicação. A tabela `products` foi informada pelo usuário como vazia; backup da migração, contador e gerador existem. A tela de produtos e o importador continuam sem persistência no Supabase e ainda devem ser conectados.
- Versão `1.0.26`.

## Importação persistente de produtos (18/12/2026)
- Nova migração `202612180002_product_import.sql`: campos do CSV, código legado único, RPC de importação transacional e listagem administrativa. Requer migração de categorias e contador/trigger de código já instalados. Aplicar manualmente no Supabase; não aplicado automaticamente.
- O CSV preserva NCM, descrição original, cor e acabamento. Unidade é obrigatória: 82 linhas do arquivo de origem estão sem unidade e precisam de revisão pelo usuário; a tela permite corrigir cada linha. Importação é atômica e código novo é atribuído pelo trigger do banco.
- Cadastro manual, edição/exclusão e movimentação de estoque permanecem pendentes e estão desabilitados para evitar simulação enganosa. Revendedor não está integrado. RPCs restritas a nível 0 ou 10. Testes reais contra Supabase pendentes. Versão `1.0.27`.

## Correção da importação de categorias (18/12/2026)
- A migração `202612180003_fix_import_category.sql` substitui a função de importação para remover a ambiguidade entre variáveis e colunas `category_id`. Deve ser aplicada após `202612180002_product_import.sql` no SQL Editor. Não aplicada nem validada no banco hospedado. Versão `1.0.28`.

## Colunas do estoque (18/12/2026)
- Estoque apresenta foto, código e SKU, categoria, subcategoria e descrição antes dos saldos. A foto exibe marcador enquanto a integração Cloudinary não estiver pronta; SKU vazio aparece como traço.
- A listagem usa `list_jd_products_v2`; aplicar `supabase/migrations/202612180004_stock_sku.sql` no projeto hospedado. A migração não foi aplicada nem testada no banco remoto. Versão `1.0.29`.

## Ordenação da tabela de estoque (18/12/2026)
- Cabeçalhos de dados ordenam localmente a lista filtrada; primeiro clique decrescente, próximo crescente. Códigos e quantidades usam comparação numérica natural. Foto e ações não são ordenáveis; reservado permanece zero até integração. Versão `1.0.30`.

## Ordem do menu (18/12/2026)
- Ordem: Dashboard, Cadastro, Estoque, Pedidos, Clientes, Documentos, Categorias, Configurações e Usuários. As permissões existentes foram mantidas. Versão `1.0.31`.

## Ações persistentes de produto (18/12/2026)
- Restaurados botões de visualizar, editar e arquivar/reativar em Cadastro e Estoque. Edição preserva código, não altera estoque e valida categoria/subcategoria no servidor; arquivamento preserva histórico. Aplicação exige `202612180005_product_actions.sql` no Supabase após as migrações anteriores. SQL ainda não aplicado nem validado no banco hospedado. Versão `1.0.32`.

## Ordem inicial do estoque (18/12/2026)
- A tabela de estoque abre ordenada pelo código em ordem decrescente; cabeçalhos continuam permitindo alterar a ordem. Versão `1.0.33`.

## Colunas e ordenação do cadastro (18/12/2026)
- Cadastro apresenta foto, código e SKU, categoria, subcategoria, descrição e saldos em colunas, com unidade e status. A ordenação inicial é por código decrescente; cabeçalhos permitem alternar a ordem. Foto segue como marcador até integração de imagem. Versão `1.0.34`.

## Paginação e largura das tabelas (18/12/2026)
- Cadastro apresenta somente foto, código/SKU, categoria, subcategoria, descrição, unidade, status e ações. Estoque preserva saldos e tem rolagem horizontal interna. Ambas usam paginação local de 10 itens sobre a lista filtrada e ordenada. Versão `1.0.35`.

## Duplicar produto (18/12/2026)
- A ação no Cadastro abre formulário com atributos da origem, SKU vazio e código gerado pelo trigger ao inserir. Preserva marca, custo, preço, margem mínima e estoque mínimo, com saldo inicial zero; código legado e código de barras não são copiados. Categorias arquivadas exigem seleção ativa.
- Aplicar `202612180006_duplicate_product.sql` no Supabase; ainda não foi executada nem verificada no banco. Fotos não estão integradas ao produto nem ao Cloudinary; a duplicação de foto permanece pendente até definir o modelo de anexos e sua implantação. Versão `1.0.36`.

## Descrição de origem na duplicação (18/12/2026)
- Removido o campo Descrição original do modal de duplicação; o aplicativo não envia essa informação ao criar a cópia. O registro de origem é preservado. Versão `1.0.37`.

## Foto ao duplicar produto (21/12/2026)
- Modal permite escolher imagem JPEG/PNG/WebP ou capturar pela câmera, com prévia local e envio apenas no salvamento. Foto fica em `products.image_url/image_public_id`; listas usam RPC v3 com fallback anterior.
- Aplicar `202612210001_product_photos.sql`, configurar segredos `CLOUDINARY_CLOUD_NAME`, `CLOUDINARY_API_KEY`, `CLOUDINARY_API_SECRET` nas Edge Functions e publicar `duplicate-with-photo` com verify_jwt desativado no gateway e validação do token e perfil dentro da função. Segredo jamais no frontend. Migração, deploy e fluxo Cloudinary não foram executados nem validados no ambiente remoto.
- Upload antecede a inserção; tentativa de exclusão da imagem se o banco rejeitar. Em falha ambígua a imagem permanece para conferência e o usuário deve consultar a lista antes de repetir; serviços externos não compartilham transação. A foto da origem ainda não é copiada automaticamente ao duplicar. Versão `1.0.38`.

## Formulário único de produtos (21/12/2026)
- `ProductModal.jsx` reúne criação, edição e duplicação com os mesmos campos. Novo produto está habilitado; SKU inicia vazio na criação e duplicação, código só é gerado no INSERT, saldo inicial zero. A edição preserva estoque; duplicação preserva a referência da foto original até ser alterada.
- Aplicar `202612210002_unified_product_form.sql` após `202612210001_product_photos.sql` e publicar a Edge Function `product-save`; depende de configuração Cloudinary para envio de imagem. A foto removida ou substituída deixa de ser referenciada, sem apagar o arquivo compartilhado do Cloudinary. Deploy e migração ainda não validados no projeto remoto. Versão `1.0.39`.

## SKU automático (21/12/2026)
- Regra inspirada no Scaglioni: duas letras da categoria, duas da subcategoria, iniciais das palavras da descrição, sequência de 01 a 99. Nomes normalizados sem acentos. SKU gerado no banco no INSERT ou quando o SKU estiver vazio em uma atualização; valores existentes são preservados. O contador por prefixo usa bloqueio transacional e verifica SKUs existentes, inclusive arquivadas.
- Aplicar `202612210003_product_sku_generator.sql` após as migrações de produto; ela preenche SKUs vazios de produtos com classificação completa e mantém incompletos para revisão. Limite de 99 por prefixo igual à referência; se excedido a operação falha. Migração não executada nem testada no banco remoto. Versão `1.0.40`.

## Pastas Cloudinary (21/12/2026)
- Uploads de fotos de produtos usam `asset_folder=jd-ferragens/produtos`, além do prefixo no public_id, para organização em pastas dinâmicas. `asset_folder` entra na assinatura do upload. Usar pastas distintas para documentos e comprovantes quando esses fluxos forem implementados; definir acesso protegido para arquivos privados.
- Republicar `product-save` e, se ainda utilizada, `duplicate-with-photo`. Arquivos previamente enviados não são movidos automaticamente. A alteração não foi testada no Cloudinary remoto. Versão `1.0.41`.

## Galeria ordenada de produtos (21/12/2026)
- Modal unificado usa `ProductGallery.jsx`: até 20 imagens, prévia local, foto principal, mover e remover; arquivos novos (10 MB cada e 40 MB por envio) são enviados somente ao salvar. Duplicar conserva ordem e principal mediante referências compartilhadas. Remoção de vínculo não apaga imagem Cloudinary para evitar excluir arquivo compartilhado.
- Executar `202612210004_product_gallery.sql` após as migrações de foto/formulário e publicar `product-gallery-save`. SQL migra fotos principais existentes e aborta caso exista URL sem public ID. Salva produto e metadados da galeria numa transação; upload externo precede a transação e limpeza é tentativa, com resultado ambíguo exigindo conferência antes de repetir. Migração, Edge Function e Cloudinary não validados no remoto. Versão `1.0.42`.

## Exclusão de fotos no Cloudinary (21/12/2026)
- Ao salvar a galeria, fotos sem referências em produtos nem na galeria entram em fila privada; a Edge Function tenta removê-las no Cloudinary após a transação. Fotos compartilhadas ficam preservadas até a última referência ser removida. Bloqueios e status da fila impedem nova referência durante a exclusão.
- Falhas são sinalizadas e permanecem pendentes; a tentativa ocorre novamente em salvamentos posteriores (não há tarefa agendada). Aplicar `202612210005_cloudinary_cleanup.sql` após a migração da galeria e republicar `product-gallery-save`. Não aplicado nem validado no remoto. Versão `1.0.43`.

## Ações do catálogo e estoque (21/12/2026)
- Removido o botão de visualização das tabelas Cadastro e Estoque; os demais botões permanecem. Versão `1.0.44`.

## Largura das páginas internas (21/12/2026)
- Dashboard e páginas internas usam toda a largura disponível no contêiner, com margens menores e responsivas. Ao recolher o menu, a área de conteúdo acompanha o espaço liberado; tabelas continuam com rolagem horizontal interna. Versão `1.0.45`.

## Colunas de quantidades no estoque (21/12/2026)
- Colunas Físico, Revendedores, Reservado, Total e Mínimo usam largura compacta padronizada; abreviações exibem nome completo em dica e acessibilidade. Versão `1.0.46`.

## Valor e foto no estoque (21/12/2026)
- Coluna Valor exibe preço de venda unitário (`sale_price_cents`) formatado em reais, ordenável. Valores zerados podem representar preço ainda não informado, pois o banco usa zero como padrão. Foto principal abre em visualização ampliada; fechar no botão, fundo ou Esc.
- Aplicar `202612210006_stock_sale_price.sql` no Supabase; enquanto RPC v4 estiver ausente, lista anterior mostra traço em Valor. SQL não aplicado nem validado no remoto. Versão `1.0.47`.

## Coluna mínimo no estoque (21/12/2026)
- Coluna Mínimo removida da tabela de estoque; a regra de estoque baixo continua usando o limite cadastrado. Versão `1.0.48`.

## Administração de revendedores (21/12/2026)
- Nova página administrativa `/revendedores`: lista solicitações do tipo revendedor, pesquisa/filtro, detalhes, aprovação e recusa com motivo. A migração `202612210007_reseller_management.sql` usa RPCs autorizadas a perfis ativos nível 0/10; aprovação transacional cria perfil `customer` legado com nível 30, registra administrador e data e não sobrescreve perfil com outras permissões.
- Menu de não administradores restringido ao Dashboard; rotas Cadastro e Estoque exigem administrador até existir portal específico. Aprovar habilita login, mas portal de revendedor, estoque, pedidos, comissões, financeiro e gestão de suspensão ainda não estão implementados. Aplicar migração manualmente no Supabase e verificar RLS/fluxo completo; não aplicado nem testado no remoto. Versão `1.0.49`.

## Identificação do menu (21/12/2026)
- Revendedores usa ícone de loja. Itens do menu e Sair exibem o nome ao passar o mouse ou receber foco pelo teclado, inclusive no modo recolhido. Versão `1.0.50`.

## PDV inicial (21/12/2026)
- Adicionado menu PDV destacado e rota administrativa. Busca por código, SKU, código de barras e descrição; leitor de teclado com Enter, carrinho, cadastro rápido de clientes, Pix, dinheiro, cartão e fiado com cliente e vencimento. Cliente do PDV usa tabela própria inicial; integração ao cadastro geral permanece pendente.
- `202612210008_pdv.sql` cria tabelas protegidas e funções transacionais de estoque/venda com idempotência, snapshots, validação de preço e margem, e histórico de baixa. Pagamentos são registros manuais, não processam cobrança; fiado é registrado como pendência sem rotina de recebimento. Estoque e preços precisam estar configurados.
- Migração precisa ser aplicada manualmente e o fluxo testado no Supabase/maquininha antes de uso. Sem descontos, reservas, câmera, parcelas, emissão fiscal ou comprovante de pagamento nesta etapa. Versão `1.0.51`.

## Reservas do PDV (21/12/2026)
- A migração `202612210009_pdv_reservations.sql`, dependente da `202612210008_pdv.sql`, adiciona reservas por cliente, retomada, cancelamento e conclusão transacional. Uma reserva não baixa nem garante estoque; preço e disponibilidade são conferidos ao retomá-la e na venda. A conclusão bloqueia a reserva para evitar venda duplicada e o salvamento usa identificador de repetição.
- As migrações não foram aplicadas ou testadas no banco remoto. Descontos, parcelas, câmera, recebimento de fiado, integração ao cadastro geral de clientes e emissão fiscal permanecem pendentes. Pagamentos registrados não são processados por maquininha. Versão `1.0.52`.

## Estoque inicial no cadastro (21/12/2026)
- Cadastro e duplicação recebem quantidade inteira não negativa, inicialmente zero. A migração `202612210010_product_initial_stock.sql` grava o saldo e um registro do estoque inicial na mesma transação de criação, inclusive para produtos importados após sua aplicação. A edição mostra saldo atual e estoque inicial bloqueados, seguindo a referência Scaglioni; o ajuste posterior requer movimentação, que ainda não está implementada.
- Produtos anteriores à migração exibem estoque inicial não registrado, pois o saldo atual não comprova seu valor original. O modal exige a nova função no banco antes de permitir salvar; executar a migração no Supabase antes do uso. A migração não foi aplicada ou testada no remoto. Versão `1.0.53`.

## Tabela de cadastro (21/12/2026)
- A tabela de cadastro exibe a coluna ordenável Estoque, com o saldo físico atual. O campo Localização foi removido do modal compartilhado; seu valor existente continua sendo preservado ao editar um produto. Versão `1.0.54`.

## Edição temporária do saldo de estoque (22/12/2026)
- O modal de edição permite alterar diretamente a quantidade atual em estoque; o valor é enviado no formulário e salvo junto aos demais dados do produto. O estoque inicial permanece bloqueado e inalterado.
- Essa liberação temporária não cria histórico de movimentação. Usar até que o fluxo auditável de entradas, saídas e ajustes seja implementado.
- Versão `1.0.55`. Build e publicação pendentes.
- 22/12/2026: corrigido o fluxo do modal de edição para validar saldo inteiro e aguardar a atualização da listagem antes de fechar; falhas de recarga permanecem visíveis no modal. A migração `202612220001_edit_current_stock.sql` atualiza o saldo no servidor. Ainda é necessário aplicar a migração e implantar `product-gallery-save` no Supabase; o comportamento remoto não foi validado. Versão `1.0.56`.
- 22/12/2026: adicionados logs temporários no modal (`[produto:estoque]`) para distinguir valor digitado, payload antes do envio, resposta do gateway e falha. O log não inclui nome, CPF, e-mail ou credenciais. Versão `1.0.57`; build pendente.
- 22/12/2026: logs do teste mostraram envio de `stock_quantity` e resposta de sucesso contendo apenas ID/código. Criada migração `202612220002_save_product_stock_result.sql` para fazer a RPC de produto e galeria retornarem também o saldo salvo; o frontend rejeita confirmação sem esse valor. Aplicação da migração e deploy da Edge Function seguem pendentes. Versão `1.0.58`.
- 22/12/2026: nova regra para aumento de saldo acima do inicial: exige desbloqueio explícito e justificativa, com validação repetida no servidor. A migração `202612220003_stock_audit_override.sql` cria trilha protegida com usuário, CPF da solicitação aprovada, data/hora, saldo anterior/novo, inicial e justificativa. Aplicar após `202612220002`; deploy de `product-gallery-save` e teste remoto ainda pendentes. Versão `1.0.59`.
- 22/12/2026: refinada regra de saldo: o campo fica bloqueado inicialmente; ultrapassar estoque inicial requer desbloqueio explícito e justificativa. Migração `202612220003_stock_audit_override.sql` verifica regra no servidor e registra CPF, usuário, timestamp, saldos anterior/novo, estoque inicial e justificativa em tabela privada. A migração anterior `202612220002` precisa estar aplicada. Build passou; aplicar migração e reimplantar `product-gallery-save` antes de validar em produção. Versão `1.0.60`.
- 22/12/2026: refinada a regra conforme orientação: campo de saldo inicia bloqueado; toda alteração de saldo exige desbloqueio e justificativa, e aumento acima do estoque inicial é recusado pelo servidor sem ambos. Migração `202612220003_stock_audit_override.sql` cria auditoria privada com CPF consultado por `auth.uid()`, timestamp do banco e saldos anterior/novo. Edge Function encaminha JWT autenticado à RPC para auditoria. Aplicar migração e reimplantar `product-gallery-save`; validação remota pendente. Versão `1.0.61`.
- 22/12/2026: correção de interface após revisão do usuário: `Quantidade em estoque` (saldo físico atual) permanece editável; `Estoque inicial` continua bloqueado. O desbloqueio refere-se apenas à autorização para exceder o estoque inicial e exige justificativa, validada no servidor e registrada na auditoria. Versão `1.0.62`; build passou.
- 22/12/2026: esclarecida semântica: quantidade editada é sempre o saldo físico atual e pode ficar abaixo/acima do inicial por consumo, achados, compras ou correções. Estoque inicial permanece somente leitura. Desbloqueio e justificativa são exigidos apenas quando o saldo novo excede o inicial; alterações permanecem auditadas. Versão `1.0.63`.
- 22/12/2026: rótulo do campo bloqueado alterado para `Total acumulado`, representando o total histórico de peças; campo `Quantidade em estoque` permanece como saldo físico atual. Versão `1.0.64`.

## Continuidade de edição de estoque — estado em 22/12/2026

### Decisão funcional confirmada pelo usuário
- `Quantidade em estoque` representa o saldo físico atual, isto é, quantas peças existem hoje. Pode subir ou descer conforme compras, consumo, perdas, peças encontradas e correções.
- `Total acumulado` representa o total de peças que a empresa já teve/tem ao longo do tempo. Exemplo aprovado: inicial 15; encontrar 5 peças eleva o acumulado para 20; receber 25 peças eleva o acumulado para 45. O usuário esclareceu que esse campo também deve ser editável.
- O usuário pediu que alterações relevantes registrem CPF do operador, data/hora e valores alterados para auditoria.

### O que foi feito e publicado hoje
- `3c83e26`: manteve o saldo físico editável no modal.
- `b7d554c`: documentou a semântica do saldo físico e do acumulado.
- `9978aea`: renomeou o rótulo do antigo estoque inicial para `Total acumulado`.
- Commits anteriores de hoje prepararam migrações para salvar/retornar saldo físico, auditoria de saldo e desbloqueio com justificativa. Build local passou em `1.0.61`/`1.0.62`/`1.0.63`/`1.0.64`, conforme a etapa. Isso não comprova que SQL ou Edge Function tenham sido aplicados no Supabase.

### Estado incompleto no workspace ao encerrar esta etapa
- Após o usuário apontar que `Total acumulado` continuava bloqueado, começou-se uma alteração local para torná-lo editável e adicioná-lo ao payload. O frontend ainda não foi validado; há alterações locais em `src/ProductModal.jsx` e `supabase/migrations/202612220003_stock_audit_override.sql` que não foram commitadas nem publicadas.
- A alteração local da migração de auditoria está incompleta e pode conter trechos de newline literal. Não executar nem publicar sem revisão. O campo acumulado ainda não tem fluxo de gravação confiável e auditoria validada.
- A versão do `package.json` segue `1.0.64`; o trabalho incompleto local não foi versionado.

### Próximos passos obrigatórios
1. Preservar e inspecionar as alterações locais antes de editar; corrigir o campo `Total acumulado` para ser editável e carregar/gravar seu valor corretamente em `product_initial_stocks.quantity`.
2. Ampliar a auditoria para guardar, em eventos separados ou campos distintos, saldo físico anterior/novo e total acumulado anterior/novo; operador, CPF resolvido no servidor por `auth.uid()`, timestamp do banco e justificativa quando aplicável. A tabela de auditoria deve permanecer inacessível diretamente a `anon`/`authenticated`.
3. Definir regra segura para edição do acumulado. O campo deve poder ser corrigido/aumentado conforme decisão do usuário; alterações precisam ser auditadas. Não inferir nem substituir o saldo físico automaticamente ao editar o acumulado.
4. Verificar que a regra de desbloqueio e justificativa incide sobre a mudança que ultrapassa a referência acumulada, sem desabilitar o campo físico atual por engano.
5. Revisar e testar em conjunto `202612220002_save_product_stock_result.sql`, `202612220003_stock_audit_override.sql` e `supabase/functions/product-gallery-save/index.ts`, inclusive passagem do JWT para obter CPF associado ao Auth user. Não reaplicar `202612220001` integralmente: versões históricas criavam tabela/gatilho já existentes.
6. Incrementar a versão somente no próximo conjunto de alterações de código, mantendo package e lock consistentes; atualizar este guia.
7. Rodar build e `git diff --check`; fazer commit/push somente dos arquivos concluídos. Depois, informar ao usuário os SQL e deploys necessários. SQL, Edge Function e comportamento remoto não estão confirmados como aplicados.

## Estado após pedido para liberar Total acumulado (23/12/2026)
- O usuário esclareceu que `Total acumulado` também deve ser editável; a confirmação mais recente substitui a descrição anterior que o tratava como somente leitura. O campo continua representando o acumulado histórico, enquanto `Quantidade em estoque` continua sendo o saldo físico atual. Alterar o acumulado não deve mudar automaticamente o saldo físico.
- Existe uma alteração local em `src/ProductModal.jsx` que carrega `product_initial_stocks.quantity` para `accumulated_quantity` e apresenta esse input como editável. Isso só cobre a interface/payload; não foi validado por build e não há confirmação de gravação no banco.
- Há alterações locais em `supabase/migrations/202612220001_edit_current_stock.sql` e `supabase/migrations/202612220003_stock_audit_override.sql`. A terceira migração contém atualmente fragmentos literais `` `r`n `` e está inválida. Não executar, commitar ou publicar essas migrações sem reescrevê-las e validá-las.
- O salvamento do campo acumulado ainda não está implementado de forma confiável. A correção pendente deve validar número inteiro não negativo, atualizar/inserir `product_initial_stocks.quantity` na mesma transação do produto e manter separado `products.stock_quantity`.
- A auditoria pendente deve registrar qualquer mudança no saldo físico e/ou no total acumulado, com valores anteriores e novos de ambos quando aplicável, CPF ligado ao `auth.uid()` obtido no servidor, usuário, timestamp do banco e justificativa para exceções. A tabela deve permanecer privada para chamadas diretas de `anon` e `authenticated`.
- Neste pedido foi atualizado e commitado somente este guia. Nenhuma mudança de código, migração ou versão foi incluída no commit de documentação. As alterações locais acima permanecem preservadas e não publicadas.

## Carga manual de teste (23/12/2026)
- Preparado `supabase/manual/PREENCHER_DADOS_TESTE_20261223.sql` para atribuir a todos os produtos saldo físico aleatório inteiro de 0 a 20 e preço aleatório de R$ 9,89 a R$ 150,00. A carga registra valores anteriores e novos em tabela privada de backup e falha se executada novamente; não altera total acumulado. Não há confirmação de execução no banco remoto.
- A operação é destinada a testes e atualiza diretamente os produtos, sem passar pelo fluxo de auditoria em desenvolvimento. O backup específico não substitui o histórico de auditoria da aplicação. Valores aleatórios podem não respeitar a margem mínima definida para cada produto.

## Solicitação de orçamentos e reserva real (23/12/2026)
- Requisitos e necessidades de integração registrados em `docs/ORCAMENTOS_E_RESERVAS.md`. A reserva pendente existente no PDV não bloqueia estoque; antes de oferecer reserva de orçamento como funcional, é obrigatório integrar a regra ao banco, ao PDV e aos demais caminhos de redução do saldo. Implementação, testes e aplicação no Supabase permanecem pendentes.

## Prazo de reserva e separação (23/12/2026)
- Decisão do usuário: reserva permanece até cancelamento explícito por administrador; o prazo contado da data do orçamento serve apenas para alertas e contador colorido. Pedido aprovado segue para fila de separação em cards, com atribuição exclusiva de operador e ação de marcar pronto. Esses fluxos ainda não estão implementados.
- Implementada a página administrativa Configurações para informar o prazo de alerta em dias, sem prazo padrão presumido. Aplicar `202612230001_reservation_settings.sql` no Supabase para habilitar a gravação; migração não aplicada nem testada no remoto. O contador e a integração com orçamentos dependem de implementação futura. Versão `1.0.65`.

## Primeira implementação de orçamento e separação (23/12/2026)
- `202612230002_quotes.sql` cria estruturas e funções de orçamento, acesso por link, resposta, reservas e separação. A proteção de saldo nos produtos impede saídas abaixo do reservado, incluindo o PDV; a listagem do PDV retorna saldo disponível e a página Estoque carrega a quantidade reservada. A reserva não baixa o estoque físico e permanece até o cancelamento explícito do administrador.
- Interfaces administrativas e pública permitem criação/edição de pendentes, filtros, arquivamento, compartilhamento por link, aprovação/recusa, escolha de entrega, acompanhamento e separação com atribuição exclusiva. O alerta usa a configuração de prazo existente. Etapas de pagamento, retirada/envio e recebimento são marcações manuais; não processam cobrança nem registram venda ou saída de estoque. A edição de aprovados/recusados não está implementada.
- Migrações `202612230001_reservation_settings.sql` e `202612230002_quotes.sql` devem ser verificadas e aplicadas nessa ordem em ambiente de teste. Não há confirmação de implantação remota; o link exige endereço acessível pelo cliente. `npm run test:quotes` valida com PGlite reserva, proteção de saldo/PDV, aprovação com e sem estoque, recusa, invalidar link, etapas, atribuição e permissões. Concorrência real, navegador e Supabase remoto ainda não foram testados. Versão `1.0.66`.

## Verificação do orçamento no Supabase (23/12/2026)
- O usuário informou ter concluído o passo de aplicação. A função pública remota `jd_quote_public` respondeu HTTP 200 com resultado nulo para um identificador inexistente; consultas anônimas à lista e à tabela de orçamentos retornaram HTTP 401. Isso confirma somente esses pontos, não o fluxo autenticado completo, a concorrência ou o comportamento visual.
- O link de acompanhamento pode ser copiado também após aprovação ou recusa, e a página pública exibe observações já enviadas. Não foram alteradas funções do banco nesta etapa. Versão `1.0.67`.

## Busca de produtos e clientes no orçamento (23/12/2026)
- Modal compartilhado busca produtos por nome, código, SKU e código de barras; Enter adiciona correspondência exata única ou único resultado, limpa e mantém foco no campo. Leituras repetidas incrementam quantidade; códigos ambíguos exigem seleção. Fotos principais aparecem centralizadas em quadros quadrados, sem corte. O leitor deve funcionar como teclado com sufixo Enter.
- Cliente é selecionado por nome, CPF ou CNPJ e exibe nome, documentos e telefone. Cadastro rápido usa `jd_pdv_customers`, agora com CNPJ; não está integrado à tabela geral `clients`, cujo esquema não foi confirmado. CPF/CNPJ são conferidos por tamanho e duplicidade, sem validação dos dígitos verificadores. Orçamentos antigos sem vínculo exigem selecionar um cliente ao editar.
- Aplicar `202612230003_quote_search.sql` após `202612230002_quotes.sql`; não aplicado nem testado no remoto. `npm run test:quote-search`, `npm run test:quotes` e build passaram; não foram testados leitor físico nem navegador. Versão `1.0.68`.
