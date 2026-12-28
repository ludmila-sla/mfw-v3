# MFW — Rede Social Literária

> Uma rede social para quem escreve, lê e compartilha histórias.

**Status:** Planejamento e definição de arquitetura  
**Modelo de negócio:** Publicidade e assinatura mensal  
**Identidade visual:** Roxo, cinza e preto  
**Público-alvo:** Autores independentes e leitores

---

## 1. Sobre o projeto

O **MFW** é uma rede social literária que tem como objetivo aproximar autores e leitores, democratizar a publicação independente e criar um ambiente para descoberta, compartilhamento e leitura de obras.

A plataforma não será apenas um catálogo de livros com um leitor integrado. A proposta é construir uma comunidade literária, na qual os usuários possam publicar, acompanhar autores, compartilhar interesses, organizar suas leituras, comentar obras e descobrir novos conteúdos.

Autores poderão publicar suas obras sem exclusividade, mantendo a liberdade de disponibilizá-las em outras plataformas.

Os leitores terão acesso a uma experiência de leitura própria, personalizável e integrada aos recursos sociais da plataforma.

O MFW será monetizado por meio de publicidade e assinaturas mensais. Parte da receita das assinaturas será destinada aos autores, proporcionalmente ao tempo de leitura elegível de suas obras.

O projeto começará com uma estrutura de operação enxuta, mas deverá ser arquitetado para crescer progressivamente, suportando muitos usuários simultâneos e operações concorrentes.

## 2. Objetivos

- Democratizar a publicação de livros e histórias independentes.
- Aproximar autores e leitores.
- Construir uma comunidade literária.
- Oferecer uma experiência de leitura confortável e personalizável.
- Permitir que usuários acompanhem autores e outros leitores.
- Facilitar a descoberta de obras e novos escritores.
- Criar mecanismos transparentes de remuneração para autores.
- Construir um modelo de negócio sustentável.
- Garantir segurança, disponibilidade e capacidade de expansão.

## 3. Tipos de usuários

### 3.1. Leitores

Poderão:

- Criar e gerenciar uma conta.
- Criar um perfil público.
- Seguir autores e outros leitores.
- Acompanhar atividades e notificações.
- Descobrir e pesquisar livros.
- Ler obras disponíveis na plataforma.
- Personalizar a experiência de leitura.
- Acompanhar o progresso das leituras.
- Criar listas de leitura.
- Salvar livros como favoritos.
- Avaliar e comentar obras.
- Participar de discussões por capítulo e parágrafo.
- Utilizar leitura offline quando forem assinantes.

### 3.2. Autores

Poderão:

- Criar e personalizar seus perfis.
- Publicar e gerenciar livros.
- Criar, editar, ordenar e excluir capítulos.
- Salvar obras como rascunhos.
- Acompanhar estatísticas de leitura.
- Participar das discussões de suas obras.
- Moderar os comentários publicados em seus livros.
- Consultar valores gerados por publicidade e assinaturas.
- Consultar saldo e histórico de repasses.
- Seguir e interagir com outros usuários.

A publicação no MFW não exigirá exclusividade.

### 3.3. Administradores e moderadores

Serão responsáveis pela administração da plataforma, incluindo:

- Gerenciamento de usuários.
- Análise de denúncias.
- Moderação de conteúdo.
- Análise de violações de direitos autorais.
- Aplicação de medidas administrativas.
- Gerenciamento de classificações e categorias.
- Acompanhamento de indicadores e relatórios.
- Gerenciamento das configurações da plataforma.

Haverá dois papéis: administrador e moderador. As permissões específicas de cada um serão definidas na etapa de administração.

### 3.4. Acesso à conta

- Entrada somente com login do Google.
- Verificação do número de celular por código SMS (provedor simulado até a contratação de um real).

---

## 4. Rede social literária

A dimensão social será parte central do MFW, e não apenas um complemento ao leitor.

### 4.1. Perfis públicos

Os usuários poderão possuir perfis públicos contendo informações como:

- Nome de exibição.
- Nome de usuário único.
- Foto de perfil.
- Biografia.
- Obras publicadas, quando aplicável.
- Listas de leitura públicas.
- Seguidores.
- Seguindo.
- Atividades públicas, conforme as configurações de privacidade que forem definidas.

