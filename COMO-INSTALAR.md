# Bobinho 💛

Um bichinho fofinho que vocês dois cuidam juntos, cada um no seu iPhone.
Precisa de iOS 17 ou mais novo.

## 1. Banco de dados (Supabase)

1. Entre no [Supabase](https://supabase.com/dashboard) e crie um projeto novo (nome: `bobinho`).
2. No menu da esquerda, abra **SQL Editor** e clique em **New query**.
3. Cole o conteúdo inteiro de [supabase/schema.sql](supabase/schema.sql) e clique em **Run**.
4. Vá em **Project Settings > API** (ou **API Keys**) e anote:
   - **Project URL** (algo como `https://xxxx.supabase.co`)
   - a chave **publishable** (ou a **anon public**, se aparecer essa)

## 2. Compilar no GitHub

1. Crie um repositório **privado** no GitHub chamado `bobinho` (em [github.com/new](https://github.com/new)).
   Na página do repositório vazio, clique em **uploading an existing file**, arraste **tudo que está dentro
   desta pasta** (inclusive a pasta `.github`) e clique em **Commit changes**.
2. No repositório, abra **Settings > Secrets and variables > Actions > New repository secret** e crie dois:
   - `SUPABASE_URL` com o Project URL
   - `SUPABASE_KEY` com a chave
3. Abra a aba **Actions**, clique em **Compilar Bobinho > Run workflow**.
4. Quando ficar verde (uns 5 a 10 minutos), clique na execução e baixe **Bobinho-ipa**.
   Dentro do zip está o `Bobinho.ipa`.

## 3. Instalar nos iPhones (pelo Windows, grátis)

No PC:
1. Instale o **iTunes** e o **iCloud** baixados do site da Apple (não a versão da Microsoft Store).
2. Instale o [Sideloadly](https://sideloadly.io).

Pra cada iPhone:
1. Ligue o iPhone no PC pelo cabo e toque em **Confiar** no celular.
2. No Sideloadly, arraste o `Bobinho.ipa`, coloque seu Apple ID e clique em **Start**.
3. No iPhone, ative o **Modo de Desenvolvedor**: Ajustes > Privacidade e Segurança > Modo de Desenvolvedor (ele reinicia).
4. Libere o app: Ajustes > Geral > VPN e Gerenciamento de Dispositivos > seu Apple ID > Confiar.

⚠️ Com Apple ID grátis o app **para de abrir depois de 7 dias**. É só repetir o passo 2 (os dados do Bobinho não se perdem, ficam no Supabase).

## 4. Começar a cuidar

1. Num iPhone: abra o app, coloque seu nome e toque em **Adotar o Bobinho**.
2. Na engrenagem, toque em **Mandar pro meu amor** pra enviar o código.
3. No outro iPhone: coloque o nome e o código e toque em **Entrar com o código**.

## 5. Widgets

- **Tela inicial:** segure num espaço vazio > **Editar** > **Adicionar widget** > Bobinho (pequeno ou médio). Os botões cuidam dele sem abrir o app.
- **Tela de bloqueio:** segure a tela de bloqueio > **Personalizar** > Tela de bloqueio > toque na área de widgets > Bobinho.
- **Bobinho grande na tela de bloqueio:** no app, toque em **Mostrar na tela de bloqueio**. Fica lá umas 8 horas.

Se o widget mostrar "Abra o app pra adotar o Bobinho" mesmo depois de conectar: segure o widget > **Editar widget** e digite o código do casal.

## Como funciona

- As necessidades caem com o tempo: barriguinha 4 por hora, energia e carinho 3 por hora, limpeza 2 por hora.
- Comida 🍓 +30 · Carinho 💛 +25 · Banho 🫧 +45 · Dormir 🌙 +40.
- Com o app aberto, você vê na hora quando seu amor cuida dele. O widget se atualiza sozinho a cada 30 minutos mais ou menos.
