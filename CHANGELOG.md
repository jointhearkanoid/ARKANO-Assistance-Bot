# Registro de cambios

## v1.0.1 (diciembre de 2026)

- **Una rama por sistema**: `arkano-windows-11`, `arkano-windows-10`, `arkano-windows-8.1` y `arkano-windows-7`. Los módulos son los mismos en todas; `src/data/target.json` indica el sistema de cada rama.
- Los menús y catálogos ocultan lo que no existe en ese sistema, en vez de mostrarlo como no disponible.
- Si el bot se abre en otra versión de Windows, avisa e indica la rama adecuada.

## v1.0.0 (diciembre de 2026): reescritura completa sobre la base beta

### Errores críticos corregidos del código beta
- **El bot nunca arrancaba**: `ARKANO.ps1` definía `Show-ARKANO-Assistance-Bot` pero nunca la llamaba.
- `Set-Title` no existe → ahora se usa `$Host.UI.RawUI.WindowTitle`.
- La detección de Administrador (`Test-Path HKLM:\SAM\Administrators`) siempre fallaba → ahora se usa `WindowsPrincipal`, y el bot se relanza elevado automáticamente.
- Los módulos usaban `Import-Module -Name Invoke-WebRequest` y `Export-ModuleFunction` (no existen) → los módulos no cargaban.
- Se importaba `InstallKLCP.psm1`, que no existía.
- Los instaladores se descargaban en `%TEMP%`, pero se ejecutaban desde otra ruta (`%LOCALAPPDATA%\...`) → nunca se instalaba nada.
- URLs fijadas a versiones antiguas (VLC 3.0.21, IDM 6.42) y a espejos no oficiales → ahora se resuelve siempre la última versión desde la web oficial o GitHub, o se usa winget.
- `Merge-RegistryFile` no existía (`Merge-RegFile.psm1` estaba vacío) → nuevo motor `Invoke-ArkanoRegFile`.
- 16 archivos `.reg` referenciados no existían (Windows Search, Security Health, diagnóstico, telemetría agresiva, transparencia, Xbox, Defender, CPU/GPU, mapas, segundo plano total, Rocket Boost…) → creados.
- Comparaciones de asignación en lugar de igualdad (`if ($env:X = "...")`), `Start-Sleep -Seconds -5`, bucles `while ($x -ge "1" -and $x -le "26")` con comparación de texto ("3" > "26"), respuestas inválidas que no se volvían a preguntar.
- Opciones del menú desalineadas (la 8 de programas ejecutaba un script inexistente; la 9 instalaba 7-Zip en vez de Lively; faltaban las opciones de controladores en la Caja de Herramientas).
- Funciones inexistentes: `ExecuteSFC`, `ExecuteDISM*`, `ExecuteDiskpart`, `ExecuteCleanmgr`, `ExecuteIPCONFIG`, `FormatOnDifferentDrive`, `ShowAllActiveProcesses`, `ExecuteWinSAT`, `Clear-TempFiles`, `Enable-SystemProtection`, `CreateRestorePoint`, `Get-RestorePointStatus` → implementadas.
- Los scripts se guardaban en UTF-8 sin BOM, así que Windows PowerShell 5.1 mostraba mal tildes y eñes → ahora usan UTF-8 con BOM.
- `reg import` fallaba con los `.reg` que tienen texto extra en el encabezado o comentarios `//` → ahora el bot los analiza tal cual e importa una copia normalizada, sin tocar el original.
- Textos con el nombre antiguo (Resurrection OS, ARES Bionic-Flow Bot) → ArkanoidOS / ARKANO.
- Las herramientas de consola (SFC, DISM, CHKDSK, WinSAT, winget…) mezclaban su salida con el código de retorno: SFC sin errores se mostraba como fallo y con caracteres rotos → ahora heredan la consola directamente.

### Archivos .reg: originales intactos + selector de entradas
- Los `.reg` originales (`Internet.reg`, `Tweakes.reg`, `mousefix.reg`, `Desactivar la barra de juegos (opcional).reg`, `Evitar apps innecesarias se inicien automáticamente.reg`, etc.) se usan **tal cual, con sus nombres originales**. El bot no los modifica: importa una copia temporal generada con las entradas elegidas.
- Los archivos que faltaban se crearon con los nombres que ya usaba el beta (`1 Disable UAC.reg`, `Disable SmartScreen.reg`, `Disable Windows Defender.reg`, `block search.reg`, `block telemetria 1.reg`, `aumenta un 20% de rendimiento.reg`…). Si tienes tus versiones originales, basta con reemplazarlas.
- **Selector por ajuste**: `[T]` aplicar todo el .reg, `[P]` personalizar (marcar/desmarcar entradas, seleccionar o desactivar todo, restablecer la selección recomendada) u `[N]` omitir.
- Las entradas delicadas (p. ej. `DhcpNameServer`, `DefaultTTL`=32, `MTU`, bloques NSI de `Internet.reg`) **no se eliminan**: se señalan con su motivo y, en el modo personalizado/recomendado, algunas empiezan desmarcadas.
- Los extras propios de ARKANO (`ARKANO extra - *.reg`) son opcionales y sólo se aplican si los marcas.
- "Desactivar Windows Defender" incluye de nuevo **UAC + SmartScreen + Defender**, como en el beta. Si se detecta la Microsoft Store (p. ej. ArkanoidOS+), `EnableLUA` se señala y empieza desmarcado en el modo personalizado; en `[T]` se aplica todo.
- Modo desatendido: `-TweakMode Full` (predeterminado, archivo completo) o `-TweakMode Recommended`.

### Nuevas funciones
- Copia de seguridad y reversión automática de cada ajuste del Registro.
- Instalación por winget con alternativa de descarga directa oficial, detección de programas ya instalados, requisitos por versión y arquitectura (Firefox ESR 115 en Windows 7/8.1) e instalación de varios programas a la vez.
- Cambio del color de énfasis (paleta ArkanoidOS o color personalizado), cambio de la fuente del sistema con restauración, alineación de la barra de tareas (Windows 11).
- Administrador de programas de inicio y desinstalación opcional de apps preinstaladas.
- Activación de Office con OSPP.VBS: estado (`/dstatus`), desinstalar claves (`/unpkey`), registrar la clave del usuario (`/inpkey`), **módulo KMS de empresa opcional y desactivado por defecto** (`/sethst`, `/setprt`, `/remhst`) y activación (`/act`), sin activadores de terceros.
- Intel DSA y DriversCloud, ping con diagnóstico, IP pública opcional, WinSAT con tabla de puntuaciones, CHKDSK en 3 modos.
- Modo simulación (`-DryRun`), modo desatendido (`-Install`, `-Tweak`, `-CreateRestorePoint`) y registro (log) de cada sesión.