O perfil deverá permitir que outros usuários conheçam o autor ou leitor e acompanhem suas atividades na plataforma.

### 4.2. Seguidores

Os usuários poderão seguir outros usuários.

O relacionamento de seguidores permitirá:

- Acompanhar autores favoritos.
- Descobrir novos escritores.
- Acompanhar atividades de outros leitores.
- Receber notificações de atividades relevantes.

Os perfis são públicos e um usuário poderá bloquear outro. Não haverá contas privadas.

### 4.3. Listas de leitura

Os leitores poderão organizar obras em listas próprias.

As listas poderão ser utilizadas para organizar leituras, recomendações e livros de interesse.

A proposta contempla listas públicas e privadas, com possibilidade de compartilhamento das listas públicas.

Os detalhes de edição, ordenação e colaboração em listas serão definidos posteriormente.

### 4.4. Notificações

A plataforma terá um sistema de notificações para informar os usuários sobre atividades relevantes.

Exemplos:

- Novo seguidor.
- Novo comentário.
- Resposta a comentário.
- Curtida.
- Publicação de novo capítulo de um livro acompanhado.
- Interações relevantes nas obras.
- Avisos administrativos.
- Informações relacionadas à conta e assinatura.

As notificações deverão possuir mecanismos de leitura, controle de duplicidade e preferências de recebimento.

### 4.5. Feed e atividades

A plataforma deverá permitir que usuários acompanhem atividades de interesse dentro da comunidade literária.

O feed será cronológico. A avaliação de livros será de 1 a 5 estrelas. Os tipos de publicação permitidos e os critérios de recomendação ainda serão especificados.

---

## 5. Cadastro e gerenciamento de livros

Os autores poderão cadastrar livros contendo:

- Título.
- Sinopse.
- Categoria.
- Tags.
- Capa.
- Identificação do autor.
- Classificação indicativa.
- Avisos de conteúdo, quando aplicável.

Cada livro poderá conter diversos capítulos.

O gerenciamento deverá permitir:

- Criar capítulos.
- Editar capítulos.
- Excluir capítulos.
- Reordenar capítulos.
- Salvar alterações como rascunho.
- Publicar capítulos.
- Consultar o conteúdo publicado.

O conteúdo será estruturado em blocos e parágrafos identificáveis individualmente.

Essa estrutura permitirá associar comentários a trechos específicos e sincronizar o progresso de leitura sem depender de números de páginas fixos.

### 5.1. Estados de publicação

As obras poderão assumir os seguintes estados:

- **Publicado:** disponível para leitura.
- **Arquivado:** retirado da disponibilidade pública, mas preservado na conta do autor.
- **Em exclusão:** indisponível publicamente e dentro do período de cancelamento da exclusão.
- **Excluído:** obra removida definitivamente, respeitando obrigações legais e políticas de retenção.

A exclusão deverá tornar a obra indisponível imediatamente.

Será adotado um período de 30 dias para que o autor possa cancelar a solicitação de exclusão. Após esse prazo, a exclusão definitiva será processada, respeitando eventuais obrigações legais e registros que precisem ser preservados.

Arquivar uma obra não iniciará o processo de exclusão.

---

## 6. Leitor de livros

O MFW terá um leitor próprio, inspirado na experiência de leitura de dispositivos como o Kindle, mas com uma interface simplificada.

### 6.1. Personalização

O leitor deverá oferecer:

- Alteração do tamanho da fonte.
- Escolha da família tipográfica.
- Ajuste do espaçamento entre linhas.
- Ajuste das margens.
- Alteração da largura do conteúdo.
- Temas claro, escuro e sépia.

### 6.2. Navegação

- Avançar e retroceder capítulos.
- Consultar o índice.
- Acompanhar o progresso.
- Retomar a leitura de onde parou.
- Criar marcadores.
- Salvar livros como favoritos.
- Consultar o histórico de leitura.

### 6.3. Sincronização

- Salvamento automático do progresso.
- Sincronização entre dispositivos.
- Recuperação da última posição de leitura.

A paginação será calculada no próprio cliente, pois depende do dispositivo, tamanho da tela, fonte, margens e preferências do leitor.

