@echo off
setlocal
if "%~1"=="/run" goto run
rem Roda de uma copia temporaria: assim a atualizacao pode trocar este arquivo
set "ORIGEM=%~f0"
copy /Y "%~f0" "%TEMP%\mpfix_install.bat" >nul
cmd /k ""%TEMP%\mpfix_install.bat" /run" & exit

:run
title SurrounDead MP Fix - Instalador
set "URL=https://github.com/massitacaio/SurrounDead-MP-Fix.git"
set "BRANCH=main"
set "DEST=%USERPROFILE%\SurrounDead-MP-Fix"
set "LOG=%TEMP%\mpfix_log.txt"
set "PATH=%PATH%;%ProgramFiles%\Git\cmd;%LocalAppData%\Programs\Git\cmd"
set "GIT=git -c safe.directory=*"
for %%F in ("%ORIGEM%") do set "PASTA=%%~dpF"
>"%LOG%" echo MPFix %DATE% %TIME%

echo ==================================================
echo    SurrounDead MP Fix - INSTALAR / ATUALIZAR
echo ==================================================
echo.
echo [1/4] Conferindo se o jogo esta fechado...
tasklist /FI "IMAGENAME eq SurrounDead-Win64-Shipping.exe" 2>nul | find /I "SurrounDead-Win64" >nul
if not errorlevel 1 goto aberto
echo       OK

echo [2/4] Conferindo o Git...
where git >nul 2>nul
if not errorlevel 1 goto temgit
echo       Este PC nao tem o Git, o programa que baixa as atualizacoes.
echo       Instalando. Se o Windows pedir permissao, clique em Sim.
winget install --id Git.Git -e --source winget --accept-source-agreements --accept-package-agreements
where git >nul 2>nul
if errorlevel 1 goto semgit
:temgit
echo       OK

:baixar
echo [3/4] Baixando a ultima versao...
echo       Se abrir o GitHub, entre com a SUA conta (a que recebeu o convite).
cd /d "%USERPROFILE%"
if not exist "%DEST%\.git" goto clonar
cd /d "%DEST%"
call %GIT% remote set-url origin %URL% >>"%LOG%" 2>&1
call %GIT% fetch origin %BRANCH% >>"%LOG%" 2>&1
if errorlevel 1 goto falhou
rem reset em vez de pull: nunca trava por arquivo alterado
call %GIT% reset --hard origin/%BRANCH% >>"%LOG%" 2>&1
if errorlevel 1 goto refazer
goto baixou

:refazer
echo       A pasta antiga esta com problema. Baixando de novo do zero...
cd /d "%USERPROFILE%"
:clonar
if not exist "%DEST%" goto clonar2
ren "%DEST%" "SurrounDead-MP-Fix-antigo-%RANDOM%" >>"%LOG%" 2>&1
if exist "%DEST%" goto presa
:clonar2
call %GIT% clone --branch %BRANCH% %URL% "%DEST%" >>"%LOG%" 2>&1
if errorlevel 1 goto falhou

:baixou
if not exist "%DEST%\instalar.bat" goto falhou
echo       OK
rem Deixa o arquivo que a pessoa abriu igual ao mais novo
if exist "%DEST%\install.bat" copy /Y "%DEST%\install.bat" "%ORIGEM%" >nul 2>nul

echo [4/4] Colocando no jogo...
call "%DEST%\instalar.bat" /auto "%PASTA%"
if errorlevel 1 goto fim
call :log
echo.
echo ==================================================
echo    TUDO CERTO! Pode fechar esta janela e jogar.
echo ==================================================
goto fim

:aberto
echo.
echo  *** O JOGO ESTA ABERTO ***
echo  Feche o jogo, aperte Enter aqui e eu continuo.
pause >nul
goto run

:semgit
echo.
echo  *** NAO DEU PARA INSTALAR O GIT ***
echo  Baixe em https://git-scm.com/download/win e instale clicando em Next ate o fim.
echo  Depois abra este arquivo de novo.
goto fim

:presa
echo.
echo  *** A PASTA %DEST% ESTA EM USO ***
echo  Feche as janelas abertas nessa pasta e abra este arquivo de novo.
goto fim

:falhou
echo.
echo  *** NAO CONSEGUI BAIXAR ***
type "%LOG%"
echo.
echo  "not found" ou "403" = conta errada do GitHub, ou convite ainda nao aceito.
echo  Convite: https://github.com/massitacaio/SurrounDead-MP-Fix/invitations
echo.
echo   1 = tentar de novo
echo   2 = entrar com outra conta do GitHub
echo   3 = sair
set "OP="
set /p "OP=Digite 1, 2 ou 3 e aperte Enter: "
if "%OP%"=="1" goto baixar
if "%OP%"=="2" goto outraconta
goto fim

:outraconta
cmdkey /delete:git:https://github.com >nul 2>nul
cmdkey /delete:LegacyGeneric:target=git:https://github.com >nul 2>nul
goto baixar

:fim
echo.
echo  Se algo deu errado, mande um print desta janela para o Massita.
cd /d "%USERPROFILE%"
exit /b

rem ---- manda o log da ultima partida DESTA copia para o repositorio privado (ramo log-NOMEDOPC) ----
:log
set "NLOG=0"
set "LISTA=%TEMP%\mpfix_lista.txt"
if exist "%LISTA%" del "%LISTA%"
set "WL=SurrounDead\Binaries\Win64\UE4SS.log"
if exist "%DEST%\pasta_escolhida.txt" for /f "usebackq delims=" %%L in ("%DEST%\pasta_escolhida.txt") do if exist "%%L\%WL%" call :umlog "%%L\%WL%"
if "%NLOG%"=="0" exit /b
echo.
echo  Posso mandar o log da sua ultima partida para o GitHub privado do grupo?
echo  Ele ajuda a corrigir os erros. Tem nomes de pastas deste PC e o IP do host.
set "RESP="
set /p "RESP=Enter = mandar, N = nao mandar: "
if /I "%RESP%"=="N" exit /b
cd /d "%DEST%"
set "TREE="
set "COMMIT="
for /f "delims=" %%T in ('git -c safe.directory^=* mktree ^<"%LISTA%"') do set "TREE=%%T"
if not defined TREE goto semlog
for /f "delims=" %%C in ('git -c safe.directory^=* -c user.name^=%COMPUTERNAME% -c user.email^=mpfix@local commit-tree %TREE% -m "log"') do set "COMMIT=%%C"
if not defined COMMIT goto semlog
call %GIT% push --force origin %COMMIT%:refs/heads/log-%COMPUTERNAME% >>"%LOG%" 2>&1
if errorlevel 1 goto semlog
echo       LOG ENVIADO
exit /b
:semlog
echo       Nao consegui mandar o log. Sem problema, a atualizacao continua.
exit /b

:umlog
set "BLOB="
cd /d "%DEST%"
for /f "delims=" %%H in ('git -c safe.directory^=* hash-object -w --no-filters "%~1"') do set "BLOB=%%H"
if not defined BLOB exit /b
set /a NLOG+=1
rem sem quebra de linha no fim: senao ela entra no nome do arquivo
>"%LISTA%" <nul set /p "=100644 blob %BLOB%	log.txt"
exit /b
