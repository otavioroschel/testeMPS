# SurrounDead MP Fix v7.6

Correção não oficial para jogar SurrounDead com amigos. Todo mundo instala **o mesmo pacote**: o mod descobre sozinho se o PC está hospedando ou entrando.

> O jogo ainda não tem co-op oficial. Inventário, zumbis, veículos, morte e save podem falhar para quem entra. **Faça cópia do save antes.** A v6.1 foi confirmada em partida real (corrida, golpe e barra do zumbi); a v7.6 ainda precisa ser confirmada.

## Instalar e atualizar (um arquivo só)

1. Na primeira vez, aceite o convite do repositório no GitHub.
2. Feche o jogo e dê dois cliques em `install.bat`. Ele pode ficar em qualquer lugar. (O `atualizar.bat` antigo continua funcionando: ele só chama o `install.bat`.)
3. Se abrir o GitHub, entre com a **sua** conta.
4. Na primeira vez, escolha a pasta do SurrounDead em que você quer jogar. Ele só mexe nessa pasta e lembra dela. Nas próximas, Enter mantém e **T** troca.
5. No IP, aperte Enter para manter o atual ou digite o de quem vai hospedar.

Use o mesmo `install.bat` sempre que sair versão nova. Ele instala o Git se faltar e usa os comandos do Git para baixar: na primeira vez faz `git clone` do repositório em `%USERPROFILE%\SurrounDead-MP-Fix`; nas próximas, `git fetch origin main` e `git reset --hard origin/main` (assim nunca trava por arquivo alterado). Depois chama o `instalar.bat`, que copia tudo para a pasta do jogo e confere a versão que chegou. Termina com `TUDO CERTO`. A versão anterior fica em `MPFix_backup_ultimo`, na pasta do jogo.

## Hospedar

1. No roteador, abra a porta **7777 UDP** para o seu PC. TCP não basta.
2. Libere o jogo no Firewall do Windows (redes privadas e públicas).
3. No menu do jogo, aperte **F8**.
4. Espere seu personagem aparecer e fique a pé, em lugar aberto. Quem entrar nasce ao seu lado.
5. Passe seu IP público aos amigos em conversa particular.

Se a porta estiver certa e ninguém conectar, sua internet pode usar CGNAT. Nesse caso, outro amigo hospeda ou todos usam uma VPN de jogo (Radmin VPN, ZeroTier, Tailscale) e o IP dela.

## Entrar

No menu do jogo, aperte **F9**. Para trocar o IP depois, edite `Mods\SurrounDeadMPMenu\join_ip.txt`, por exemplo `200.1.2.3:7777`.

## Trocar o host

Ninguém reinstala nada. O novo host abre a porta 7777 UDP e aperta F8; os outros trocam o IP no `join_ip.txt` e apertam F9.

## Teclas

| Tecla | Função |
|---|---|
| F6 | Tentar de novo (host: recria quem ficou sem personagem; cliente: religa os controles) |
| F7 | Escreve no log se está hospedando ou conectado |
| F8 | Hospedar |
| F9 | Entrar |
| F10 | Console do jogo (`mpinfo` mostra o estado de todos) |

## Deu problema?

Junte o `UE4SS.log` do **host** e o de **quem entrou**, antes de reabrir o jogo. Ficam em `SurrounDead\Binaries\Win64`.

| No log | Significa |
|---|---|
| Host: `CONFIRMADO` | O PC do amigo recebeu o personagem |
| Host: `nao confirmou o personagem` | Criado no host, mas não chegou ao amigo |
| Cliente: `PRONTO` | Personagem recebido e controles ligados |
| Cliente: `esperando o host mandar` | Ainda conectando, ou conectado sem personagem. Se voltar ao menu em uns 20 s, o host não respondeu |
| Host: `Zumbi morto: ... derrubado(s) no chao` | O loot do zumbi saiu do corpo e virou pickup no chão, liberado para a rede |

**UE4SS abre, mas não aparece `[MPFix]` nem `[MPMenu]`, e as teclas não funcionam:** a pasta `Mods` do jogo está vazia ou incompleta. Feche o jogo e rode `install.bat`, ou copie a pasta `Mods` deste repositório para `SurrounDead\Binaries\Win64`.

**`Fatal Error: PS scan timed out`:** o `UE4SS.dll` é de uma versão antiga. O certo tem cerca de 20 MB (v4.0.0). Feche o jogo e instale este pacote de novo.

**Janela do UE4SS toda branca:** em `UE4SS-settings.ini`, deixe `GraphicsAPI = dx11` e reabra o jogo.

## v7.6 (em teste: corpos dos zumbis visíveis no chão)