O sistema não armazenará números de página como referência permanente. A posição será identificada por elementos estáveis do conteúdo, como capítulo, parágrafo e deslocamento dentro do bloco.

---

## 7. Comentários e interação nas obras

O MFW permitirá comentários em dois níveis.

### 7.1. Comentários em parágrafos

- Vinculados a um parágrafo específico.
- Independentes da paginação.
- Associados ao conteúdo por identificadores estáveis.

### 7.2. Comentários em capítulos

- Discussões gerais sobre o capítulo.
- Não vinculadas a um trecho específico.

### 7.3. Recursos dos comentários

As interações deverão contemplar:

- Curtidas.
- Respostas.
- Denúncias.
- Consulta das discussões.
- Participação do autor da obra.
- Marcação de spoiler.

### 7.4. Spoilers

Os leitores poderão sinalizar comentários como spoiler.

Comentários sinalizados serão exibidos em uma área separada e recolhida, identificada como conteúdo com spoiler.

O leitor poderá escolher se deseja abrir essa área e visualizar os comentários.

A sinalização não deverá impedir a publicação do comentário, apenas controlar sua exibição padrão.

### 7.5. Moderação pelo autor

O autor terá controle sobre os comentários publicados em suas próprias obras.

Poderá excluir qualquer comentário associado aos seus livros, inclusive comentários publicados por outros usuários.

Essa autonomia será limitada ao conteúdo de suas próprias obras. Não concederá ao autor poderes administrativos sobre contas ou publicações de terceiros.

A plataforma também manterá mecanismos gerais de denúncia e moderação administrativa.

### 7.6. Armazenamento

Os comentários, respostas, curtidas e denúncias serão armazenados em estruturas próprias, separadas dos documentos dos livros.

Essa separação permitirá paginação, indexação e crescimento independente das discussões.

Quando um autor editar um parágrafo:

- Seu identificador deverá ser preservado caso o conteúdo continue essencialmente o mesmo.
- Caso o trecho seja removido ou substancialmente alterado, os comentários associados poderão ser desvinculados ou sinalizados.

---

## 8. Conteúdo adulto e classificação indicativa

O MFW permitirá a publicação de conteúdo adulto, inclusive conteúdo sexual explícito +18, desde que devidamente classificado e sinalizado.

A plataforma deverá oferecer mecanismos para:

- Classificação indicativa das obras.
- Identificação de conteúdo sexual explícito.
- Identificação de violência e outros temas sensíveis.
- Avisos de conteúdo antes da leitura.
- Restrições de acesso a conteúdos inadequados para menores.
- Preferências de exibição e descoberta de conteúdo sensível.

A classificação deverá ser informada pelo autor no cadastro da obra, mas poderá ser revisada pela moderação.

A plataforma deverá estabelecer mecanismos de proteção de menores, incluindo controles de idade e regras de acesso.

A permissão de conteúdo adulto não significa ausência de moderação. Conteúdos ilegais, abusivos ou que violem as políticas da plataforma continuarão sujeitos a remoção.

O acesso a conteúdo +18 exige data de nascimento declarada e ativação nas preferências. Essa regra depende de validação jurídica antes da publicação.

As regras específicas de classificação, moderação e conformidade legal serão documentadas separadamente.

---

## 9. Monetização

O MFW utilizará dois modelos de receita.

### 9.1. Publicidade

A publicidade será exibida em diferentes áreas da plataforma:

- Entre capítulos.
- Em intervalos durante a leitura.
- Nas páginas de busca e descoberta de livros.

A experiência deverá evitar interrupções excessivas.

Diretrizes iniciais:

- Não interromper um parágrafo para exibir anúncios.
- Evitar vídeos obrigatórios e anúncios impossíveis de pular.
- Controlar a frequência de exibição.
- Identificar conteúdos patrocinados.
- Não impedir a leitura por falhas temporárias do fornecedor de anúncios.

A plataforma deverá centralizar as regras de publicidade para permitir ajustes de frequência e posicionamento sem alterações espalhadas por todo o sistema.

Leitores gratuitos precisarão de conexão com a internet para utilizar a experiência de leitura, pois o modelo gratuito será sustentado por publicidade.

