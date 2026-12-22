#Requires -Version 3.0
<#
    ARKANO Assistance Bot for ArkanoidOS, v1.0
    Módulo: Arkano.Toolbox (Caja de Herramientas de ArkanoidOS)
#>

# Procesos que nunca se deben terminar (el sistema se cuelga o reinicia).
$script:ProtectedProcesses = @('system', 'idle', 'smss', 'csrss', 'wininit', 'winlogon', 'services', 'lsass', 'lsaiso',
    'svchost', 'dwm', 'fontdrvhost', 'memory compression', 'registry', 'secure system', 'audiodg', 'msmpeng', 'sihost')

# --- Disco y archivos del sistema ---------------------------------------------------
function Get-ArkanoVolumes {
    $vols = Get-ArkanoCimInstance -ClassName Win32_LogicalDisk -Filter 'DriveType=2 OR DriveType=3'
    return @($vols | ForEach-Object {
        $type = 'Local'; if ($_.DriveType -eq 2) { $type = 'Extraíble' }
        [pscustomobject]@{
            Letter     = $_.DeviceID
            Label      = $_.VolumeName
            FileSystem = $_.FileSystem
            Type       = $type
            SizeGB     = [Math]::Round(([double]$_.Size) / 1GB, 1)
            FreeGB     = [Math]::Round(([double]$_.FreeSpace) / 1GB, 1)
            IsSystem   = ($_.DeviceID -ieq $env:SystemDrive)
        }
    } | Sort-Object Letter)
}

