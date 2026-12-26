@echo off
setlocal
if "%~1"=="/run" goto run
rem Roda de uma copia temporaria: assim a atualizacao pode trocar este arquivo
set "ORIGEM=%~f0"
copy /Y "%~f0" "%TEMP%\mpfix_atualizar.bat" >nul
cmd /k ""%TEMP%\mpfix_atualizar.bat" /run" & exit

:run
title SurrounDead MP Fix - Atualizador
set "URL=https://github.com/massitacaio/SurrounDead-MP-Fix.git"
set "DEST=%USERPROFILE%\SurrounDead-MP-Fix"
set "LOG=%TEMP%\mpfix_log.txt"
set "PATH=%PATH%;%ProgramFiles%\Git\cmd;%LocalAppData%\Programs\Git\cmd"
set "GIT=git -c safe.directory=*"
for %%F in ("%ORIGEM%") do set "PASTA=%%~dpF"
>"%LOG%" echo MPFix %DATE% %TIME%

echo ==================================================
echo    SurrounDead MP Fix - ATUALIZADOR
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
call %GIT% fetch origin main >>"%LOG%" 2>&1
if errorlevel 1 goto falhou
rem reset em vez de pull: nunca trava por arquivo alterado
call %GIT% reset --hard origin/main >>"%LOG%" 2>&1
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
call %GIT% clone --branch main %URL% "%DEST%" >>"%LOG%" 2>&1
if errorlevel 1 goto falhou

:baixou
if not exist "%DEST%\instalar.bat" goto falhou
echo       OK
rem Deixa o arquivo que a pessoa abriu igual ao mais novo
if exist "%DEST%\atualizar.bat" copy /Y "%DEST%\atualizar.bat" "%ORIGEM%" >nul 2>nul

echo [4/4] Colocando no jogo...
call "%DEST%\instalar.bat" /auto "%PASTA%"
if errorlevel 1 goto fim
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