O fornecedor será o Google (AdSense na web, AdMob no mobile), o que exige conta aprovada. A política do Google restringe conteúdo adulto: obras +18 não devem exibir esses anúncios.

A política de detecção de bloqueadores de anúncios e tratamento de indisponibilidade ainda será definida.

### 9.2. Assinatura

O MFW oferecerá uma assinatura mensal com os seguintes benefícios previstos:

- Remoção de anúncios.
- Possibilidade de leitura offline.
- Armazenamento local de capítulos já lidos ou baixados.
- Sincronização das sessões offline após o retorno da conexão.

Os valores, planos, limites de dispositivos e demais condições comerciais ainda serão definidos.

### 9.3. Remuneração dos autores

Parte da receita das assinaturas será destinada aos autores.

A distribuição será baseada no tempo de leitura elegível das obras, e não na quantidade de páginas ou capítulos lidos.

A proposta é utilizar um fundo mensal destinado aos autores.

O cálculo será proporcional:

`Participação do autor = tempo elegível das obras do autor / tempo elegível total da plataforma`

`Remuneração = participação do autor × fundo mensal destinado aos autores`

Os percentuais e valores efetivos serão definidos em uma etapa comercial futura.

### 9.4. Tempo de leitura elegível

O tempo de leitura não será calculado simplesmente pelo período em que um capítulo permanecer aberto.

O sistema deverá considerar elementos como:

- Estado ativo do aplicativo.
- Visibilidade da tela.
- Heartbeats periódicos.
- Progressão da leitura.
- Inatividade.
- Sessões simultâneas.
- Eventos duplicados.
- Padrões potencialmente artificiais.

O objetivo é estimar o tempo efetivo de leitura sem exigir que o usuário interaja constantemente com a tela.

A contabilização será baseada em eventos identificáveis e idempotentes.

Leituras offline poderão ser contabilizadas após a sincronização, mas precisarão passar por validações adicionais, pois os dados enviados pelo dispositivo não são totalmente confiáveis.

Os critérios serão configuráveis, com valores iniciais de: heartbeat a cada 30 segundos, pausa após 2 minutos sem interação e uma sessão de leitura por vez. Os limites antifraude definitivos ainda serão especificados.

### 9.5. Saques dos autores

O PIX será o meio de pagamento previsto para os repasses aos autores.

A intenção inicial é permitir saques sem um limite mínimo imposto pelo próprio MFW.

Entretanto, as regras definitivas dependerão de uma análise das taxas aplicáveis, exigências dos provedores de pagamento, obrigações tributárias e legislação brasileira.

O sistema financeiro deverá manter registros de todas as solicitações e movimentações de saque.

Assinaturas e saques usarão um provedor simulado até a escolha do provedor real.

---

## 10. Leitura offline

A leitura offline será um benefício exclusivo dos assinantes.

O usuário poderá baixar capítulos para leitura sem conexão, preferencialmente limitando o armazenamento aos conteúdos efetivamente acessados ou baixados.

Durante a leitura offline:

- O aplicativo armazenará os eventos localmente.
- O progresso será atualizado no dispositivo.
- Os eventos serão sincronizados quando a conexão retornar.
- O sistema validará os eventos antes de contabilizá-los para remuneração.

Os eventos deverão possuir identificadores únicos, informações de sessão, obra, período de leitura e tempo ativo estimado.

A implementação deverá considerar:

- Armazenamento local criptografado.
- Autorização vinculada à conta e ao dispositivo.
- Expiração das permissões offline.
- Limite de dispositivos.
- Sincronização segura.
- Validação de sequências e duração das sessões.
- Remoção de conteúdos quando a autorização de leitura deixar de existir, respeitando períodos de tolerância definidos.

Não será necessário implementar um DRM extremamente complexo, mas deverão existir mecanismos razoáveis para dificultar a distribuição não autorizada de conteúdo.

---

## 11. Direitos autorais e moderação

### 11.1. Direitos autorais

O autor continuará sendo o titular dos direitos sobre sua obra.

Ao publicar no MFW, concederá à plataforma uma licença para hospedar, armazenar, exibir e distribuir o conteúdo dentro dos serviços oferecidos.

Essa licença não será exclusiva.

