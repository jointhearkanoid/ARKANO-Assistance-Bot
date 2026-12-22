#Requires -Version 3.0
<#
    ARKANO Assistance Bot for ArkanoidOS, v1.0
    Módulo: Arkano.Core
    Utilidades compartidas: estado global, registro (log), interfaz de consola,
    detección del sistema, descargas, procesos y acceso al Registro.

    Diseño: las funciones de "acción" de los demás módulos NO piden datos al
    usuario; reciben parámetros y devuelven un objeto de resultado
    (New-ArkanoResult). Así la futura GUI (WinUI 3) puede reutilizar la misma
    lógica, y la interfaz de consola vive aparte (Arkano.Menu.psm1).
#>

# ---------------------------------------------------------------------------
# Estado global compartido entre módulos
# ---------------------------------------------------------------------------
$script:Context = @{
    Version          = '1.0.1'
    Root             = $null
    AssetsDir        = $null
    DataDir          = $null      # Datos de solo lectura del bot (src\data)
    StateDir         = $null      # %ProgramData%\ARKANO (logs, copias de seguridad)
    LogFile          = $null
    BackupDir        = $null
    DownloadDir      = $null
    DryRun           = $false
    HostMode         = 'Console'   # Console | Gui
    SystemInfo       = $null
    Target           = $null      # Sistema para el que está hecha esta rama (src\data\target.json); $null = todos
    RestorePointAsked = $false
    UserAgent        = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) ARKANO-Assistance-Bot/1.0'
}

function Get-ArkanoContext { return $script:Context }

function Initialize-Arkano {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$Root,
        [switch]$DryRun,
        [switch]$Gui
    )
    $ctx = $script:Context
    $ctx.Root      = $Root
    $ctx.AssetsDir = Join-Path $Root 'src\assets'
    $ctx.DataDir   = Join-Path $Root 'src\data'
    $ctx.DryRun    = [bool]$DryRun
    $ctx.HostMode  = $(if ($Gui) { 'Gui' } else { 'Console' })

    $programData = $env:ProgramData
    if (-not $programData) { $programData = Join-Path $env:SystemDrive 'ProgramData' }
    $ctx.StateDir    = Join-Path $programData 'ARKANO'
    $ctx.BackupDir   = Join-Path $ctx.StateDir 'Backups'
    $ctx.DownloadDir = Join-Path $env:TEMP 'ARKANO\Downloads'
    $logDir          = Join-Path $ctx.StateDir 'Logs'

    foreach ($dir in @($ctx.StateDir, $ctx.BackupDir, $logDir)) {
        try { if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null } }
        catch { }
    }
    # Si no se puede escribir en ProgramData (p. ej. sin privilegios en modo simulación), usar TEMP
    $ctx.LogFile = Join-Path $logDir ('ARKANO_{0}.log' -f (Get-Date -Format 'yyyyMMdd'))
    try { Add-Content -LiteralPath $ctx.LogFile -Value '' -ErrorAction Stop }
    catch {
        $ctx.StateDir  = Join-Path $env:TEMP 'ARKANO'
        $ctx.BackupDir = Join-Path $ctx.StateDir 'Backups'
        $logDir        = Join-Path $ctx.StateDir 'Logs'
        New-Item -ItemType Directory -Path $ctx.BackupDir, $logDir -Force | Out-Null
        $ctx.LogFile = Join-Path $logDir ('ARKANO_{0}.log' -f (Get-Date -Format 'yyyyMMdd'))
    }

    Enable-ArkanoModernTls
    $ctx.SystemInfo = Get-ArkanoSystemInfo
    $ctx.Target = $null
    if (Test-Path -LiteralPath (Join-Path $ctx.DataDir 'target.json')) { $ctx.Target = Get-ArkanoData -Name 'target' }
    Write-ArkanoLog ("==== Sesión iniciada. ARKANO {0} | {1} (build {2}.{3}) | PS {4} | Simulación: {5}" -f `
        $ctx.Version, $ctx.SystemInfo.ProductName, $ctx.SystemInfo.Build, $ctx.SystemInfo.UBR, `
        $ctx.SystemInfo.PSVersion, $ctx.DryRun)
}

# ---------------------------------------------------------------------------
# Resultados y registro (log)
# ---------------------------------------------------------------------------
function New-ArkanoResult {
    param(
        [bool]$Success = $true,
        [string]$Message = '',
        [bool]$RebootRequired = $false,
        $Data = $null
    )
    return [pscustomobject]@{
        Success        = $Success
        Message        = $Message
        RebootRequired = $RebootRequired
        Data           = $Data
    }
}

function Write-ArkanoLog {
    param([string]$Message, [ValidateSet('INFO', 'OK', 'WARN', 'ERROR')][string]$Level = 'INFO')
    $file = $script:Context.LogFile
    if (-not $file) { return }
    try {
        $line = '{0} [{1}] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Level, $Message
        Add-Content -LiteralPath $file -Value $line -Encoding UTF8 -ErrorAction Stop
    } catch { }
}

