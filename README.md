<div align="center">

<img src="assets/branding/png/logo-horizontal-light.png" width="620" alt="Ponto Cego" />

### Tornando visíveis as barreiras que passam despercebidas

**Projeto acadêmico para registrar, acompanhar e encaminhar barreiras de acessibilidade.**

Protótipo Flutter · integração opcional com Supabase · landing page estática em Next.js

</div>

---

## Sobre o projeto

O Ponto Cego aproxima a comunidade, empresas parceiras e a equipe de administração para registrar barreiras de acessibilidade e acompanhar o que está sendo feito para resolvê-las.

O repositório contém duas entregas diferentes:

- **Aplicativo Flutter:** protótipo funcional para Android e Web, com modo local demonstrativo e integração opcional com Supabase.
- **Landing page Next.js:** site de apresentação do projeto. Ela não é um painel Web conectado aos dados do aplicativo.

O projeto ainda não representa um piloto institucional validado. Os relatos, locais, empresas e contas iniciais são dados demonstrativos; a autorização institucional continua pendente.

## O que o aplicativo oferece

### Comunidade

- Criar relatos de barreiras com categoria, descrição, local e foto opcional.
- Consultar ocorrências, aplicar filtros e acompanhar o histórico.
- Editar o próprio relato enquanto ele ainda não foi verificado e validado pela administração.
- Acompanhar pontos, ranking e opções de benefícios.

### Empresas parceiras

- Solicitar cadastro como empresa; as funções empresariais só ficam disponíveis após aprovação administrativa.
- Consultar relatos encaminhados à empresa e atualizar seu andamento com observações.
- Receber pontos quando a administração valida a conclusão de uma barreira.
- Acessar Ranking e Parceria pela barra inferior. Benefícios também podem ser acessados pela ação **Trocar pontos** na tela inicial.
- Não criar relatos comunitários.

### Administração

- Moderar relatos, definir prioridade e encaminhar ocorrências para empresas aprovadas.
- Aprovar ou rejeitar cadastros empresariais e validar conclusões.
- Configurar a pontuação e gerenciar recompensas da organização.
- Consultar o ranking da organização, sem receber pontuação própria.
- Usar Ranking e Moderação pela barra inferior; não criar relatos comunitários.

Solicitações de empresas ainda pendentes não liberam funções comunitárias nem ferramentas empresariais.

## Como os dados funcionam

O aplicativo seleciona o modo de dados na inicialização:

- **Modo demonstrativo (padrão):** `DemoRepository` usa armazenamento local do dispositivo. Os dados de demonstração são fictícios e não são sincronizados entre aparelhos.
- **Modo Supabase:** é ativado quando `SUPABASE_URL` e `SUPABASE_PUBLISHABLE_KEY` são fornecidos ao Flutter. O aplicativo usa Supabase Auth, Postgres/RPC e Storage com políticas de acesso por organização.

O schema, as políticas RLS e a configuração do bucket privado de fotos estão em [`mobile/supabase/schema.sql`](mobile/supabase/schema.sql). O código da Edge Function usada para criar contas administrativas está em [`mobile/supabase/functions/create-admin/index.ts`](mobile/supabase/functions/create-admin/index.ts); ela precisa ser implantada e configurada no projeto Supabase para esse fluxo online.

**Nunca inclua uma chave `service_role` ou `sb_secret_` no aplicativo.** O cliente Flutter deve receber somente uma chave pública/publishable. O modo Supabase depende de aplicar o schema e configurar o projeto; apenas informar as chaves não prepara as tabelas nem cria uma conta administrativa.

O arquivo [`supabase/config.jsonc`](supabase/config.jsonc) configura o Supabase CLI local. Com Docker instalado, a stack local pode ser iniciada na raiz do repositório:

```bash
supabase start
supabase status
```

O comando inicia os serviços locais, mas não substitui a aplicação do schema. Para testar o app online com a stack local ou com um projeto hospedado, siga as instruções detalhadas no [README do aplicativo](mobile/README.md).

## Executar a landing page