O autor poderá publicar a mesma obra em outros serviços e plataformas.

Os termos de uso deverão estabelecer claramente:

- Direitos do autor.
- Licença concedida ao MFW.
- Uso de conteúdo para exibição e distribuição.
- Condições de remuneração.
- Retirada de obras.
- Encerramento de contas.
- Tratamento de dados e conteúdo após exclusão.

### 11.2. Denúncias de plágio

O sistema deverá permitir denúncias de possíveis violações de direitos autorais.

O processo deverá contemplar:

1. Registro da denúncia.
2. Identificação da obra denunciada.
3. Motivo e descrição da ocorrência.
4. Envio de evidências.
5. Análise por um moderador.
6. Possibilidade de manifestação do autor.
7. Decisão fundamentada.
8. Aplicação de medidas, quando necessário.
9. Possibilidade de recurso.

O autor denunciado terá 7 dias para se manifestar, e o prazo para recurso é de 10 dias após a decisão.

A detecção automatizada poderá auxiliar a análise, mas não deverá ser responsável isoladamente por decisões definitivas de remoção.

### 11.3. Reincidência

Em casos confirmados de plágio ou outras violações graves, poderão ser aplicadas medidas como:

- Remoção da obra.
- Suspensão da conta.
- Encerramento da conta.
- Bloqueio de novos cadastros associados a dados utilizados em fraudes ou violações.

A utilização e retenção de dados pessoais para prevenir reincidência deverá respeitar a LGPD, com finalidade documentada, acesso restrito, proporcionalidade e prazo de retenção adequado.

### 11.4. Qualidade textual

A plataforma poderá identificar textos com problemas ortográficos e gramaticais e recomendar ferramentas de correção, inclusive soluções baseadas em inteligência artificial.

Essas recomendações não deverão resultar automaticamente na reprovação de uma obra.

A avaliação deverá considerar diálogos, regionalismos, linguagem coloquial e escolhas estilísticas.

---

## 12. Identidade visual

A identidade visual do MFW utilizará uma paleta composta por:

- Roxo.
- Cinza.
- Preto.

O projeto já possui uma logo, que será incorporada posteriormente aos materiais e interfaces.

Os códigos de cores, tipografia institucional, variações da logo, ícones e demais elementos do design system serão documentados em uma etapa específica.

A interface deverá priorizar:

- Legibilidade.
- Conforto durante a leitura.
- Consistência visual.
- Acessibilidade.
- Responsividade.
- Boa experiência em dispositivos móveis e desktop.

O leitor poderá possuir temas próprios, sem ficar limitado à paleta visual principal da plataforma.

---

## 13. Arquitetura geral

O MFW será estruturado inicialmente em dois serviços principais, com responsabilidades independentes.

A proposta é manter uma arquitetura modular, preparada para expansão, sem introduzir complexidade operacional desnecessária no início.

### 13.1. MFW Core

Responsável pelas funcionalidades principais da plataforma.

Responsabilidades:

- Cadastro e autenticação de usuários.
- Perfis públicos.
- Relacionamentos entre seguidores.
- Listas de leitura.
- Notificações.
- Feed e atividades sociais.
- Livros e capítulos.
- Publicação e edição de conteúdo.
- Busca e descoberta.
- Comentários e interações.
- Favoritos e histórico.
- Progresso de leitura.
- Eventos de leitura.
- Moderação.
- Integração com publicidade.
- Comunicação com o serviço financeiro.

Tecnologias aprovadas:

- Erlang/OTP.
- MongoDB.
- Redis.

### 13.2. MFW Financial

Responsável pelas operações financeiras e comerciais.

Responsabilidades:

- Assinaturas.
- Cobranças.
- Pagamentos.
- Controle de receitas.
- Registro de transações.
- Ledger financeiro.
- Cálculo de remuneração dos autores.
- Saldos pendentes e disponíveis.
- Repasses via PIX.
- Estornos.
- Histórico financeiro.
- Integração com provedores de pagamento.

Tecnologias aprovadas:

- Erlang/OTP.
- PostgreSQL.

O serviço financeiro deverá possuir um ledger auditável, com registros imutáveis das movimentações financeiras.