function Invoke-ArkanoChkdsk {
    param([Parameter(Mandatory = $true)][string]$Drive, [ValidateSet('ReadOnly', 'Online', 'Fix')][string]$Mode = 'ReadOnly')
    $Drive = $Drive.TrimEnd('\').ToUpperInvariant(); if ($Drive -notmatch '^[A-Z]:$') { $Drive = $Drive.Substring(0, 1) + ':' }
    $chkdsk = Get-ArkanoSystemTool 'chkdsk.exe'
    switch ($Mode) {
        'ReadOnly' { $code = Invoke-ArkanoConsoleTool -FilePath $chkdsk -Arguments @($Drive) }
        'Online' {
            $reason = Test-ArkanoRequirement -MinBuild 9200
            if ($reason) { return New-ArkanoResult -Success $false -Message "El análisis en línea (/scan) requiere ArkanoidOS 8 o superior. $reason" }
            $code = Invoke-ArkanoConsoleTool -FilePath $chkdsk -Arguments @($Drive, '/scan')
        }
        'Fix' {
            if ($Drive -ieq $env:SystemDrive) {
                # En la unidad del sistema CHKDSK pregunta si programar el análisis al reiniciar: responder "S"/"Y".
                if ((Get-ArkanoContext).DryRun) { Write-Arkano "[SIMULACIÓN] chkdsk $Drive /f /r programado al reiniciar" -Type Muted; $code = 0 }
                else {
                    $answer = 'S'; if ([Globalization.CultureInfo]::CurrentUICulture.TwoLetterISOLanguageName -ne 'es') { $answer = 'Y' }
                    $null = cmd.exe /c "echo $answer| `"$chkdsk`" $Drive /f /r"
                    $code = $LASTEXITCODE
                }
                return New-ArkanoResult -Success $true -RebootRequired $true -Message "CHKDSK reparará $Drive en el próximo reinicio (puede tardar bastante; no apagues el equipo)."
            }
            $code = Invoke-ArkanoConsoleTool -FilePath $chkdsk -Arguments @($Drive, '/f', '/x')
        }
    }
    if ($code -eq 0) { return New-ArkanoResult -Success $true -Message "CHKDSK terminó: no se encontraron problemas en $Drive." }
    if ($code -eq 1) { return New-ArkanoResult -Success $true -Message "CHKDSK encontró y corrigió errores en $Drive." }
    return New-ArkanoResult -Success $false -Message "CHKDSK terminó con el código $code. Prueba con el modo de reparación al reiniciar."
}

function Invoke-ArkanoSfc {
    $code = Invoke-ArkanoConsoleTool -FilePath (Get-ArkanoSystemTool 'sfc.exe') -Arguments @('/scannow')
    if ($code -eq 0) { return New-ArkanoResult -Success $true -Message 'SFC terminó. Revisa el resumen del análisis en la salida de la herramienta.' }
    return New-ArkanoResult -Success $false -Message "SFC terminó con el código $code. Si encontró archivos que no pudo reparar, ejecuta DISM /RestoreHealth y luego SFC otra vez."
}

function Invoke-ArkanoDism {
    param([ValidateSet('ScanHealth', 'RestoreHealth')][string]$Operation = 'ScanHealth')
    $reason = Test-ArkanoRequirement -MinBuild 9200
    if ($reason) { return New-ArkanoResult -Success $false -Message "DISM /$Operation requiere ArkanoidOS 8 o superior (en Windows 7 usa la Herramienta de preparación para la actualización del sistema). $reason" }
    $code = Invoke-ArkanoConsoleTool -FilePath (Get-ArkanoSystemTool 'dism.exe') -Arguments @('/Online', '/Cleanup-Image', "/$Operation")
    if ($code -eq 0) { return New-ArkanoResult -Success $true -Message "DISM /$Operation terminó correctamente." }
    return New-ArkanoResult -Success $false -Message "DISM /$Operation terminó con el código $code. Verifica tu conexión a Internet (RestoreHealth descarga archivos de Windows Update)."
}

function Start-ArkanoDiskpart {
    if ((Get-ArkanoContext).HostMode -eq 'Gui') {
        $code = Invoke-ArkanoConsoleTool -FilePath (Get-ArkanoSystemTool 'diskpart.exe') -Interactive
        return New-ArkanoResult -Success ($code -eq 0) -Message 'Abrí DISKPART en una ventana aparte. Escribe "help" para ver los comandos y "exit" para cerrarlo.'
    }
    Write-Arkano 'Abriendo DISKPART. Escribe "help" para ver los comandos y "exit" para volver al bot.' -Type Warning
    [void](Invoke-ArkanoConsoleTool -FilePath (Get-ArkanoSystemTool 'diskpart.exe'))
    return New-ArkanoResult -Success $true -Message 'Sesión de DISKPART finalizada.'
}

function Start-ArkanoCleanmgr {
    param([string]$Drive = $env:SystemDrive)
    $exe = Get-ArkanoSystemTool 'cleanmgr.exe'
    if (-not (Test-Path -LiteralPath $exe)) { return New-ArkanoResult -Success $false -Message 'El Liberador de espacio en disco (cleanmgr) no está disponible en este sistema.' }
    if ((Get-ArkanoContext).DryRun) { Write-Arkano "[SIMULACIÓN] cleanmgr /d $Drive" -Type Muted }
    else { Start-Process -FilePath $exe -ArgumentList "/d $($Drive.Substring(0,1))" -Wait }
    return New-ArkanoResult -Success $true -Message 'Liberador de espacio en disco cerrado.'
}

# --- Office: activación con OSPP.VBS (clave de licencia legal del usuario) ---------------
# Flujo oficial con los scripts locales de Office, sin activadores de terceros:
#   cscript ospp.vbs /unpkey:XXXXX       (opcional: quitar claves anteriores)
#   cscript ospp.vbs /inpkey:XXXXX-...   (registrar la clave del usuario)
#   cscript ospp.vbs /sethst:servidor    (MÓDULO OPCIONAL, desactivado por defecto: servidor KMS
#   cscript ospp.vbs /setprt:1688         de la organización para licencias por volumen)
#   cscript ospp.vbs /act                (activar)
function Get-ArkanoOfficeOspp {
    $roots = @($env:ProgramFiles, ${env:ProgramFiles(x86)}, $env:ProgramW6432) | Where-Object { $_ } | Select-Object -Unique
    foreach ($r in $roots) {
        foreach ($v in @('Office16', 'Office15', 'Office14')) {
            foreach ($sub in @($v, "root\$v")) {
                $p = Join-Path $r "Microsoft Office\$sub\OSPP.VBS"
                if (Test-Path -LiteralPath $p) { return $p }
            }
        }
    }
    return $null
}

function Get-ArkanoOfficeInfo {
    $ospp = Get-ArkanoOfficeOspp
    $c2r = Get-ArkanoRegistryString 'HKLM:\SOFTWARE\Microsoft\Office\ClickToRun\Configuration' 'ProductReleaseIds'
    return [pscustomobject]@{ OsppPath = $ospp; ClickToRunProducts = $c2r; Installed = [bool]($ospp -or $c2r) }
}

# Ejecuta OSPP.VBS con los argumentos dados. /dstatus se ejecuta incluso en simulación (sólo lee).
function Invoke-ArkanoOspp {
    param([Parameter(Mandatory = $true)][string]$Arguments, [switch]$ReadOnly)
    $ospp = Get-ArkanoOfficeOspp
    if (-not $ospp) { throw 'No encontré la herramienta de licencias de Office (OSPP.VBS). ¿Está Office instalado?' }
    $r = Invoke-ArkanoNative -FilePath (Get-ArkanoSystemTool 'cscript.exe') -Arguments ('//nologo "{0}" {1}' -f $ospp, $Arguments) -IgnoreDryRun:$ReadOnly
    $ok = ($r.Output -match '(?i)successful|correctamente|completad') -and ($r.Output -notmatch '(?i)ERROR CODE|C[oó]digo de error')
    if ((Get-ArkanoContext).DryRun -and -not $ReadOnly) { $ok = $true }
    return [pscustomobject]@{ Success = $ok; Output = ($r.Output + $r.Error).Trim(); ExitCode = $r.ExitCode }
}

# Licencias instaladas (nombre, estado y últimos 5 caracteres de la clave).
function Get-ArkanoOfficeLicenses {
    $r = Invoke-ArkanoOspp -Arguments '/dstatus' -ReadOnly
    $blocks = $r.Output -split '-{20,}'
    $list = foreach ($b in $blocks) {
        $last5 = [regex]::Match($b, '(?im)^\s*(?:Last 5 characters of installed product key|[ÚU]ltimos 5 caracteres[^:]*):\s*([A-Z0-9]{5})')
        if (-not $last5.Success) { continue }
        $name = [regex]::Match($b, '(?im)^\s*(?:LICENSE NAME|NOMBRE DE LA LICENCIA):\s*(.+)$')
        $status = [regex]::Match($b, '(?im)^\s*(?:LICENSE STATUS|ESTADO DE LA LICENCIA):\s*(.+)$')
        [pscustomobject]@{
            Name   = $(if ($name.Success) { $name.Groups[1].Value.Trim() } else { '(desconocida)' })
            Status = $(if ($status.Success) { $status.Groups[1].Value.Trim() } else { '(desconocido)' })
            Last5  = $last5.Groups[1].Value
        }
    }
    return @($list)
}

function Get-ArkanoOfficeLicenseStatus {
    try { $r = Invoke-ArkanoOspp -Arguments '/dstatus' -ReadOnly }
    catch { return New-ArkanoResult -Success $false -Message $_.Exception.Message }
    Write-Host $r.Output
    return New-ArkanoResult -Success $true -Message 'Arriba tienes el estado de las licencias de Office instaladas.'
}

function Remove-ArkanoOfficeKey {
    param([Parameter(Mandatory = $true)][string]$Last5)
    if ($Last5 -notmatch '^[A-Za-z0-9]{5}$') { return New-ArkanoResult -Success $false -Message 'Debes indicar los 5 últimos caracteres de la clave.' }
    try { $r = Invoke-ArkanoOspp -Arguments ('/unpkey:{0}' -f $Last5.ToUpperInvariant()) }
    catch { return New-ArkanoResult -Success $false -Message $_.Exception.Message }
    if ($r.Success) { return New-ArkanoResult -Success $true -Message "Clave terminada en $Last5 desinstalada." }
    return New-ArkanoResult -Success $false -Message "No pude desinstalar la clave $Last5. $($r.Output)"
}

function Install-ArkanoOfficeKey {
    param([Parameter(Mandatory = $true)][string]$ProductKey)
    $ProductKey = $ProductKey.Trim().ToUpperInvariant()
    if ($ProductKey -notmatch '^[A-Z0-9]{5}(-[A-Z0-9]{5}){4}$') { return New-ArkanoResult -Success $false -Message 'La clave no tiene el formato XXXXX-XXXXX-XXXXX-XXXXX-XXXXX.' }
    try { $r = Invoke-ArkanoOspp -Arguments ('/inpkey:{0}' -f $ProductKey) }
    catch { return New-ArkanoResult -Success $false -Message $_.Exception.Message }
    if ($r.Success) { return New-ArkanoResult -Success $true -Message 'Clave de producto registrada en Office.' }
    return New-ArkanoResult -Success $false -Message "Office rechazó la clave de producto. $($r.Output)"
}

# MÓDULO OPCIONAL: servidor KMS de la organización (sólo para licencias por volumen).
function Set-ArkanoOfficeKmsHost {
    param([Parameter(Mandatory = $true)][string]$KmsHost, [ValidateRange(1, 65535)][int]$Port = 1688)
    $KmsHost = $KmsHost.Trim()
    if ($KmsHost -notmatch '^[A-Za-z0-9][A-Za-z0-9\.\-]*$') { return New-ArkanoResult -Success $false -Message 'El nombre del servidor KMS no es válido (usa un nombre DNS o una IP).' }
    try {
        $r1 = Invoke-ArkanoOspp -Arguments ('/sethst:{0}' -f $KmsHost)
        $r2 = Invoke-ArkanoOspp -Arguments ('/setprt:{0}' -f $Port)
    } catch { return New-ArkanoResult -Success $false -Message $_.Exception.Message }
    if ($r1.Success -and $r2.Success) { return New-ArkanoResult -Success $true -Message "Servidor KMS configurado: ${KmsHost}:$Port." }
    return New-ArkanoResult -Success $false -Message "No pude configurar el servidor KMS. $($r1.Output) $($r2.Output)"
}

function Remove-ArkanoOfficeKmsHost {
    try { $r = Invoke-ArkanoOspp -Arguments '/remhst' }
    catch { return New-ArkanoResult -Success $false -Message $_.Exception.Message }
    return New-ArkanoResult -Success $r.Success -Message $(if ($r.Success) { 'Servidor KMS eliminado: Office volverá a buscarlo por DNS.' } else { "No pude quitar el servidor KMS. $($r.Output)" })
}

function Start-ArkanoOfficeActivation {
    try { $r = Invoke-ArkanoOspp -Arguments '/act' }
    catch { return New-ArkanoResult -Success $false -Message $_.Exception.Message }
    Write-Host $r.Output
    if ($r.Success) { return New-ArkanoResult -Success $true -Message '¡Office se activó correctamente!' }
    return New-ArkanoResult -Success $false -Message 'La activación no se completó. Revisa el mensaje de arriba (conexión a Internet, clave ya usada en otro equipo o servidor KMS no disponible).'
}

<#
    Proceso completo de activación (no interactivo):
    1) /unpkey de las claves indicadas  2) /inpkey  3) [opcional] /sethst + /setprt  4) /act
#>
function Invoke-ArkanoOfficeActivation {
    param(
        [Parameter(Mandatory = $true)][string]$ProductKey,
        [string[]]$RemoveKeys = @(),
        [string]$KmsHost,
        [int]$KmsPort = 1688
    )
    if (-not (Get-ArkanoOfficeOspp)) { return New-ArkanoResult -Success $false -Message 'No encontré la herramienta de licencias de Office (OSPP.VBS).' }
    $step = 0
    $total = 2 + [int]($RemoveKeys.Count -gt 0) + [int][bool]$KmsHost
    foreach ($k in $RemoveKeys) {
        if (-not $k) { continue }
        Write-Arkano ("Paso {0} de {1}: desinstalando la clave terminada en {2} (/unpkey)..." -f ($step + 1), $total, $k) -Type Step
        Write-ArkanoResult (Remove-ArkanoOfficeKey -Last5 $k)
    }
    if ($RemoveKeys.Count -gt 0) { $step++ }

    $step++
    Write-Arkano ("Paso {0} de {1}: registrando tu clave de producto (/inpkey)..." -f $step, $total) -Type Step
    $r = Install-ArkanoOfficeKey -ProductKey $ProductKey
    Write-ArkanoResult $r
    if (-not $r.Success) { return $r }

    if ($KmsHost) {
        $step++
        Write-Arkano ("Paso {0} de {1}: configurando el servidor KMS de tu organización (/sethst, /setprt)..." -f $step, $total) -Type Step
        $r = Set-ArkanoOfficeKmsHost -KmsHost $KmsHost -Port $KmsPort
        Write-ArkanoResult $r
        if (-not $r.Success) { return $r }
    }

    $step++
    Write-Arkano ("Paso {0} de {1}: activando Office (/act)..." -f $step, $total) -Type Step
    return Start-ArkanoOfficeActivation
}

# --- Red --------------------------------------------------------------------------------
function Show-ArkanoIpConfig {
    param([switch]$All)
    $a = @(); if ($All) { $a = @('/all') }
    [void](Invoke-ArkanoConsoleTool -FilePath (Get-ArkanoSystemTool 'ipconfig.exe') -Arguments $a)
    return New-ArkanoResult -Success $true -Message 'Busca la línea "Dirección IPv4" de tu adaptador activo: esa es tu IP local.'
}

function Get-ArkanoPublicIp {
    try {
        $ip = (Get-ArkanoWebContent -Url 'https://api.ipify.org').Trim()
        return New-ArkanoResult -Success $true -Message "Tu IP pública es: $ip" -Data $ip
    } catch { return New-ArkanoResult -Success $false -Message 'No pude consultar la IP pública (¿sin conexión a Internet?).' }
}

function Clear-ArkanoDnsCache {
    $code = Invoke-ArkanoConsoleTool -FilePath (Get-ArkanoSystemTool 'ipconfig.exe') -Arguments @('/flushdns')
    return New-ArkanoResult -Success ($code -eq 0) -Message 'Caché del DNS limpiada.'
}

function Test-ArkanoPing {
    param([string]$HostName = 'google.com', [int]$Count = 8)
    $ping = Get-ArkanoSystemTool 'ping.exe'
    if ((Get-ArkanoContext).DryRun) { Write-Arkano "[SIMULACIÓN] ping $HostName -n $Count" -Type Muted; return New-ArkanoResult -Success $true -Message 'Simulación de ping.' }
    $output = & $ping $HostName -n $Count
    $output | ForEach-Object { Write-Host $_ }
    $times = @($output | ForEach-Object { if ($_ -match '(?:tiempo|time)[=<](\d+)\s*ms') { [int]$Matches[1] } })
    if ($times.Count -eq 0) { return New-ArkanoResult -Success $false -Message "No hubo respuesta de $HostName. Revisa tu conexión a Internet." }
    $avg = [Math]::Round(($times | Measure-Object -Average).Average, 1)
    $lost = $Count - $times.Count
    $verdict = 'excelente: tu red es estable y rápida.'
    if ($avg -gt 100) { $verdict = 'alta: notarás retraso en juegos y videollamadas. Cierra apps que usen la red o acércate al router.' }
    elseif ($avg -gt 50) { $verdict = 'aceptable para navegar, algo alta para juegos competitivos.' }
    elseif ($avg -gt 20) { $verdict = 'buena.' }
    $msg = "Latencia media: $avg ms ($lost paquetes perdidos de $Count). Tu latencia es $verdict"
    return New-ArkanoResult -Success ($lost -lt $Count) -Message $msg -Data $avg
}

# --- Formatear unidades ---------------------------------------------------------------
function Format-ArkanoDrive {
    param(
        [Parameter(Mandatory = $true)][string]$Drive,
        [ValidateSet('NTFS', 'exFAT', 'FAT32')][string]$FileSystem = 'NTFS',
        [string]$Label = '',
        [bool]$Quick = $true
    )
    $Drive = $Drive.Substring(0, 1).ToUpperInvariant() + ':'
    $vol = Get-ArkanoVolumes | Where-Object { $_.Letter -ieq $Drive }
    if (-not $vol) { return New-ArkanoResult -Success $false -Message "La unidad $Drive no existe." }
    if ($vol.IsSystem) { return New-ArkanoResult -Success $false -Message "¡No puedo formatear ${Drive}: es la unidad donde está instalado ArkanoidOS!" }
    if ($FileSystem -eq 'FAT32' -and $vol.SizeGB -gt 32) { return New-ArkanoResult -Success $false -Message 'Windows no permite formatear en FAT32 unidades de más de 32 GB. Usa exFAT o NTFS.' }
    $Label = ($Label -replace '[^\w \-]', '')
    if ($Label.Length -gt 11 -and $FileSystem -ne 'NTFS') { $Label = $Label.Substring(0, 11) }
    $fmtArgs = @($Drive, "/FS:$FileSystem", "/V:$Label", '/Y')
    if ($Quick) { $fmtArgs += '/Q' }
    $code = Invoke-ArkanoConsoleTool -FilePath (Get-ArkanoSystemTool 'format.com') -Arguments $fmtArgs
    if ($code -eq 0) { return New-ArkanoResult -Success $true -Message "La unidad $Drive se formateó correctamente en $FileSystem." }
    return New-ArkanoResult -Success $false -Message "El formateo de $Drive terminó con el código $code (¿hay archivos abiertos en la unidad?)."
}

# --- Procesos -----------------------------------------------------------------------------
function Get-ArkanoProcessList {
    param([ValidateSet('Memory', 'CPU', 'Name')][string]$SortBy = 'Memory')
    $procs = Get-Process | ForEach-Object {
        $cpu = $null; try { $cpu = [Math]::Round($_.CPU, 1) } catch { }
        [pscustomobject]@{ PID = $_.Id; Nombre = $_.ProcessName; 'Memoria (MB)' = [Math]::Round($_.WorkingSet64 / 1MB, 1); 'CPU (s)' = $cpu; Ventana = $_.MainWindowTitle }
    }
    switch ($SortBy) {
        'Memory' { return @($procs | Sort-Object 'Memoria (MB)' -Descending) }
        'CPU'    { return @($procs | Sort-Object 'CPU (s)' -Descending) }
        default  { return @($procs | Sort-Object Nombre) }
    }
}

function Stop-ArkanoProcess {
    param([Parameter(Mandatory = $true)][string]$Target, [bool]$Tree = $false)
    $isPid = $Target -match '^\d+$'
    if ($isPid) { $procs = @(Get-Process -Id ([int]$Target) -ErrorAction SilentlyContinue) }
    else { $procs = @(Get-Process -Name ($Target -replace '\.exe$', '') -ErrorAction SilentlyContinue) }
    if ($procs.Count -eq 0) { return New-ArkanoResult -Success $false -Message "No encontré ningún proceso '$Target'." }
    foreach ($p in $procs) {
        if ($script:ProtectedProcesses -contains $p.ProcessName.ToLowerInvariant() -or $p.Id -le 4 -or $p.Id -eq $PID) {
            return New-ArkanoResult -Success $false -Message "'$($p.ProcessName)' es un proceso crítico del sistema (o el propio bot); terminarlo bloquearía o reiniciaría el equipo. Operación cancelada."
        }
    }
    $tkArgs = '/F'
    if ($Tree) { $tkArgs += ' /T' }
    if ($isPid) { $tkArgs += " /PID $Target" } else { $tkArgs += (' /IM "{0}.exe"' -f ($Target -replace '\.exe$', '')) }
    $r = Invoke-ArkanoNative -FilePath (Get-ArkanoSystemTool 'taskkill.exe') -Arguments $tkArgs
    if ($r.ExitCode -eq 0) {
        $what = 'Proceso terminado'; if ($Tree) { $what = 'Árbol de procesos terminado' }
        return New-ArkanoResult -Success $true -Message "$what ($Target)."
    }
    return New-ArkanoResult -Success $false -Message ("No pude terminar '{0}': {1}" -f $Target, ($r.Error + $r.Output).Trim())
}

# --- WinSAT ------------------------------------------------------------------------------
function Invoke-ArkanoWinSAT {
    $exe = Get-ArkanoSystemTool 'winsat.exe'
    if (-not (Test-Path -LiteralPath $exe)) { return New-ArkanoResult -Success $false -Message 'WinSAT no está disponible en este sistema.' }
    Write-Arkano 'El benchmark tarda unos minutos. No uses el equipo mientras tanto para obtener resultados fiables.' -Type Warning
    $code = Invoke-ArkanoConsoleTool -FilePath $exe -Arguments @('formal')
    $s = Get-ArkanoCimInstance -ClassName Win32_WinSAT
    if ($s) {
        $data = [pscustomobject]@{
            'Procesador'           = $s.CPUScore
            'Memoria (RAM)'        = $s.MemoryScore
            'Gráficos'             = $s.GraphicsScore
            'Gráficos de juegos'   = $s.D3DScore
            'Disco principal'      = $s.DiskScore
            'Puntuación base'      = $s.WinSPRLevel
        }
        $data | Format-List | Out-Host
        return New-ArkanoResult -Success ($code -eq 0) -Message "Benchmark completado. Puntuación base de tu equipo: $($s.WinSPRLevel) (máximo 9.9)." -Data $data
    }
    return New-ArkanoResult -Success ($code -eq 0) -Message "WinSAT terminó con el código $code."
}

# --- Controladores -------------------------------------------------------------------------
function Start-ArkanoDriversCloud {
    Open-ArkanoUrl 'https://www.driverscloud.com/es'
    return New-ArkanoResult -Success $true -Message 'Abrí DriversCloud en tu navegador. Usa "Detectar mis controladores" e instala su asistente si te lo pide.'
}

function Start-ArkanoIntelDsa {
    $ctx = Get-ArkanoContext
    if ($ctx.SystemInfo.Build -lt 10240) {
        Open-ArkanoUrl 'https://www.intel.com/content/www/us/en/support/detect.html'
        return New-ArkanoResult -Success $true -Message 'Intel DSA requiere Windows 10/11; abrí la página de detección de Intel en tu navegador.'
    }
    if ($ctx.SystemInfo.WingetPath) {
        Write-Arkano 'Instalando Intel Driver & Support Assistant con winget...' -Type Step
        $code = Invoke-ArkanoConsoleTool -FilePath $ctx.SystemInfo.WingetPath -Arguments @('install', '--id', 'Intel.IntelDriverAndSupportAssistant', '--exact', '--silent', '--accept-source-agreements', '--accept-package-agreements')
        if ($code -eq 0 -or $code -eq -1978335189 -or $code -eq -1978335135) {
            Open-ArkanoUrl 'https://www.intel.com/content/www/us/en/support/intel-driver-support-assistant.html'
            return New-ArkanoResult -Success $true -Message 'Intel DSA está instalado. Se abrirá en tu navegador para buscar controladores actualizados.'
        }
    }
    try {
        $path = Invoke-ArkanoDownload -Url 'https://dsadata.intel.com/installer' -FileName 'Intel-Driver-and-Support-Assistant-Installer.exe'
        $code = Invoke-ArkanoInstaller -Path $path -Arguments '/quiet /norestart'
        if ($code -eq 0 -or $code -eq 3010) { return New-ArkanoResult -Success $true -Message 'Intel DSA instalado. Ábrelo desde el menú Inicio para actualizar tus controladores Intel.' }
    } catch { Write-ArkanoLog "Descarga de Intel DSA falló: $($_.Exception.Message)" 'WARN' }
    Open-ArkanoUrl 'https://www.intel.com/content/www/us/en/support/detect.html'
    return New-ArkanoResult -Success $false -Message 'No pude instalar Intel DSA automáticamente; abrí la página oficial para descargarlo.'
}

# --- Archivos temporales ------------------------------------------------------------------------
function Clear-ArkanoTempFiles {
    param([switch]$IncludeWindowsUpdateCache)
    $targets = @($env:TEMP, (Join-Path $env:SystemRoot 'Temp'))
    if ($IncludeWindowsUpdateCache) { $targets += (Join-Path $env:SystemRoot 'SoftwareDistribution\Download') }
    $targets = $targets | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -Unique
    $freed = [int64]0; $skipped = 0
    if ($IncludeWindowsUpdateCache -and -not (Get-ArkanoContext).DryRun) { Stop-Service -Name wuauserv -Force -ErrorAction SilentlyContinue }
    foreach ($dir in $targets) {
        Write-Arkano "Limpiando $dir..." -Type Step
        foreach ($item in (Get-ChildItem -LiteralPath $dir -Force -ErrorAction SilentlyContinue)) {
            if ($item.FullName -like (Join-Path $env:TEMP 'ARKANO*')) { continue }   # Archivos del propio bot
            $size = [int64]0
            if ($item.PSIsContainer) { $size = [int64](Get-ChildItem -LiteralPath $item.FullName -Recurse -Force -File -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum }
            else { $size = $item.Length }
            if ((Get-ArkanoContext).DryRun) { $freed += $size; continue }
            try { Remove-Item -LiteralPath $item.FullName -Recurse -Force -ErrorAction Stop; $freed += $size }
            catch { $skipped++ }
        }
    }
    if ($IncludeWindowsUpdateCache -and -not (Get-ArkanoContext).DryRun) { Start-Service -Name wuauserv -ErrorAction SilentlyContinue }
    $msg = 'Se liberaron {0:N1} MB. {1} elementos se omitieron porque están en uso.' -f ($freed / 1MB), $skipped
    return New-ArkanoResult -Success $true -Message $msg -Data $freed
}

Export-ModuleMember -Function Get-ArkanoVolumes, Invoke-ArkanoChkdsk, Invoke-ArkanoSfc, Invoke-ArkanoDism, Start-ArkanoDiskpart, `
    Start-ArkanoCleanmgr, Get-ArkanoOfficeInfo, Get-ArkanoOfficeLicenseStatus, Invoke-ArkanoOfficeActivation, `
    Get-ArkanoOfficeLicenses, Remove-ArkanoOfficeKey, Install-ArkanoOfficeKey, Set-ArkanoOfficeKmsHost, `
    Remove-ArkanoOfficeKmsHost, Start-ArkanoOfficeActivation, `
    Show-ArkanoIpConfig, Get-ArkanoPublicIp, Clear-ArkanoDnsCache, Test-ArkanoPing, Format-ArkanoDrive, `
    Get-ArkanoProcessList, Stop-ArkanoProcess, Invoke-ArkanoWinSAT, Start-ArkanoDriversCloud, Start-ArkanoIntelDsa, `
    Clear-ArkanoTempFiles
