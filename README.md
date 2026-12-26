# SurrounDead MP Fix v5.5

Correção não oficial para jogar SurrounDead com amigos. Todo mundo instala **o mesmo pacote**: o mod descobre sozinho se o PC está hospedando ou entrando.

> O jogo ainda não tem co-op oficial. Inventário, zumbis, veículos, morte e save podem falhar para quem entra. **Faça cópia do save antes.** A v5.5 passou em testes simulados, mas precisa ser confirmada em partida real.

## Primeira vez (todos)

1. Aceite o convite do repositório no GitHub.
2. Feche o jogo e rode `PRIMEIRA-VEZ.bat`. Se faltar o Git, ele oferece instalar.
3. Entre na **sua** conta do GitHub quando o navegador abrir.
4. Arraste a pasta que tem o `SurrounDead.exe` para a janela.
5. Quem vai entrar digita o IP do host. Quem vai hospedar só aperta Enter.

Fica tudo em `C:\Users\SEU_USUARIO\SurrounDead-MP-Fix`.

## Atualizar

Feche o jogo e dê dois cliques em `atualizar.bat`, nessa pasta. Ele dá o `git pull`, instala no jogo e mantém o IP salvo.

Só `git pull` baixa a versão nova, mas não a coloca no jogo: use o `atualizar.bat`.

A versão anterior fica em `MPFix_backup_ultimo`, dentro da pasta do jogo.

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

**UE4SS abre, mas não aparece `[MPFix]` nem `[MPMenu]`, e as teclas não funcionam:** a pasta `Mods` do jogo está vazia ou incompleta. Feche o jogo e rode `atualizar.bat`, ou copie a pasta `Mods` deste repositório para `SurrounDead\Binaries\Win64`.

**`Fatal Error: PS scan timed out`:** o `UE4SS.dll` é de uma versão antiga. O certo tem cerca de 20 MB (v4.0.0). Feche o jogo e instale este pacote de novo.

**Janela do UE4SS toda branca:** em `UE4SS-settings.ini`, deixe `GraphicsAPI = dx11` e reabra o jogo.

## v5.5 (em teste: zumbis e animais parados)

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

## Créditos

Baseado em [SurrounDead-MP-Fix](https://github.com/Seebrasse345/SurrounDead-MP-Fix), de Seebrasse345 (licença MIT, conforme o README original). Usa [UE4SS](https://github.com/UE4SS-RE/RE-UE4SS).