A comunicação com o Core ocorrerá por contratos e eventos, sem acesso direto ao banco de dados do outro serviço.

### 13.3. Comunicação entre serviços

A comunicação deverá utilizar mecanismos assíncronos para operações que não exigem resposta imediata.

RabbitMQ é o candidato inicial para mensageria, mas sua adoção definitiva ainda depende da validação da arquitetura e das necessidades operacionais.

A implementação deverá considerar:

- Eventos identificáveis.
- Idempotência.
- Retentativas.
- Filas de mensagens com falha.
- Recuperação de eventos.
- Controle de concorrência.
- Backpressure.
- Monitoramento.

O Core deverá utilizar o padrão Transactional Outbox para evitar a perda de eventos entre a persistência dos dados e a publicação das mensagens.

O Financial deverá tratar eventos de maneira idempotente, evitando contabilizações duplicadas.

### 13.4. Isolamento dos bancos

Cada serviço será responsável exclusivamente pelo seu banco de dados.

- MFW Core: MongoDB.
- MFW Financial: PostgreSQL.

Nenhum serviço poderá consultar diretamente o banco do outro.

A integração deverá ocorrer exclusivamente por interfaces e contratos de comunicação definidos.

### 13.5. Redis

Redis será utilizado para dados temporários e operações que não exigem persistência definitiva.

Possíveis utilizações:

- Cache.
- Controle temporário de sessões.
- Coordenação.
- Rate limiting.
- Dados temporários de leitura.
- Controle de operações concorrentes, quando necessário.

Redis não será a fonte definitiva de dados financeiros ou de conteúdo literário.

### 13.6. Armazenamento de arquivos

Capas, imagens e outros arquivos não deverão ser armazenados diretamente nos documentos principais do banco de dados.

Será utilizado um serviço de Object Storage compatível com S3, acompanhado de CDN para distribuição dos arquivos.

O provedor e a infraestrutura específica ainda serão definidos.

---

## 14. Aplicações

O MFW terá uma aplicação web e uma aplicação mobile.

### 14.1. Web

Tecnologias aprovadas:

- Next.js.
- React.
- TypeScript.

A aplicação web será responsável pela experiência de navegação, descoberta, leitura, gerenciamento de obras e administração, conforme as permissões de cada usuário.

### 14.2. Mobile

Tecnologias aprovadas:

- React Native.
- TypeScript.

A aplicação mobile deverá oferecer as principais funcionalidades disponíveis na web, com atenção especial à experiência de leitura, sincronização e funcionamento offline.

### 14.3. Contratos de comunicação

As aplicações deverão consumir APIs e contratos documentados.

Os contratos compartilhados deverão descrever:

- Endpoints.
- Estruturas de requisição.
- Estruturas de resposta.
- Eventos.
- Códigos de erro.
- Autenticação.
- Versionamento.

O compartilhamento de contratos não deverá resultar no compartilhamento de regras de negócio ou entidades internas entre serviços.

---

## 15. Organização do código

A proposta inicial é utilizar um monorepositório, mantendo os componentes independentes e permitindo deploy separado.

A organização deverá separar claramente:

- MFW Core.
- MFW Financial.
- Aplicação Web.
- Aplicação Mobile.
- Contratos compartilhados.
- Documentação.
- Infraestrutura e configurações operacionais.

A estrutura definitiva de diretórios será definida durante o planejamento técnico.

O monorepositório não significa que todos os componentes deverão ser executados ou implantados juntos.

Cada serviço deverá possuir seu próprio ciclo de desenvolvimento, testes, versionamento de artefatos e implantação.

---

## 16. Tecnologias e versões de referência

As tecnologias abaixo foram aprovadas para a arquitetura inicial.

A política será utilizar as versões estáveis mais recentes e com suporte ativo no momento da implementação, evitando versões experimentais em produção.

Referência consultada em **28/12/2026**:

| Tecnologia | Versão de referência | Finalidade |
|---|---:|---|
| Erlang/OTP | 29.2.1 | Backend |
| TypeScript | 7.1 | Linguagem das aplicações frontend |
| Node.js | 26 LTS | Ambiente de execução do frontend |
| Next.js | 16.5.2 | Aplicação web |
| React Native | 0.89.1 | Aplicação mobile |
| MongoDB | 9.0.9 | Banco do Core |
| PostgreSQL | 19.0 | Banco financeiro |
| Redis | 8.12 | Cache e coordenação |
| RabbitMQ | A definir | Mensageria, caso aprovado |