# Escribe un mensaje con estilo del bot y lo registra en el log.
function Write-Arkano {
    param(
        [Parameter(Position = 0)][string]$Message = '',
        [ValidateSet('Info', 'Bot', 'Success', 'Warning', 'Error', 'Muted', 'Step')][string]$Type = 'Info'
    )
    switch ($Type) {
        'Bot'     { Write-Host 'ARKANO > ' -ForegroundColor Cyan -NoNewline; Write-Host $Message; Write-ArkanoLog $Message }
        'Success' { Write-Host "[OK] $Message" -ForegroundColor Green; Write-ArkanoLog $Message 'OK' }
        'Warning' { Write-Host "[!] $Message" -ForegroundColor Yellow; Write-ArkanoLog $Message 'WARN' }
        'Error'   { Write-Host "[X] $Message" -ForegroundColor Red; Write-ArkanoLog $Message 'ERROR' }
        'Muted'   { Write-Host $Message -ForegroundColor DarkGray }
        'Step'    { Write-Host ">> $Message" -ForegroundColor Magenta; Write-ArkanoLog $Message }
        default   { Write-Host $Message }
    }
}

function Write-ArkanoResult {
    param([Parameter(Mandatory = $true)]$Result)
    if ($Result.Success) { Write-Arkano $Result.Message -Type Success }
    else { Write-Arkano $Result.Message -Type Error }
    if ($Result.RebootRequired) {
        Write-Arkano 'Algunos cambios se aplicarán por completo después de reiniciar el equipo.' -Type Warning
    }
}

# ---------------------------------------------------------------------------
# Interfaz de consola
# ---------------------------------------------------------------------------
function Get-ArkanoConsoleWidth {
    try { $w = $Host.UI.RawUI.WindowSize.Width; if ($w -ge 40) { return [Math]::Min($w - 1, 110) } } catch { }
    return 100
}

function Show-ArkanoHeader {
    param([Parameter(Mandatory = $true)][string]$Title)
    $width = Get-ArkanoConsoleWidth
    $line  = '-' * $width
    $inner = $width - 2
    $pad   = [Math]::Max(0, [int](($inner - $Title.Length) / 2))
    $text  = (' ' * $pad) + $Title
    $text  = $text.PadRight($inner).Substring(0, $inner)
    Write-Host $line -ForegroundColor DarkCyan
    Write-Host ('|' + (' ' * $inner) + '|') -ForegroundColor DarkCyan
    Write-Host '|' -ForegroundColor DarkCyan -NoNewline
    Write-Host $text -ForegroundColor White -NoNewline
    Write-Host '|' -ForegroundColor DarkCyan
    Write-Host ('|' + (' ' * $inner) + '|') -ForegroundColor DarkCyan
    Write-Host $line -ForegroundColor DarkCyan
}

function Show-ArkanoSeparator {
    Write-Host ('-' * (Get-ArkanoConsoleWidth)) -ForegroundColor DarkCyan
}

# Pregunta Sí/No. Acepta S, Si, Sí, Y, Yes / N, No. Repite hasta obtener una respuesta válida.
function Read-ArkanoYesNo {
    param([Parameter(Mandatory = $true)][string]$Prompt, [Nullable[bool]]$Default = $null)
    $suffix = '(S/N)'
    if ($Default -eq $true) { $suffix = '(S/n)' } elseif ($Default -eq $false) { $suffix = '(s/N)' }
    while ($true) {
        $answer = Read-Host "$Prompt $suffix"
        if ($null -eq $answer) { $answer = '' }
        $answer = $answer.Trim().ToLowerInvariant()
        if ($answer -eq '' -and $null -ne $Default) { return [bool]$Default }
        if (@('s', 'si', 'sí', 'y', 'yes') -contains $answer) { return $true }
        if (@('n', 'no') -contains $answer) { return $false }
        Write-Arkano 'Disculpa, no entendí tu respuesta. Responde con S (sí) o N (no).' -Type Warning
    }
}

# Lee una opción y valida que esté en la lista permitida (sin distinguir mayúsculas).
function Read-ArkanoChoice {
    param([Parameter(Mandatory = $true)][string]$Prompt, [Parameter(Mandatory = $true)][string[]]$Valid)
    while ($true) {
        $answer = Read-Host $Prompt
        if ($null -eq $answer) { $answer = '' }
        $answer = $answer.Trim()
        foreach ($v in $Valid) { if ($v -ieq $answer) { return $v } }
        Write-Arkano '¡Opción inválida! Por favor, elige una de las opciones de la lista.' -Type Warning
    }
}