- No PC de quem entrou, o corpo do zumbi morto agora é um cadáver visual com ragdoll próprio: o mod não chama mais a morte nativa do jogo (que escondia o corpo, limpava a colisão e deixava o zumbi em pé ou sumindo). O corpo fica visível e caído no chão por até 5 minutos, como no jogo normal.
- No host, o corpo do zumbi que largou o loot não é mais marcado como saqueado, e o mod mantém o corpo visível para ele não sumir do chão.
- O loot continua caindo no chão e sendo compartilhado (v7.3).
- No log do cliente aparece `Zumbi morto neste PC (...) ... oculto=... visivel=...` para conferir o estado do corpo.
- Inclui tudo da v7.4 e da v7.5: itens, corpo reserva, ponto da cama por amigo, nível, XP e habilidades dos amigos.

## v7.5 (nível, XP e habilidades dos amigos)

- Nível, XP, as 10 habilidades, os pontos e a árvore de habilidades de cada amigo ficam em `Mods\MPFix\amigo_NOMEDOPC_nivel.txt` no PC do host, gravados a cada 5 segundos quando mudam, e voltam quando ele entra de novo.
- Morrer não apaga o nível. Se o nível cair, o anterior fica em `amigo_NOMEDOPC_nivel_anterior.txt`.
- Cada amigo guarda também uma cópia no próprio PC (`MPFix_nivel.txt`), usada quando o host ainda não tem a dele.

## v7.4 (itens salvos, zumbi do amigo, cama)

- **Itens dos amigos:** o mod lia o item no campo errado e não salvava nada (erro da v6.8 à v7.3). Agora salva a cada 5 segundos, espera o amigo terminar de carregar para saber quem é, e devolve tudo na volta. O que não couber cai no chão.
- **Zumbi no PC do amigo:** ao morrer, o zumbi afundava no chão no PC do host e levava junto o que o amigo recebia. Agora fica onde morreu, e o loot nasce em cima. Se o corpo não aparecer direito no PC do amigo, o mod põe um igual no lugar.
- **Cama:** o ponto marcado por um amigo fica só para ele e não troca o do host.

## v7.3 (em teste: loot do zumbi no chão)

- Zumbi morto pelo host agora larga o loot no chão: assim que um zumbi com itens morre com amigos na partida, o host derruba os itens do corpo pelo caminho nativo do jogo (o mesmo de arrastar um item para fora de um contêiner), marca o corpo como saqueado e libera esses pickups para a rede. O amigo vê e pega os itens no chão (aba VICINITY), sem precisar abrir o corpo.
- O loot continua no mundo mesmo que o mundo só rode no PC do host; o corpo em si não é mais necessário para pegar os itens.
- No log do host aparece `Zumbi morto: N item(ns) derrubado(s) no chao: ...`.

## v7.2 (em teste: personagem guardado no AppData de cada amigo)

- Além do arquivo no PC do host, cada amigo guarda o próprio personagem (itens, quantidades, durabilidade e contêiner) em `%LOCALAPPDATA%\SurrounDead\Saved\MPFix_personagem.txt`, no AppData Local do jogo. O save oficial do jogo não é tocado.
- Ao entrar em outro host (ou se a pasta do mod no host tiver perdido o arquivo do amigo), o PC do amigo envia esse retrato ao host, que devolve os itens quando o personagem nasce. Se o host já tiver o arquivo dele, é esse que vale.
- Ao morrer, a cópia do AppData é apagada junto com a do host: o personagem novo começa do zero, como no jogo normal.

## v7.1 (em teste: corpo do zumbi e itens no chão)

- O corpo do zumbi morto continua com mira e saque para quem entra: o ajuste é refeito várias vezes por segundo por até 20 segundos, enquanto o corpo existir e ainda não tiver sido saqueado.
- Item que alguém larga no chão (arma, munição, comida, saco de dormir, o que cair da mochila cheia) agora é liberado para a rede no host e aparece para todos pegarem.

## v7.0 (em teste: host renascer sem derrubar os amigos)

- O botão de renascer do jogo tirava o boneco de todo mundo, até de quem estava vivo e longe. Com amigos na partida ele fica desligado, e o host renasce sozinho em 5 segundos (na cama; sem cama, no ponto do jogo mais perto).
- Se um amigo vivo perder o boneco, ele volta em 3 segundos onde estava, com os itens guardados.

## v6.9 (em teste: cama, saco de dormir e itens criados)

- Quem morre renasce na própria cama ou saco de dormir com o ponto marcado. Quem não marcou usa o ponto do host. Sem nenhum dos dois, vai o ponto do jogo mais perto.
- O ponto do amigo vale até a partida fechar.
- Rasgar roupa, encher garrafa, desmontar na bancada e abrir caixa: o item criado agora é entregue ao amigo pelo host (na mochila, ou no chão se não couber).

