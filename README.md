# ARKANO Assistance Bot for ArkanoidOS, v1.0 (Versión en PowerShell para Windows 10)🤖

¡Bienvenidos! Este es el repositorio oficial del ARKANO Assistance Bot for ArkanoidOS (anteriormente Resurrection OS) (su versión escrita en PowerShell), un script automatizado programado en PowerShell diseñado para facilitar la configuración inicial, personalización, optimización y modificación de ArkanoidOS, y que nuestros usuarios le saquen el máximo partido y jugo al usarlo.

## Descarga ⬇️
Este bot ya vendrá incorporado en futuros releases de ArkanoidOS, pero si planeas utilizarlo en un Windows oficial, o en otros Windows modificados (ej. DR Lite, WinterOS, MiniOS, ReviOS, AtlasOS, Windows Zero, KernelOS, etc.) puedes descargar el instalador del bot en la página [Releases](https://github.com/jointhearkanoid/ARKANO-Assistance-Bot/releases) y eligiendo el instalador adecuado para tu sistema objetivo:

* Si tu sistema es Windows 11, escoge el archivo **ARKANO-Assistance-Bot-ArkOS-Installer_Win11_x64.exe**
* Si tu sistema es Windows 10, escoge el archivo **ARKANO-Assistance-Bot-ArkOS-Installer_Win10_x64.exe**
* Si tu sistema es Windows 8.1, escoge el archivo **ARKANO-Assistance-Bot-ArkOS-Installer_Win8.1_universal-arch_OnlyPro.exe**
* Si tu sistema es Windows 7 (Service Pack 1), escoge el archivo **ARKANO-Assistance-Bot-ArkOS-Installer_Win7_universal-arch_Multi_Edition.exe**

Cada instalador comprueba la versión de Windows y te indica cuál descargar si no es la tuya. También puede añadir ARKANO al **Menú Extendido de ArkanoidOS** (clic derecho en el Escritorio, carpetas, archivos y unidades). En Windows 7 se necesita antes PowerShell 3.0 o superior (ver [Requisitos](#requisitos)).

¿Prefieres una interfaz gráfica? Descarga la [versión GUI](https://github.com/jointhearkanoid/ARKANO-Assistance-Bot-for-ArkanoidOS-GUI).
  
## Ramas por sistema 🌿
Cada versión de Windows tiene su rama. Todas comparten el mismo código y sólo ofrecen lo que existe en ese sistema:

| Sistema | Rama |
|:--|:--|
| Windows 11 | [`arkano-windows-11`](https://github.com/jointhearkanoid/ARKANO-Assistance-Bot/tree/arkano-windows-11) |
| Windows 10 (esta rama) | [`arkano-windows-10`](https://github.com/jointhearkanoid/ARKANO-Assistance-Bot/tree/arkano-windows-10) |
| Windows 8.1 | [`arkano-windows-8.1`](https://github.com/jointhearkanoid/ARKANO-Assistance-Bot/tree/arkano-windows-8.1) |
| Windows 7 | [`arkano-windows-7`](https://github.com/jointhearkanoid/ARKANO-Assistance-Bot/tree/arkano-windows-7) |

Lo que **no** se ofrece en Windows 10, porque ese sistema no lo tiene o no lo admite:

* **Personalización**: alineación de la barra de tareas.

El sistema de cada rama se define en `src/data/target.json`. Los arreglos comunes se hacen en `arkano-windows-11` y se fusionan en las demás.

## Versiones de Windows compatibles con esta rama

|               Versión                |  Nombre marketing   |         Build           |  Arquitectura  |                Ediciones              |
|:-------------------------------------|--------------------:|:-----------------------:|:--------------:|:-------------------------------------:|
| Windows 10 22H2                      | 2022 Update         | 19045.3155+             | x64            | Todas                                 |
| Windows 10 21H2                      | 2021 Update         | 19044.1415+             | x64            | Todas                                 |
| Windows 10 21H2 Enterprise LTSC 2021 | October 2021 Update | 19044.3155+             | x64            | Enterprise                            |
| Windows 10 1809 Enterprise LTSC 2019 | October 2018 Update | 17763.4499+             | x64            | Enterprise                            |
| Windows 10 1909                      | November 2019 Update| 18363.900+              | x64            | Todas                                 |

## Cómo ejecutarlo ▶️

1. Descarga o clona el repositorio completo (el bot necesita las carpetas `src\modules`, `src\data` y `src\assets`).
2. Haz doble clic en **`ARKANO.cmd`**. Pedirá privilegios de Administrador y abrirá el bot con la PowerShell de 64 bits, sin depender de la directiva de ejecución del sistema.

También puedes ejecutarlo desde una consola de PowerShell como Administrador:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\ARKANO.ps1
```

### Requisitos
* Windows PowerShell **3.0 o superior** con .NET Framework 4.5+ (en Windows 7 SP1 instala [Windows Management Framework 5.1](https://www.microsoft.com/download/details.aspx?id=54616)). También funciona en PowerShell 7.
* Privilegios de Administrador (salvo en modo simulación).
* Conexión a Internet para la descarga de programas y algunas herramientas.

### Modo simulación (pruébalo sin riesgo)
`-DryRun` recorre todos los menús y muestra exactamente qué valores del Registro, comandos e instaladores se usarían, **sin cambiar nada** (no requiere Administrador):

```powershell
.\ARKANO.ps1 -DryRun
```

### Uso desatendido (post-instalación de ArkanoidOS, scripts o la versión GUI)

```powershell
.\ARKANO.ps1 -ListSoftware
.\ARKANO.ps1 -ListTweaks
.\ARKANO.ps1 -CreateRestorePoint "Antes de ARKANO" -Install firefox,vlc,7zip -Tweak games-priority,gamedvr-off -TweakMode Recommended
```

El código de salida es el número de operaciones que fallaron (0 = todo correcto).

## Seguridad: copias de seguridad automáticas 🛡️
* **Antes de importar cualquier `.reg`, el bot lee el valor actual de cada entrada y genera un archivo de reversión** (valores anteriores, valores nuevos que se borrarán, claves creadas que se eliminarán y claves borradas exportadas con `reg export`). Las copias se guardan en `%ProgramData%\ARKANO\Backups\` y se restauran desde **Optimizar el sistema → R. Revertir un ajuste aplicado**, que además reactiva las tareas programadas y el plan de energía anteriores.
* Antes del primer ajuste de riesgo medio o alto de cada sesión, el bot ofrece activar la Protección del sistema y crear un punto de restauración.
* **Selector de entradas**: en cada ajuste puedes aplicar todo el `.reg` original (`T`), elegir entrada por entrada (`P`: marcar/desmarcar, seleccionar o desactivar todo) u omitirlo (`N`). Las entradas delicadas aparecen señaladas con su motivo; nada se elimina de los archivos.
* Los ajustes de riesgo alto (Windows Defender, Security Health) piden escribir `CONFIRMAR`. Para Defender, el bot comprueba la *Protección contra alteraciones* y, si está activa, te indica cómo desactivarla tú mismo en Seguridad de Windows (si no, Windows ignoraría el ajuste).
* La herramienta de formateo nunca permite formatear la unidad del sistema y pide escribir otra vez la letra de la unidad; el gestor de procesos se niega a terminar procesos críticos.
* **Activar Office** usa los scripts oficiales de Office (OSPP.VBS) con tu clave comprada o por volumen: `/unpkey`, `/inpkey`, `/sethst` + `/setprt` (módulo KMS de empresa opcional, desactivado por defecto; su uso corre bajo tu responsabilidad) y `/act`.
* Todo queda registrado en `%ProgramData%\ARKANO\Logs\`.

## Estructura del proyecto 🗂️

```
ARKANO.cmd                      Lanzador (elevación + PowerShell de 64 bits)
ARKANO.ps1                      Punto de entrada: parámetros, carga de módulos, modo desatendido
src/
  data/
    software.json               Catálogo de programas (winget, URLs oficiales, requisitos, detección)
    target.json                 Sistema de esta rama (oculta lo que no existe en él)
    tweaks.json                 Catálogo de ajustes de optimización (archivos .reg, riesgos, acciones)
  modules/
    Arkano.Core.psm1            Estado, log, consola, detección del sistema, descargas, procesos
    Arkano.Registry.psm1        Importación de .reg con copia de seguridad y restauración
    Arkano.Software.psm1        1. Descarga / instalación de programas
    Arkano.Personalization.psm1 2. Personalización
    Arkano.Optimization.psm1    3. Optimización
    Arkano.Toolbox.psm1         4. Caja de Herramientas
    Arkano.SystemProtection.psm1 5. Protección del sistema / puntos de restauración
    Arkano.Menu.psm1            Interfaz de consola (menús y conversaciones del bot)
  assets/
    reg_files/                  Ajustes del Registro (.reg originales, no se modifican)
    themes/                     Temas oficiales (.deskthemepack)
    rainmeter_skins/            Coloca aquí archivos .rmskin para ofrecerlos en el menú
_legacy_beta/                   Código beta original, conservado como referencia
```

### Compartido con la versión GUI
* **La lógica y la interfaz están separadas**: las funciones de acción (`Install-ArkanoSoftware`, `Invoke-ArkanoTweak`, `New-ArkanoRestorePoint`, `Set-ArkanoAccentColor`, etc.) no piden datos por consola; reciben parámetros y devuelven un objeto `{ Success, Message, RebootRequired, Data }`. La GUI puede llamarlas directamente (por ejemplo con un *runspace* de PowerShell desde C#) o invocar `ARKANO.ps1` en modo desatendido.
* **Los catálogos `software.json` y `tweaks.json` son la única fuente de datos**: la GUI puede leerlos para construir sus listas, y añadir un programa o ajuste nuevo no requiere tocar código.

## DISCLAIMER ⚠️
Algunas funcionalidades del bot sólo funcionan en ArkanoidOS (el mismo bot las tiene marcadas de esa manera). Para dichas funcionalidades, puedes abrir un problema nuevo en la pestaña Issues describiendo:
* Sistema donde el bot se está ejecutando
* Funcionalidad no disponible a usar
* Versión de PowerShell instalada
  
O puedes preguntar en los canales de contacto oficiales de ArkanoidOS, o también acudir a la Base de Conocimientos oficial para obtener más detalles al respecto.

## Funcionalidades ⚙
Este script tipo bot ofrece una variedad de funcionalidades para facilitar la configuración inicial, la personalización, optimización y modificación útil en ArkanoidOS. Algunas de las características principales incluyen:

- Descarga e instalación de programas: Para facilitar la configuración inicial en nuestro sistema, esta opción permite la descarga e instalación automatizada de varios programas útiles, tales como:
    - Google Chrome
    - Microsoft Edge
    - Brave
    - Mozilla Firefox
    - Navegador LibreWolf
    - VLC Media Player
    - K-Lite Codec Pack
    - Rainmeter (esta opción es recomendada sólo para los usuarios de ArkanoidOS + (Plus) y VIP)
    - Lively Wallpaper (esta opción es recomendada sólo para los usuarios de ArkanoidOS + (Plus) y VIP)
    - 7-Zip
    - IDM (Internet Download Manager)
    - Microsoft PowerToys (sólo utilizable en ediciones y versiones de ArkanoidOS basadas en versiones de Windows compatibles con Microsoft PowerToys)

- Configuración de la personalización: Permite ajustar la apariencia y el funcionamiento del sistema operativo, como la instalación de skins de Rainmeter, la personalización del Explorador de archivos y la gestión de aplicaciones predeterminadas.

- Optimización del sistema: Proporciona opciones para mejorar el rendimiento de ArkanoidOS, como la desactivación de servicios innecesarios, la optimización de la conexión a Internet y la priorización de recursos para juegos.

- Activación de parámetros útiles: Ofrece utilidades adicionales, como la limpieza de archivos temporales, la desinstalación de aplicaciones no deseadas y la configuración de opciones de energía, además de permitirte activar características adicionales en Windows.

## Características particulares ✨
Nuestro bot, ARKANO Assistance Bot, se destaca por:

- Comunicación amigable con el usuario: Parece que hablaras con un humano. Nuestro bot presenta mensajes claros y sencillos, aparte de presentarse muy amable en cada interacción en las opciones, facilitando la interacción y comprensión de las opciones disponibles.

- Amplia variedad de opciones: Proporciona un extenso conjunto de opciones para sacarle el máximo partido y jugo a ArkanoidOS, adaptándose a las necesidades y preferencias individuales de los usuarios.

- Diseñado específicamente para ArkanoidOS: El bot ha sido desarrollado teniendo en cuenta las características y peculiaridades de ArkanoidOS, brindando una experiencia optimizada y coherente con el sistema operativo.

## Ediciones y versiones compatibles ✅ / ⚠ / ❌
El ARKANO Assistance Bot empezará a desplegarse a partir de las siguientes versiones de ArkanoidOS, partiendo de la build más reciente (ArkanoidOS 11 + (Plus) v2023.02.00 Rev02 "Esland Valley" - Moments 2 Update).
A medida que la demanda lo pida (es decir, a medida que los usuarios de ArkanoidOS lo usen lo vayan pidiendo), se empezará a incluir como agregado en las versiones ya lanzadas de ArkanoidOS.

## Opciones del menú principal

El menú principal del bot ofrece las siguientes opciones:

1. Descarga / Instalación de programas:
    - Google Chrome
    - Microsoft Edge
    - Mozilla Firefox
    - Navegador LibreWolf
    - VLC Media Player
    - K-Lite Codec Pack
    - Rainmeter (esta opción es recomendada sólo para los usuarios de ArkanoidOS + (Plus) y VIP)
    - Lively Wallpaper (esta opción es recomendada sólo para los usuarios de ArkanoidOS + (Plus) y VIP)
    - 7-Zip
    - IDM (Internet Download Manager)
    - Microsoft PowerToys (sólo utilizable en ediciones y versiones de ArkanoidOS basadas en versiones de Windows compatibles con Microsoft PowerToys)

2. Configurar la personalización:
   - Activar el modo oscuro o claro para todas las aplicaciones (sólo para ArkanoidOS 10 y 11)
   - Activar/Desactivar efectos de transparencia
   - Cambiar el color de énfasis del sistema
   - Aplicar los temas para Windows oficiales de ArkanoidOS
   - Desactivar Mostrar sugerencias ocasionalmente en Inicio
   - Cambiar fuente del sistema
   - Instalar skin de Rainmeter (sólo si está instalado)

3. Optimización del sistema:
   - Apagar el servicio de ubicación para tu cuenta y aplicaciones
   - Añadir prioridad en el Registro de Windows para los juegos
   - Evitar que las aplicaciones innecesarias se autoinicien con el sistema
   - Desactivar el Xbox Game Bar
   - Desactivar la limitación de energía (Power Throttling)
   - Deshabilitar Bloatware (apps no deseadas)
   - Desactivar la sincronización
   - Desactivar el Game DVR (Xbox Game Bar, para grabar clips y capturar pantalla)
   - Desactivar la telemetría (Modo suave)
   - Desactivar optimizaciones de pantalla completa para el Game DVR
   - Deshabilitar aplicaciones en segundo plano
   - Aplicar tweaks de rendimiento generales (priorizar reloj del sistema, mejorar tiempo de apagado, cierre de servicios previo a apagado, etc.)
   - Habilitar paginaciones grandes para mejores niveles de FPS para juegos populares (Warframe, League of Legends, The Witcher 3 y GTA V)
   - Optimizar la conexión a Internet (limitar las conexiones simultáneas permitidas, activar envío de datos no bloqueantes, etc.)
   - Personalizar la rapidez, fluidez y apariencia del cursor del mouse
   - Aumentar tu rendimiento al 20% (ArkanoidOS Rocket Boost Mode)
   - Desactivar Windows Search
   - Desactivar Windows Security Health Hub
   - Desactivar Servicios de diagnóstico
   - Desactivar la telemetría (Modo AGRESIVO)
   - Desactivar efectos de transparencia
   - Desactivar servicios de Xbox
   - Desactivar Windows Defender (¡por completo!)
   - Establecer en ALTA la prioridad de la CPU y la GPU
   - Desactivar el Administrador de mapas descargados
   - Desactivar TODA la ejecución en segundo plano

4. Caja de Herramientas de ArkanoidOS / ArkanoidOS Toolbox:
   - Ejecutar CHKDSK
   - Ejecutar la herramienta SFC (System File Checker)
   - Escanear el sistema en busca de daños (argumento /ScanHealth de DISM (Herramienta Administración y mantenimiento de imágenes de implementación))
   - Escanear el sistema en busca de daños y repararlos (argumento /RestoreHealth de DISM (Herramienta Administración y mantenimiento de imágenes de implementación))
   - Ejecutar DISKPART (Administrador de discos, volúmenes y particiones desde la línea de comandos)
   - Liberar espacio en disco (ejecutar cleanmgr)
   - Activar Office
   - Conoce tu IP (ipconfig)
   - Limpia la caché del DNS (ipconfig /flushdns)
   - Formatea unidades (¡úsala con cuidado!)
   - Lista de todos los procesos activos en el sistema
   - Matar o terminar procesos o árboles de procesos activos
   - Ejecuta el WinSAT (hacer un benchmark del PC)
   - Detectar, descargar y actualizar controladores/drivers (Método DriversCloud)
   - Detectar, descargar y actualizar controladores/drivers (Método Intel DSA (Driver & Support Assistant))
   - Realiza un ping de la red (ping google.com)
   - Limpiar archivos temporales
     
5. Activar Protección del sistema / Crear punto de restauración (¡recomendado!)
   
   Permite activar la Protección del sistema en el disco donde está instalado ArkanoidOS, para permitir la creación de puntos de restauración, y, en caso de surgir       problemas, usar la utilidad Restaurar sistema para deshacer los cambios problemáticos.

## Versión con interfaz gráfica 🖥️
El ARKANO Assistance Bot también tiene una versión GUI para Windows 11, 10, 8.1 y 7, en español e inglés, que usa este mismo motor: [ARKANO Assistance Bot for ArkanoidOS (GUI)](https://github.com/jointhearkanoid/ARKANO-Assistance-Bot-for-ArkanoidOS-GUI). Las dos versiones pueden instalarse a la vez.

## Licencia

El código del ARKANO Assistance Bot se distribuye bajo la Licencia Apache 2.0. Puedes encontrar más información en el archivo [LICENSE](./LICENSE).

## Donativos 
Si te gusta el bot, también te gusta ArkanoidOS en todas sus ediciones y deseas apoyarnos monetariamente, ¡es bienvenido! Tus donaciones y apoyo como estos nos brindan recursos para segurite brindando una experiencia de uso excepcional, y contribuyen a que ArkanoidOS pueda seguirse manteniendo en pie.
Si deseas donarnos, puedes hacerlo donando cualquier cantidad que desees de 2 formas:

* Globalmente al proyecto, mediante nuestro Ko-fi oficial:
  [![ko-fi](https://ko-fi.com/img/githubbutton_sm.svg)](https://ko-fi.com/K3K4J7EHM)
* Personalmente, mediante mi PayPal:
  https://paypal.me/DJ25JSAB345?country.x=CO&locale.x=es_XC
  
Una vez recibamos tu donativo, en todos los canales de interacción oficiales de ArkanoidOS (Discord, Telegram, Ko-fi y YouTube) recibirás el rol "Mecenas ArkanoidOS" en sus variantes Pro, Silver y Gold, para ser identificado como donador en la comunidad, además de recibir acceso a las versiones de la edición VIP de ArkanoidOS.

¡Anímate a donar!

## Agradecimientos especiales

Queremos agradecer a todo el equipo de ArkanoidOS, incluyendo al equipo del Programa Insider de ArkanoidOS y los grupos de informática en la plataforma Telegram, por su apoyo y contribuciones al proyecto. Sin su ayuda, este bot no sería posible.

¡Gracias a todos por su participación y por utilizar el ARKANO Assistance Bot!

Con ❤ por Rayden_Berzerk409

Líder de HELIOS Tech Labs y creador de ArkanoidOS