As versões acima são referências iniciais, não uma obrigação de utilizar versões incompatíveis entre si.

Antes da implementação, será necessário validar:

- Compatibilidade entre Erlang/OTP e os drivers de MongoDB e PostgreSQL.
- Compatibilidade entre Next.js, React e TypeScript.
- Compatibilidade entre React Native e o ecossistema mobile.
- Suporte ativo e correções de segurança.
- Compatibilidade entre dependências.
- Maturidade e manutenção das bibliotecas escolhidas.

A seleção de bibliotecas Erlang deverá priorizar:

- Compatibilidade com Erlang/OTP.
- Manutenção ativa.
- Documentação.
- Segurança.
- Maturidade.
- Desempenho.
- Facilidade de manutenção.

Não serão adotadas bibliotecas de Elixir como dependências presumidas de um projeto Erlang puro. Qualquer exceção deverá ser avaliada explicitamente.

---

## 17. Escalabilidade e desempenho

Embora o projeto comece com uma infraestrutura pequena, deverá ser desenvolvido considerando crescimento futuro.

Princípios:

- Serviços independentes.
- Possibilidade de escalabilidade horizontal.
- Processamento assíncrono de tarefas.
- Controle de concorrência.
- Limites de consumo de recursos.
- Cache para operações de leitura frequentes.
- Paginação de consultas.
- Índices adequados.
- Separação de operações críticas e não críticas.
- Monitoramento de desempenho.
- Recuperação de falhas.

O sistema deverá suportar muitos leitores simultâneos sem exigir que cada requisição de leitura execute operações financeiras ou processamentos pesados.

Operações de leitura, comentários, publicidade, contabilização e pagamentos deverão possuir fluxos de processamento adequados às suas características.

A arquitetura deverá priorizar simplicidade operacional no início, evitando a adoção prematura de Kubernetes, Kafka ou infraestrutura distribuída desnecessária.

---

## 18. Segurança e proteção de dados

A plataforma deverá considerar segurança desde o início do desenvolvimento.

Requisitos previstos:

- Autenticação segura.
- Autorização baseada em permissões.
- Proteção das APIs.
- Rate limiting.
- Validação de entradas.
- Proteção contra operações duplicadas.
- Armazenamento seguro de credenciais.
- Criptografia de informações sensíveis.
- Logs de auditoria.
- Controle de acesso administrativo.
- Backups.
- Monitoramento de atividades suspeitas.

O tratamento de dados pessoais deverá respeitar a Lei Geral de Proteção de Dados (LGPD).

Informações financeiras deverão possuir controles adicionais de integridade, rastreabilidade e auditoria.

A plataforma também deverá definir regras de privacidade para perfis, seguidores, listas de leitura, atividades e notificações.

---

## 19. Testes e qualidade

O desenvolvimento deverá possuir uma estratégia de testes proporcional à complexidade de cada funcionalidade.

Categorias previstas:

- Testes unitários.
- Testes de integração.
- Testes de API.
- Testes de contratos.
- Testes de concorrência.
- Testes de segurança.
- Testes de desempenho.
- Testes de ponta a ponta.

As operações financeiras, os cálculos de remuneração, a contabilização de leitura e a comunicação entre serviços deverão receber atenção especial.

O objetivo não será maximizar a quantidade de testes, mas garantir cobertura efetiva das regras de negócio, dos fluxos críticos e dos cenários de falha.

---

## 20. Observabilidade e operação

A plataforma deverá possuir mecanismos para acompanhar o funcionamento dos serviços.

A estratégia deverá contemplar:

- Logs estruturados.
- Métricas.
- Rastreamento de requisições.
- Identificação de falhas.
- Monitoramento de filas.
- Monitoramento de banco de dados.
- Alertas.
- Auditoria financeira.
- Indicadores de disponibilidade.

Será necessário conseguir rastrear uma operação desde sua origem até o processamento final, especialmente quando envolver eventos entre o Core e o Financial.

---