## v6.8 (em teste: itens dos amigos ficam salvos)

- O PC do host anota os itens de cada amigo em `Mods\MPFix\amigo_NOMEDOPC.txt` a cada 15 segundos, e devolve quando ele entra de novo. O save do jogo não é tocado.
- Quem morre perde os itens, como no jogo normal. Se o jogo do amigo travar, os itens de antes ficam guardados.
- Mudar o nome do PC faz o mod tratar o amigo como novo. Acessórios presos a armas podem voltar soltos.
- Se não der para devolver, o amigo entra com os itens iniciais e o arquivo fica intacto.

## v6.6 e v6.7 (em teste: mira e tremida)

- A tela do host não treme mais quando quem apanha é um amigo.
- Quando um amigo morre, a mira do host não muda mais de direção.

## v6.5 (em teste: corpo do zumbi e saque, segunda tentativa)

- No jogo real, a v6.4 não derrubou o corpo: o aviso de morte chegava antes e a função do jogo não fazia nada. Agora o mod roda a morte completa e a animação; se não cair, tenta a física; se ainda ficar em pé, deita o corpo.
- O corpo passa a ser reconhecido pela mira e o saque é liberado para quem entra, até alguém saquear.
- O log compara um zumbi morto no host com o mesmo no PC do amigo.

## v6.4 (em teste: morrer e renascer)

- Quem morre renasce num ponto de renascimento do próprio jogo, o mais perto do grupo, e não mais ao lado do host. O F6 do host morto também usa esse ponto.
- Quem nasce fica no chão, anda na hora e passa 5 segundos sem levar dano.
- Quando um amigo morre, o host não larga mais o boneco (era a travadinha).
- Se o jogo de um amigo fechar ou cair, o mod espera ele voltar, em vez de ficar revivendo o boneco.
- O log mostra a velocidade dos zumbis perto de quem apanha, para comparar com o jogo normal.

## v6.3 (em teste: óculos e acessórios tortos)

- Óculos, máscara, chapéu e mochila podiam aparecer fora do lugar para quem entra. O host manda o encaixe exato de cada um, e o PC do amigo corrige.

## v6.2 (em teste: corpo do zumbi e saque)

- Para quem entra, o zumbi morto ficava em pé ou sumia, e não dava para saquear: a morte só rodava no host. Agora ela roda também no PC de quem entrou.
- O golpe de quem entra já é contado pelo host; o reforço da v6.1 foi retirado.

## v6.1 (confirmada em partida real)

- Travadinha e corrida lenta de quem entra: o log real mostrou cerca de 30 puxadas para trás por segundo. A causa mais provável é a cápsula do boneco ser replicada em dobro; o host desliga isso. Se ainda houver puxadas, o PC de quem entrou as desfaz.
- Golpe de quem entra: a durabilidade da arma vinha zerada e o jogo cancelava o golpe. Agora é liberado, e o host aplica o dano uma vez só.
- Barra de vida: atualiza o zumbi que está na mira, e cada zumbi tem uma identificação própria.
- Quem entra nasce com os itens iniciais do jogo, também depois de morrer.
- A junção de passos de rede voltou ao padrão do motor: na medição real, desligada travava mais.

## v6.0 (em teste: sincronia)

- O host calcula o boneco de cada amigo com a mesma velocidade do PC dele.
- Sobe o limite de dados por jogador, e os jogadores têm prioridade sobre os zumbis na rede.
- O log do host mostra a versão do mod de cada amigo e avisa se for diferente.
- Quem entra mede as travadinhas sozinho e o resultado vai para o log do host.
- `atualizar.bat`: no fim, pergunta se pode mandar o log da última partida para este repositório privado (ramo `log-NOMEDOPC`).

## v5.9 (em teste: vida do zumbi, corrida, arma, tela de morte)

- A vida dos zumbis fica só no PC do host. Agora ele manda as mudanças e a barra desce para todos.
- Quem entra e corre com velocidade de quem anda passa a usar a velocidade de corrida do jogo.
- As armas já nascem como objeto de rede, para chegarem ao PC de quem equipa.
- Host morto: o mouse aparece na tela de morte. Se ela travar, **F6** faz renascer onde caiu.
- Quem entra manda um relatório técnico **do mod** para o log do host: velocidade, fôlego, arma, nomes dos itens presos ao boneco, travadinhas e erros.

## v5.8 (em teste: barra de vida, roupas, arma na mão)