Requisitos: Node.js 20.9 ou superior e npm.

```bash
npm ci
npm run dev
```

Abra [http://localhost:3000](http://localhost:3000).

Verificações e build estático:

```bash
npm run check
npm run build
npm start
```

`npm start` serve a exportação criada em `out/`; execute `npm run build` antes. A landing pode ser publicada como site estático. O arquivo [`netlify.toml`](netlify.toml) configura build e publicação no Netlify.

## Executar o aplicativo Flutter

Requisitos: Flutter compatível com a versão Dart definida em [`mobile/pubspec.yaml`](mobile/pubspec.yaml), além do SDK Android para executar ou compilar para Android.

```bash
cd mobile
flutter pub get
flutter run
```

Sem configurações do Supabase, o app abre no modo demonstrativo local. Contas iniciais:

| Perfil | E-mail | Senha |
|---|---|---|
| Comunidade | `comunidade@pontocego.demo` | `PontoCego123!` |
| Empresa | `parceiro@pontocego.demo` | `PontoCego123!` |
| Administração | `admin@pontocego.demo` | `PontoCego123!` |

Para executar com um projeto Supabase configurado:

```bash
flutter run \
  --dart-define=SUPABASE_URL=https://SEU-PROJETO.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=SUA_CHAVE_PUBLICA
```

No PowerShell, esses argumentos podem ser passados na mesma linha. As etapas para configurar o schema, autenticação, fotos e ambiente local estão no [README do aplicativo](mobile/README.md).

## Testes e verificações

No diretório `mobile/`:

```bash
flutter analyze
flutter test
```

Na raiz, para validar a landing page:

```bash
npm run check
npm run build
```

## Acessibilidade e limites conhecidos

- O app inclui preferências de contraste e movimento, adaptação ao tamanho de texto, rótulos e estados visíveis na interface.
- O widget VLibras é carregado na versão Web e precisa de conexão com a Internet. A integração nativa com Android e iOS ainda não está disponível; esses dispositivos podem usar os recursos de acessibilidade do sistema, como TalkBack e VoiceOver.
- O OpenStreetMap é usado para pesquisar locais. Os locais de demonstração são exemplos, não uma validação da acessibilidade dos espaços.
- O app Flutter pode ser executado na Web, mas isso não transforma a landing page Next.js em um painel administrativo.
- A integração atual do aplicativo é direta com Supabase. O cliente Dio em `mobile/lib/core/network/api_client.dart` é um ponto de configuração para uma possível API futura; não existe uma API NestJS conectada nesta entrega.
- O projeto não substitui vistoria ou laudo técnico e ainda não foi certificado por uma auditoria formal de acessibilidade.

## Estrutura do repositório

```text
src/                              Landing page Next.js
scripts/                          Preparação dos assets e prévia estática
assets/branding/                  Logos e identidade visual
assets/wireframes/                Wireframes de referência
mobile/lib/                       Aplicativo Flutter
mobile/test/                      Testes do app e dos repositórios
mobile/supabase/schema.sql        Schema e políticas do Supabase
mobile/supabase/functions/        Edge Functions do aplicativo
supabase/config.jsonc             Configuração do Supabase CLI local
docs/                             Requisitos e documentação de planejamento
```

## Documentação relacionada

- [README do aplicativo Flutter](mobile/README.md): configuração local, Supabase, arquitetura e limitações do modo demonstrativo.
- [Requisitos iniciais](docs/requisitos.md)
- [Arquitetura planejada](docs/arquitetura.md)
- [Pesquisa e validação](docs/pesquisa.md)
- [Wireframes e fluxos](docs/wireframes.md)
- [Identidade visual](assets/branding/README.md)

Os documentos de requisitos e arquitetura registram o planejamento inicial e podem descrever ideias que ainda não estão implementadas. Para saber o que o app executa atualmente, consulte as seções acima e o README específico do Flutter.

<div align="center">
<strong>Projeto acadêmico de Desenvolvimento de Sistemas · SENAI</strong>
</div>