# Lee una lista de números tipo "1,3,5-7". Devuelve enteros únicos y ordenados dentro de [1, Max].
function Read-ArkanoMultiChoice {
    param([Parameter(Mandatory = $true)][string]$Prompt, [Parameter(Mandatory = $true)][int]$Max)
    while ($true) {
        $answer = Read-Host $Prompt
        if ([string]::IsNullOrWhiteSpace($answer)) { return @() }
        $result = New-Object System.Collections.Generic.List[int]
        $ok = $true
        foreach ($part in ($answer -split '[,; ]+' | Where-Object { $_ })) {
            if ($part -match '^(\d+)-(\d+)$') {
                $a = [int]$Matches[1]; $b = [int]$Matches[2]
                if ($a -gt $b) { $t = $a; $a = $b; $b = $t }
                for ($i = $a; $i -le $b; $i++) { $result.Add($i) }
            } elseif ($part -match '^\d+$') { $result.Add([int]$part) }
            else { $ok = $false }
        }
        $values = @($result | Sort-Object -Unique)
        if ($ok -and $values.Count -gt 0 -and ($values | Where-Object { $_ -lt 1 -or $_ -gt $Max }).Count -eq 0) { return $values }
        Write-Arkano "Formato inválido. Usa números del 1 al $Max separados por comas (ej.: 1,3,5-7)." -Type Warning
    }
}

function Wait-ArkanoKey {
    param([string]$Message = 'Presiona cualquier tecla para continuar...')
    Write-Host ''
    Write-Host $Message -ForegroundColor DarkGray
    $redirected = $false
    try { $redirected = [Console]::IsInputRedirected } catch { }
    if ($redirected) { $null = Read-Host; return }
    try { $null = $Host.UI.RawUI.ReadKey('NoEcho,IncludeKeyDown') }
    catch { $null = Read-Host }   # Hosts sin RawUI (ISE, VS Code, redirección)
}

# Muestra un menú numerado. Items: cadenas o hashtables @{ Label=''; Note=''; Tag='' }.
# Devuelve la opción elegida como cadena ('0' = regresar/salir) o una de las ExtraKeys.
# Los elementos con MinBuild se ocultan si no existen en el sistema de esta rama. Siempre devuelve la
# posición original del elemento en -Items, aunque en pantalla se numeren de corrido.
function Show-ArkanoMenu {
    param(
        [Parameter(Mandatory = $true)][string]$Title,
        [Parameter(Mandatory = $true)][object[]]$Items,
        [string]$BackLabel = 'Regresar al menú anterior',
        [hashtable]$ExtraKeys = @{},
        [string]$Prompt = '¿Qué deseas hacer? Escribe el número de la opción',
        [switch]$NoClear
    )
    if (-not $NoClear) { Clear-Host }
    Show-ArkanoHeader -Title $Title
    $valid = New-Object System.Collections.Generic.List[string]
    $original = @{}
    $shown = 0
    for ($i = 0; $i -lt $Items.Count; $i++) {
        $item = $Items[$i]
        if ($item -is [hashtable] -and $item.MinBuild -and -not (Test-ArkanoTargetIncludes $item.MinBuild)) { continue }
        $shown++
        $original[[string]$shown] = [string]($i + 1)
        $num  = $shown.ToString().PadLeft(2)
        if ($item -is [hashtable]) {
            Write-Host ("{0}. " -f $num) -NoNewline -ForegroundColor Cyan
            Write-Host $item.Label -NoNewline
            if ($item.Tag) { Write-Host (' ' + $item.Tag) -NoNewline -ForegroundColor Green }
            Write-Host ''
            if ($item.Note) { Write-Host ('     ' + $item.Note) -ForegroundColor DarkGray }
        } else {
            Write-Host ("{0}. " -f $num) -NoNewline -ForegroundColor Cyan
            Write-Host $item
        }
        $valid.Add([string]$shown)
    }
    foreach ($key in ($ExtraKeys.Keys | Sort-Object)) {
        Write-Host (" {0}. " -f $key) -NoNewline -ForegroundColor Cyan
        Write-Host $ExtraKeys[$key]
        $valid.Add([string]$key)
    }
    Write-Host ' 0. ' -NoNewline -ForegroundColor Cyan
    Write-Host $BackLabel
    $valid.Add('0')
    Show-ArkanoSeparator
    $choice = Read-ArkanoChoice -Prompt $Prompt -Valid $valid.ToArray()
    if ($original.ContainsKey([string]$choice)) { return $original[[string]$choice] }
    return $choice
}