- Quem entra: se a barra de vida e a de itens não aparecerem, o mod cria.
- Roupas: o host guarda o que cada um vestiu e reenvia para quem entra depois. Se a peça chegar e não for vestida, o mod veste.
- Arma na mão: vira objeto de rede, para os outros verem.
- Quando um amigo morre, o host recupera o boneco em cerca de 0,05 s, e não mais em 1 s.
- O log do host mostra cada pancada (`Vida de ...: 100 -> 80`).

## v5.7 (em teste: travadinhas)

- O mod varria todos os objetos do jogo a cada segundo para achar os jogadores. Agora pergunta direto ao motor.
- Em quem entra, a junção de passos de rede (`p.NetEnableMoveCombining`) começa desligada.
- O log mostra quanto o mod pesa por minuto. Quem entrou pode apertar F6 e correr 45 segundos para medir as travadinhas.

## v5.6 (em teste: travar quando alguém morre)

- O jogo sempre mexe no jogador nº 1 do PC quando alguém morre ou renasce. No host, isso tirava o controle de quem estava vivo. Agora o mod devolve o personagem.
- Quem entrou na partida e morreu volta sozinho ao lado do host em cerca de 5 segundos. Não precisa clicar em renascer.
- O host que morre renasce pela tela normal do jogo.

## v5.5 (zumbis e animais parados)

O mapa de caminhos da IA fica no mundo `PersistentLevel`. Hospedando com o `LongdownValley` direto, zumbis e animais nascem mas não andam.

Para testar o jeito novo, **só o host** escreve `PersistentLevel` em `Mods\SurrounDeadMPMenu\host_map.txt`. No jogo:

1. O host aperta F8. O menu abre de novo, já hospedando.
2. O host entra no jogo normalmente pelo menu (Continuar ou Novo Jogo).
3. Com ele andando no mapa, os amigos apertam F9. Quem entra **não clica em nada** no menu.

Para voltar ao jeito antigo, escreva `LongdownValley` no lugar. O log do host mostra `IA: ... andando | NavMesh: ...`.

## v5.4

- Mede as travadinhas de quem entra. Depois de uns 30 segundos no mapa, corra sem parar por uns 45 segundos: o log mostra `Medicao 1/4` a `4/4` e um `RESULTADO`. O mod testa com e sem a junção de passos de rede e fica com a melhor.

## v5.3

- Às vezes o personagem chegava com o movimento desligado e ficava parado. Agora o mod vigia por 30 segundos e religa nos dois PCs. Depois disso, **F6** religa.

## v5.2

- Quem entrava dava "teleporte" ao andar, porque o host corrigia a posição o tempo todo. Agora o host aceita a posição que o PC do jogador informa. **O host precisa atualizar.** Use só com amigos: isso desliga a checagem de movimento.

## v5.1

- Quem entrava via o personagem, mas não andava: o host o entregava como espectador (papel de rede 1). Agora entrega com controle (papel 2). **O host precisa atualizar.**

## O que mudou da v4.12

- O mod usava `GetPawn()`, que não existe para o Lua neste jogo. Ele não via o personagem criado e fazia outro a cada 9 segundos. Agora usa `Pawn`/`K2_GetPawn`.
- A v4.12 publicada tinha erro de sintaxe e nem carregava.
- Tudo roda na thread do jogo; antes rodava fora dela, o que pode causar crashes.
- Tentativas limitadas, sem cópias sobrando no mapa.
- O host confere se o amigo recebeu o personagem e avisa de novo se preciso.
- `MPSpawnFix_P.pak` saiu, porque também criava personagens. O carregador de mods `.pak` (BPModLoaderMod) fica desligado.

## Mexer no mod (git clone e git push)

Para baixar o projeto e mexer no código (para jogar, o jeito continua sendo o `install.bat`):

```bat
git clone https://github.com/massitacaio/SurrounDead-MP-Fix.git
cd SurrounDead-MP-Fix
```

Depois de mudar `Mods\MPFix\Scripts\main.lua` (ou outro arquivo), envie para o repositório:

```bat
git add -A
git commit -m "v7.4: resumo do que mudou"
git push origin main
```

Para espelhar também no repositório de teste:

```bat
git push https://github.com/otavioroschel/testeMPS.git HEAD:main
```

Quem já tem o projeto clonado atualiza o código com `git pull --ff-only` (ou roda o `install.bat`, que baixa pelo Git e instala no jogo). O ramo principal é o `main`.

## Créditos

Baseado em [SurrounDead-MP-Fix](https://github.com/Seebrasse345/SurrounDead-MP-Fix), de Seebrasse345 (licença MIT, conforme o README original). Usa [UE4SS](https://github.com/UE4SS-RE/RE-UE4SS).