## 21. Documentação

A documentação deverá acompanhar o desenvolvimento.

Documentos previstos:

- Arquitetura geral.
- Decisões arquiteturais (ADRs).
- Regras de negócio.
- Contratos das APIs.
- Contratos dos eventos.
- Modelagem dos dados.
- Fluxos financeiros.
- Política de remuneração.
- Política de publicidade.
- Política de moderação.
- Política de direitos autorais.
- Política de privacidade.
- Termos de uso.
- Procedimentos operacionais.
- Estratégia de testes.

Decisões importantes deverão ser registradas para evitar que regras sejam definidas informalmente e se percam durante a evolução do projeto.

---

## 22. Pontos pendentes de definição

Os seguintes assuntos ainda precisam ser discutidos e formalizados antes da implementação.

### 22.1. Produto e experiência social

- Tipos de atividades que poderão ser publicadas.
- Denúncias de perfis.
- Preferências de notificações.
- Regras de colaboração e compartilhamento de listas.
- Recomendações de livros e usuários.

### 22.2. Conteúdo adulto

- Validação jurídica da regra de idade.
- Classificação indicativa.
- Regras específicas para conteúdo sexual explícito.
- Avisos de conteúdo.
- Filtros de descoberta.
- Restrições para menores.
- Procedimentos de moderação.

### 22.3. Monetização

- Valor da assinatura.
- Planos disponíveis.
- Percentual destinado aos autores.
- Regras de cálculo do fundo mensal.
- Limites antifraude definitivos.
- Regras definitivas de saque.
- Taxas e tratamento tributário.
- Provedor de pagamento.

### 22.4. Publicidade

- Formatos aceitos.
- Frequência máxima.
- Intervalos entre anúncios.
- Tratamento de bloqueadores de anúncios.
- Regras para indisponibilidade dos fornecedores.

### 22.5. Administração e moderação

- Estrutura do painel administrativo.
- Permissões de administrador e moderador.
- Processo de análise de denúncias.
- Prazo para a moderação analisar denúncias.
- Política de reincidência.
- Relatórios administrativos.

### 22.6. Arquitetura e infraestrutura

- Validação dos drivers Erlang.
- Confirmação da adoção do RabbitMQ.
- Provedor de Object Storage.
- Provedor de CDN.
- Hospedagem e infraestrutura.
- Estratégia de deploy.
- Estratégia de backups.
- Política de versionamento dos contratos.

---

## 23. Princípios do projeto

O desenvolvimento do MFW deverá seguir estes princípios:

1. **Comunidade:** a plataforma deverá estimular a interação entre autores e leitores.
2. **Independência dos autores:** nenhuma exclusividade será exigida para publicação.
3. **Experiência do leitor:** a leitura deverá ser confortável, personalizável e acessível.
4. **Liberdade criativa:** diferentes gêneros, estilos e conteúdos poderão coexistir, respeitando as políticas da plataforma.
5. **Remuneração transparente:** os critérios de distribuição de receita deverão ser documentados e auditáveis.
6. **Integridade financeira:** nenhuma operação financeira poderá depender de dados não validados ou de processamento duplicado.
7. **Escalabilidade consciente:** a arquitetura deverá permitir crescimento sem complexidade prematura.
8. **Segurança desde o início:** proteção de dados e controle de acesso serão requisitos fundamentais.
9. **Manutenção sustentável:** decisões técnicas deverão considerar legibilidade, testes e facilidade de evolução.
10. **Documentação contínua:** decisões de produto e arquitetura deverão ser registradas.
11. **Evolução gradual:** funcionalidades e infraestrutura serão implementadas conforme a necessidade real.

---

## 24. Situação atual

O MFW está na etapa de planejamento e definição de produto e arquitetura.

As principais decisões sobre identidade, funcionalidades literárias, experiência de leitura, monetização e tecnologias foram estabelecidas.

O próximo passo será concluir as regras sociais, administrativas, comerciais e operacionais, validar os componentes técnicos e documentar as decisões arquiteturais.

A primeira versão deverá priorizar publicação, leitura, perfis, interações sociais e os fundamentos da monetização, mantendo uma estrutura que permita incorporar novos recursos sem reconstruir o sistema.