# ---------------------------------------------------------------------------
# Sistema
# ---------------------------------------------------------------------------
function Test-ArkanoAdmin {
    try {
        $identity  = [Security.Principal.WindowsIdentity]::GetCurrent()
        $principal = New-Object Security.Principal.WindowsPrincipal($identity)
        return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch { return $false }
}

function Get-ArkanoRegistryString {
    param([string]$Path, [string]$Name)
    try {
        $item = Get-ItemProperty -LiteralPath $Path -Name $Name -ErrorAction Stop
        return [string]$item.$Name
    } catch { return $null }
}

function Get-ArkanoCimInstance {
    param([Parameter(Mandatory = $true)][string]$ClassName, [string]$Namespace = 'root\cimv2', [string]$Filter)
    $params = @{ ClassName = $ClassName; Namespace = $Namespace; ErrorAction = 'Stop' }
    if ($Filter) { $params.Filter = $Filter }
    try {
        if (Get-Command Get-CimInstance -ErrorAction SilentlyContinue) { return Get-CimInstance @params }
    } catch { }
    $wmi = @{ Class = $ClassName; Namespace = $Namespace; ErrorAction = 'SilentlyContinue' }
    if ($Filter) { $wmi.Filter = $Filter }
    if (Get-Command Get-WmiObject -ErrorAction SilentlyContinue) { return Get-WmiObject @wmi }
    return $null
}

function Get-ArkanoSystemInfo {
    $cv = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
    $build = 0
    [void][int]::TryParse((Get-ArkanoRegistryString $cv 'CurrentBuildNumber'), [ref]$build)
    if ($build -eq 0) { $build = [Environment]::OSVersion.Version.Build }
    $ubr = 0
    try { $ubr = [int](Get-ItemProperty -LiteralPath $cv -Name UBR -ErrorAction Stop).UBR } catch { }

    $productName = Get-ArkanoRegistryString $cv 'ProductName'
    if ($build -ge 22000 -and $productName) { $productName = $productName -replace 'Windows 10', 'Windows 11' }
    $displayVersion = Get-ArkanoRegistryString $cv 'DisplayVersion'
    if (-not $displayVersion) { $displayVersion = Get-ArkanoRegistryString $cv 'ReleaseId' }

    $family = 'Desconocido'
    if ($build -ge 22000) { $family = '11' }
    elseif ($build -ge 10240) { $family = '10' }
    elseif ($build -ge 9600) { $family = '8.1' }
    elseif ($build -ge 9200) { $family = '8' }
    elseif ($build -ge 7600) { $family = '7' }

    $archRaw = $env:PROCESSOR_ARCHITEW6432
    if (-not $archRaw) { $archRaw = $env:PROCESSOR_ARCHITECTURE }
    switch ($archRaw) {
        'AMD64' { $arch = 'x64' }
        'ARM64' { $arch = 'arm64' }
        default { $arch = 'x86' }
    }

    # Identificación de ArkanoidOS (antes Resurrection OS) mediante la información OEM
    $oem = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\OEMInformation'
    $oemText = ('{0} {1}' -f (Get-ArkanoRegistryString $oem 'Manufacturer'), (Get-ArkanoRegistryString $oem 'Model')).Trim()
    $isArkanoid = $oemText -match '(?i)arkanoid\s*os|resurrection\s*os'
    $tier = 'Ninguna'
    if ($isArkanoid) {
        if ($oemText -match '(?i)\bVIP\b') { $tier = 'VIP' }
        elseif ($oemText -match '(?i)\+|\bPlus\b') { $tier = 'Plus' }
        elseif ($oemText -match '(?i)\bGo\b') { $tier = 'Go' }
        elseif ($oemText -match '(?i)\bFull\b') { $tier = 'Full' }
        else { $tier = 'Estándar' }
    }

    $winget = $null
    $cmd = Get-Command winget -ErrorAction SilentlyContinue
    if ($cmd) { $winget = $cmd.Source }

    return [pscustomobject]@{
        ProductName      = $productName
        DisplayVersion   = $displayVersion
        EditionId        = Get-ArkanoRegistryString $cv 'EditionID'
        Build            = $build
        UBR              = $ubr
        Family           = $family
        Architecture     = $arch
        Is64BitOS        = [Environment]::Is64BitOperatingSystem
        Is64BitProcess   = [Environment]::Is64BitProcess
        IsArkanoidOS     = [bool]$isArkanoid
        ArkanoidOEM      = $oemText
        ArkanoidTier     = $tier
        PSVersion        = $PSVersionTable.PSVersion.ToString()
        WingetPath       = $winget
        SystemDrive      = $env:SystemDrive
    }
}

# Indica si algo que requiere MinBuild existe en el sistema de esta rama (target.json). Lo que no
# existe se oculta de menús y catálogos. Sin target.json (p. ej. en la versión GUI) no se oculta nada.
function Test-ArkanoTargetIncludes {
    param([int]$MinBuild = 0)
    $target = $script:Context.Target
    if (-not $target) { return $true }
    $max = [int](Get-ArkanoProperty $target 'maxBuild')
    return ($max -le 0 -or $MinBuild -le $max)
}

# Devuelve $null si se cumplen los requisitos, o un texto con el motivo si no.
function Test-ArkanoRequirement {
    param([int]$MinBuild = 0, [int]$MaxBuild = 0, [string[]]$Architectures)
    $si = $script:Context.SystemInfo
    if (-not $si) { $si = Get-ArkanoSystemInfo }
    if ($MinBuild -gt 0 -and $si.Build -lt $MinBuild) {
        return ('Requiere una versión más reciente de Windows/ArkanoidOS (build {0} o superior; tienes la {1}).' -f $MinBuild, $si.Build)
    }
    if ($MaxBuild -gt 0 -and $si.Build -gt $MaxBuild) {
        return ('Sólo está disponible hasta la build {0} (tienes la {1}).' -f $MaxBuild, $si.Build)
    }
    if ($Architectures -and $Architectures.Count -gt 0 -and ($Architectures -notcontains $si.Architecture)) {
        return ('No es compatible con la arquitectura {0} (compatible: {1}).' -f $si.Architecture, ($Architectures -join ', '))
    }
    return $null
}

function Get-ArkanoSystemSummary {
    $si = $script:Context.SystemInfo
    $text = '{0} {1} (build {2}.{3}, {4})' -f $si.ProductName, $si.DisplayVersion, $si.Build, $si.UBR, $si.Architecture
    if ($si.IsArkanoidOS) { $text += ' | ArkanoidOS edición: ' + $si.ArkanoidTier }
    return $text
}

# ---------------------------------------------------------------------------
# Red y descargas
# ---------------------------------------------------------------------------
function Enable-ArkanoModernTls {
    # Windows 7/8.1 y PowerShell 5.1 usan TLS 1.0 por defecto: activar TLS 1.2 (y 1.3 si existe).
    foreach ($proto in @(3072, 12288)) {
        try {
            [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]$proto
        } catch { }
    }
}

function Get-ArkanoWebContent {
    param([Parameter(Mandatory = $true)][string]$Url, [hashtable]$Headers = @{})
    $client = New-Object System.Net.WebClient
    $client.Headers['User-Agent'] = $script:Context.UserAgent
    foreach ($k in $Headers.Keys) { $client.Headers[$k] = $Headers[$k] }
    $client.Encoding = [Text.Encoding]::UTF8
    try { return $client.DownloadString($Url) } finally { $client.Dispose() }
}

function Get-ArkanoSafeFileName {
    param([string]$Name, [string]$DefaultExtension = '.exe')
    if (-not $Name) { $Name = 'descarga' }
    $Name = [Uri]::UnescapeDataString($Name)
    foreach ($c in [IO.Path]::GetInvalidFileNameChars()) { $Name = $Name.Replace([string]$c, '_') }
    if (-not [IO.Path]::GetExtension($Name) -or [IO.Path]::GetExtension($Name).Length -gt 5) { $Name += $DefaultExtension }
    return $Name
}

# Descarga un archivo mostrando el progreso. Devuelve la ruta local.
function Invoke-ArkanoDownload {
    param(
        [Parameter(Mandatory = $true)][string]$Url,
        [string]$DestinationFolder,
        [string]$FileName,
        [string]$DefaultExtension = '.exe'
    )
    if (-not $DestinationFolder) { $DestinationFolder = $script:Context.DownloadDir }
    if (-not (Test-Path -LiteralPath $DestinationFolder)) { New-Item -ItemType Directory -Path $DestinationFolder -Force | Out-Null }

    Write-ArkanoLog "Descargando: $Url"
    $request = [Net.HttpWebRequest]::Create($Url)
    $request.UserAgent = $script:Context.UserAgent
    $request.AllowAutoRedirect = $true
    $request.Timeout = 60000
    $request.ReadWriteTimeout = 120000
    $response = $request.GetResponse()
    try {
        if (-not $FileName) {
            $cd = $response.Headers['Content-Disposition']
            if ($cd -and $cd -match 'filename\*?=(?:UTF-8'''')?"?([^";]+)"?') { $FileName = $Matches[1] }
            else { $FileName = $response.ResponseUri.Segments[-1] }
        }
        $FileName = Get-ArkanoSafeFileName -Name $FileName -DefaultExtension $DefaultExtension
        $target = Join-Path $DestinationFolder $FileName
        $total = $response.ContentLength
        $stream = $response.GetResponseStream()
        $file = [IO.File]::Create($target)
        try {
            $buffer = New-Object byte[] 131072
            $done = [int64]0
            $lastPct = -1
            while (($read = $stream.Read($buffer, 0, $buffer.Length)) -gt 0) {
                $file.Write($buffer, 0, $read)
                $done += $read
                if ($total -gt 0) {
                    $pct = [int](($done * 100) / $total)
                    if ($pct -ne $lastPct) {
                        Write-Progress -Activity "Descargando $FileName" -Status ('{0:N1} MB de {1:N1} MB' -f ($done / 1MB), ($total / 1MB)) -PercentComplete $pct
                        $lastPct = $pct
                    }
                } elseif (($done % 5MB) -lt $read) {
                    Write-Progress -Activity "Descargando $FileName" -Status ('{0:N1} MB descargados' -f ($done / 1MB))
                }
            }
        } finally { $file.Close(); $stream.Close() }
        Write-Progress -Activity "Descargando $FileName" -Completed
        if ((Get-Item -LiteralPath $target).Length -eq 0) { throw 'El archivo descargado está vacío.' }
        Write-ArkanoLog "Descarga completada: $target"
        return $target
    } finally { $response.Close() }
}

# ---------------------------------------------------------------------------
# Procesos
# ---------------------------------------------------------------------------
# Línea de 8 bits de una herramienta de Windows, leída byte a byte (ISO-8859-1). Casi todas escriben en
# la página OEM de la consola (850 en español: ipconfig, ping, cmd), pero algunas usan la ANSI (1252:
# chkdsk). Se decodifica con las dos y se elige la más verosímil: la que da más letras y, sobre todo,
# más minúsculas (las vocales acentuadas leídas con la página equivocada salen como mayúsculas o símbolos).
# Si una línea empata, se usa la página que ya ganó con claridad en esa misma ejecución
# ($script:ToolCodePage, que Invoke-ArkanoConsoleTool reinicia) y, si no hay ninguna, la OEM.
function ConvertFrom-ArkanoToolText {
    param([string]$Text)
    if (-not $Text -or $Text -notmatch '[^\x00-\x7F]') { return $Text }
    $bytes = [Text.Encoding]::GetEncoding(28591).GetBytes($Text)
    $info = [Globalization.CultureInfo]::CurrentCulture.TextInfo
    $results = @()
    foreach ($cp in @($info.OEMCodePage, $info.ANSICodePage) | Select-Object -Unique) {
        try { $candidate = [Text.Encoding]::GetEncoding($cp).GetString($bytes) } catch { continue }
        $score = 0
        foreach ($c in $candidate.ToCharArray()) {
            if ([int]$c -lt 128) { continue }
            if ([char]::IsLetter($c)) { $score++ }
            if ([char]::IsLower($c)) { $score++ }
        }
        $results += [pscustomobject]@{ CodePage = $cp; Text = $candidate; Score = $score }
    }
    if (-not $results) { return $Text }
    $top = @($results | Sort-Object Score -Descending)
    if ($top.Count -gt 1 -and $top[0].Score -eq $top[1].Score) {
        $remembered = $results | Where-Object { $_.CodePage -eq $script:ToolCodePage } | Select-Object -First 1
        if ($remembered) { return $remembered.Text }
        return $results[0].Text
    }
    $script:ToolCodePage = $top[0].CodePage
    return $top[0].Text
}

# Ejecuta un programa de consola mostrando su salida en la ventana actual. Devuelve el código de salida.
function Invoke-ArkanoConsoleTool {
    param([Parameter(Mandatory = $true)][string]$FilePath, [string[]]$Arguments = @(), [switch]$Interactive)
    $display = ('{0} {1}' -f $FilePath, ($Arguments -join ' ')).Trim()
    if ($script:Context.DryRun) {
        Write-Arkano "[SIMULACIÓN] Se ejecutaría: $display" -Type Muted
        Write-ArkanoLog "[SIMULACIÓN] $display"
        return 0
    }
    Write-ArkanoLog "Ejecutando: $display"
    $quoted = foreach ($a in $Arguments) {
        if ($a -match '[\s"]') { '"' + ($a -replace '"', '\"') + '"' } else { $a }
    }
    $psi = New-Object Diagnostics.ProcessStartInfo
    $psi.FileName = $FilePath
    $psi.Arguments = (@($quoted) -join ' ')
    $gui = ($script:Context.HostMode -eq 'Gui')
    if ($gui -and $Interactive) {
        # Herramientas interactivas (diskpart) desde la GUI: en su propia ventana de consola.
        $psi.UseShellExecute = $true
        try { [void][Diagnostics.Process]::Start($psi); return 0 }
        catch { Write-Arkano "No pude ejecutar ${FilePath}: $($_.Exception.Message)" -Type Error; return -1 }
    }
    $psi.UseShellExecute = $false
    if (-not $gui) {
        # Consola: el programa hereda la consola (sin redirección): su salida no se mezcla con el valor
        # de retorno, las herramientas que escriben en UTF-16 (sfc, dism) se ven bien y las barras de
        # progreso se actualizan en una sola línea. También permite herramientas interactivas (diskpart).
        try {
            $proc = [Diagnostics.Process]::Start($psi)
            $proc.WaitForExit()
            $code = $proc.ExitCode
        } catch {
            Write-Arkano "No pude ejecutar ${FilePath}: $($_.Exception.Message)" -Type Error
            $code = -1
        }
        Write-Host ''
        Write-ArkanoLog "Código de salida de ${FilePath}: $code"
        return [int]$code
    }

    # GUI (sin consola): se redirige la salida sin abrir ventanas. Cada línea se reenvía con
    # Write-Host y las líneas que se reescriben con un retorno de carro (porcentajes de sfc,
    # dism o chkdsk) se reenvían como progreso. sfc escribe en UTF-16 al redirigirse: se detecta.
    # La salida de 8 bits se lee byte a byte (ISO-8859-1) y cada línea se decodifica después con
    # ConvertFrom-ArkanoToolText, porque no todas las herramientas usan la misma página de códigos.
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.CreateNoWindow = $true
    $raw = [Text.Encoding]::GetEncoding(28591)
    $psi.StandardErrorEncoding = $raw
    $script:ToolCodePage = $null
    $activity = [IO.Path]::GetFileNameWithoutExtension($FilePath)
    try {
        $proc = [Diagnostics.Process]::Start($psi)
        $errTask = $proc.StandardError.ReadToEndAsync()
        $stream = $proc.StandardOutput.BaseStream
        $buffer = New-Object byte[] 4096
        $decoder = $null; $encoding = $null; $unicode = $false
        $line = New-Object Text.StringBuilder
        $pendingCr = $false
        while (($n = $stream.Read($buffer, 0, $buffer.Length)) -gt 0) {
            if (-not $decoder) {
                $unicode = ($n -ge 2 -and $buffer[1] -eq 0)
                $encoding = if ($unicode) { [Text.Encoding]::Unicode } else { $raw }
                $decoder = $encoding.GetDecoder()
            }
            $chars = New-Object char[] ($encoding.GetMaxCharCount($n))
            $count = $decoder.GetChars($buffer, 0, $n, $chars, 0)
            for ($i = 0; $i -lt $count; $i++) {
                $ch = $chars[$i]
                if ($ch -eq [char]10) {
                    $text = $line.ToString(); if (-not $unicode) { $text = ConvertFrom-ArkanoToolText $text }
                    Write-Host $text; [void]$line.Clear(); $pendingCr = $false; continue
                }
                if ($ch -eq [char]13) { $pendingCr = $true; continue }
                if ($pendingCr) {
                    $text = $line.ToString().Trim()
                    if ($text) {
                        if (-not $unicode) { $text = ConvertFrom-ArkanoToolText $text }
                        Write-Progress -Activity $activity -Status $text
                    }
                    [void]$line.Clear(); $pendingCr = $false
                }
                [void]$line.Append($ch)
            }
        }
        if ($line.Length -gt 0) {
            $text = $line.ToString(); if (-not $unicode) { $text = ConvertFrom-ArkanoToolText $text }
            Write-Host $text
        }
        $proc.WaitForExit()
        $code = $proc.ExitCode
        $err = $errTask.Result
        if ($err -and $err.Trim()) { foreach ($l in ($err -split "`r?`n")) { if ($l.Trim()) { Write-Host (ConvertFrom-ArkanoToolText $l) } } }
        Write-Progress -Activity $activity -Completed
    } catch {
        Write-Arkano "No pude ejecutar ${FilePath}: $($_.Exception.Message)" -Type Error
        $code = -1
    }
    Write-ArkanoLog "Código de salida de ${FilePath}: $code"
    return [int]$code
}

# Ejecuta un proceso capturando su salida (sin mostrarla). Devuelve ExitCode/Output/Error.
function Invoke-ArkanoNative {
    param([Parameter(Mandatory = $true)][string]$FilePath, [string]$Arguments = '', [switch]$IgnoreDryRun)
    if ($script:Context.DryRun -and -not $IgnoreDryRun) {
        Write-Arkano "[SIMULACIÓN] Se ejecutaría: $FilePath $Arguments" -Type Muted
        return [pscustomobject]@{ ExitCode = 0; Output = ''; Error = '' }
    }
    $psi = New-Object Diagnostics.ProcessStartInfo
    $psi.FileName = $FilePath
    $psi.Arguments = $Arguments
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.CreateNoWindow = $true
    try {
        $oem = [Text.Encoding]::GetEncoding([Globalization.CultureInfo]::CurrentCulture.TextInfo.OEMCodePage)
        $psi.StandardOutputEncoding = $oem
        $psi.StandardErrorEncoding = $oem
    } catch { }
    $proc = [Diagnostics.Process]::Start($psi)
    $errTask = $proc.StandardError.ReadToEndAsync()
    $out = $proc.StandardOutput.ReadToEnd()
    $proc.WaitForExit()
    $err = $errTask.Result
    # Las claves de producto no se guardan en el registro (log): sólo sus 5 últimos caracteres.
    $logArgs = $Arguments -replace '(?i)(/inpkey:)[A-Z0-9]{5}(-[A-Z0-9]{5}){3}-', '$1XXXXX-XXXXX-XXXXX-XXXXX-'
    Write-ArkanoLog ("Proceso '{0} {1}' terminó con código {2}" -f $FilePath, $logArgs, $proc.ExitCode)
    return [pscustomobject]@{ ExitCode = $proc.ExitCode; Output = $out; Error = $err }
}

# Ejecuta un instalador (exe/msi) y espera. Devuelve el código de salida.
function Invoke-ArkanoInstaller {
    param([Parameter(Mandatory = $true)][string]$Path, [string]$Arguments = '', [ValidateSet('exe', 'msi')][string]$Type = 'exe')
    if ($script:Context.DryRun) {
        Write-Arkano "[SIMULACIÓN] Se ejecutaría el instalador: $Path $Arguments" -Type Muted
        return 0
    }
    if ($Type -eq 'msi') {
        $msiArgs = '/i "{0}" {1}' -f $Path, $Arguments
        $proc = Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\msiexec.exe') -ArgumentList $msiArgs -Wait -PassThru
    } elseif ($Arguments) {
        $proc = Start-Process -FilePath $Path -ArgumentList $Arguments -Wait -PassThru
    } else {
        $proc = Start-Process -FilePath $Path -Wait -PassThru
    }
    Write-ArkanoLog ("Instalador {0} terminó con código {1}" -f $Path, $proc.ExitCode)
    return $proc.ExitCode
}

function Get-ArkanoSystemTool {
    # Evita la redirección WOW64 cuando PowerShell corre en 32 bits sobre un Windows de 64 bits.
    param([Parameter(Mandatory = $true)][string]$Name)
    $sysnative = Join-Path $env:SystemRoot "Sysnative\$Name"
    if ([Environment]::Is64BitOperatingSystem -and -not [Environment]::Is64BitProcess -and (Test-Path -LiteralPath $sysnative)) {
        return $sysnative
    }
    return Join-Path $env:SystemRoot "System32\$Name"
}

function Restart-ArkanoExplorer {
    if ($script:Context.DryRun) { Write-Arkano '[SIMULACIÓN] Se reiniciaría el Explorador de Windows.' -Type Muted; return }
    Write-Arkano 'Reiniciando el Explorador de Windows para aplicar los cambios...' -Type Step
    Get-Process -Name explorer -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 2
    if (-not (Get-Process -Name explorer -ErrorAction SilentlyContinue)) { Start-Process explorer.exe }
}

# Abre una URL en el navegador predeterminado.
function Open-ArkanoUrl {
    param([Parameter(Mandatory = $true)][string]$Url)
    Write-ArkanoLog "Abriendo URL: $Url"
    if ($script:Context.DryRun) { Write-Arkano "[SIMULACIÓN] Se abriría: $Url" -Type Muted; return }
    Start-Process $Url
}

# ---------------------------------------------------------------------------
# Registro de Windows (valores sueltos)
# ---------------------------------------------------------------------------
function ConvertTo-ArkanoInt32 {
    # Convierte un valor 0..0xFFFFFFFF al Int32 que espera el Registro (DWORD).
    param([Parameter(Mandatory = $true)][uint32]$Value)
    return [BitConverter]::ToInt32([BitConverter]::GetBytes($Value), 0)
}

function Set-ArkanoRegValue {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Name,
        [Parameter(Mandatory = $true)]$Value,
        [ValidateSet('DWord', 'QWord', 'String', 'ExpandString', 'Binary', 'MultiString')][string]$Type = 'DWord'
    )
    if ($script:Context.DryRun) {
        Write-Arkano ("[SIMULACIÓN] {0} -> {1} = {2} ({3})" -f $Path, $Name, ($Value -join ','), $Type) -Type Muted
        return
    }
    if (-not (Test-Path -LiteralPath $Path)) { New-Item -Path $Path -Force | Out-Null }
    if ($Type -eq 'DWord' -and $Value -is [uint32]) { $Value = ConvertTo-ArkanoInt32 $Value }
    if ($Type -eq 'DWord' -and $Value -is [long] -and $Value -gt [int]::MaxValue) { $Value = ConvertTo-ArkanoInt32 ([uint32]$Value) }
    New-ItemProperty -LiteralPath $Path -Name $Name -Value $Value -PropertyType $Type -Force | Out-Null
    Write-ArkanoLog ("Registro: {0}\{1} = {2}" -f $Path, $Name, ($Value -join ','))
}

# ---------------------------------------------------------------------------
# Datos (catálogos JSON compartidos con la futura GUI)
# ---------------------------------------------------------------------------
function Get-ArkanoData {
    param([Parameter(Mandatory = $true)][string]$Name)
    $path = Join-Path $script:Context.DataDir "$Name.json"
    if (-not (Test-Path -LiteralPath $path)) { throw "No se encontró el catálogo de datos: $path" }
    $json = [IO.File]::ReadAllText($path, [Text.Encoding]::UTF8)
    return ($json | ConvertFrom-Json)
}

function Get-ArkanoProperty {
    # Lectura segura de propiedades opcionales de objetos JSON.
    param($Object, [string]$Name)
    if ($null -eq $Object) { return $null }
    $p = $Object.PSObject.Properties[$Name]
    if ($p) { return $p.Value }
    return $null
}

function Expand-ArkanoPath {
    param([string]$Path)
    if (-not $Path) { return $Path }
    # %ProgramW6432% no existe en Windows de 32 bits: usar %ProgramFiles% en su lugar.
    if (-not $env:ProgramW6432) { $Path = $Path -replace '(?i)%ProgramW6432%', '%ProgramFiles%' }
    return [Environment]::ExpandEnvironmentVariables($Path)
}

Export-ModuleMember -Function *-Arkano*, ConvertTo-ArkanoInt32
