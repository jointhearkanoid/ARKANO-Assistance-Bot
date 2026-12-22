#Requires -Version 3.0
<#
    ARKANO Assistance Bot for ArkanoidOS, v1.0
    Módulo: Arkano.Optimization
    Ajustes de optimización definidos en src\data\tweaks.json y aplicados mediante
    archivos .reg (con copia de seguridad automática), más acciones complementarias
    (detener servicios, desactivar tareas programadas, plan de energía, etc.).
#>

$script:TweakCatalog = $null

function Get-ArkanoTweakCatalog {
    if (-not $script:TweakCatalog) { $script:TweakCatalog = @((Get-ArkanoData -Name 'tweaks').items | Where-Object { Test-ArkanoTargetIncludes ([int](Get-ArkanoProperty $_ 'minBuild')) }) }
    return $script:TweakCatalog
}

function Get-ArkanoTweak {
    param([Parameter(Mandatory = $true)][string]$Id)
    $t = Get-ArkanoTweakCatalog | Where-Object { $_.id -ieq $Id } | Select-Object -First 1
    if (-not $t) { throw "No existe el ajuste '$Id' o no está disponible en esta versión de Windows." }
    return $t
}

function Test-ArkanoTweakCompatibility {
    param([Parameter(Mandatory = $true)]$Tweak)
    return Test-ArkanoRequirement -MinBuild ([int](Get-ArkanoProperty $Tweak 'minBuild'))
}

# ---------------------------------------------------------------------------
# Comprobaciones previas
# ---------------------------------------------------------------------------
# Estado de Microsoft Defender. Devuelve $null si el módulo Defender no existe (Windows 7 o AV de terceros).
function Get-ArkanoDefenderStatus {
    if (-not (Get-Command Get-MpComputerStatus -ErrorAction SilentlyContinue)) { return $null }
    try {
        $s = Get-MpComputerStatus -ErrorAction Stop
        $tamper = $false
        if ($s.PSObject.Properties['IsTamperProtected']) { $tamper = [bool]$s.IsTamperProtected }
        return [pscustomobject]@{
            RealTimeProtection = [bool]$s.RealTimeProtectionEnabled
            TamperProtection   = $tamper
            AntivirusEnabled   = [bool]$s.AntivirusEnabled
        }
    } catch { return $null }
}

# ---------------------------------------------------------------------------
# Acciones complementarias
# ---------------------------------------------------------------------------
function Stop-ArkanoServices {
    param([string[]]$Services)
    foreach ($name in $Services) {
        $svc = Get-Service -Name $name -ErrorAction SilentlyContinue
        if (-not $svc) { continue }
        if ((Get-ArkanoContext).DryRun) { Write-Arkano "[SIMULACIÓN] Se detendría el servicio $name." -Type Muted; continue }
        if ($svc.Status -ne 'Stopped') {
            try { Stop-Service -Name $name -Force -ErrorAction Stop; Write-ArkanoLog "Servicio detenido: $name" 'OK' }
            catch { Write-ArkanoLog "No se pudo detener el servicio ${name}: $($_.Exception.Message)" 'WARN' }
        }
    }
}

function Disable-ArkanoScheduledTasks {
    param([string[]]$Tasks, [string]$BackupFolder)
    $schtasks = Get-ArkanoSystemTool 'schtasks.exe'
    $disabled = New-Object System.Collections.Generic.List[string]
    foreach ($task in $Tasks) {
        $q = Invoke-ArkanoNative -FilePath $schtasks -Arguments ('/Query /TN "{0}"' -f $task) -IgnoreDryRun
        if ($q.ExitCode -ne 0) { continue }   # La tarea no existe en esta versión de Windows
        $r = Invoke-ArkanoNative -FilePath $schtasks -Arguments ('/Change /TN "{0}" /Disable' -f $task)
        if ($r.ExitCode -eq 0) { $disabled.Add($task) }
    }
    if ($BackupFolder -and $disabled.Count -gt 0 -and -not (Get-ArkanoContext).DryRun) {
        Add-Content -LiteralPath (Join-Path $BackupFolder 'tasks_disabled.txt') -Value $disabled -Encoding UTF8
    }
    return $disabled.Count
}

function Set-ArkanoHighPerformancePowerPlan {
    param([string]$BackupFolder)
    if ((Get-ArkanoContext).DryRun) { Write-Arkano '[SIMULACIÓN] Se activaría el plan de energía de máximo rendimiento.' -Type Muted; return }
    $powercfg = Get-ArkanoSystemTool 'powercfg.exe'
    $current = Invoke-ArkanoNative -FilePath $powercfg -Arguments '/getactivescheme' -IgnoreDryRun
    $m = [regex]::Match($current.Output, '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}')
    if ($m.Success -and $BackupFolder -and -not (Get-ArkanoContext).DryRun) {
        [IO.File]::WriteAllText((Join-Path $BackupFolder 'power_scheme.txt'), $m.Value, [Text.Encoding]::UTF8)
    }
    # 1) "Máximo rendimiento" (Ultimate Performance) en Windows 10 1803+; 2) "Alto rendimiento".
    if ((Get-ArkanoContext).SystemInfo.Build -ge 17134) {
        $list = Invoke-ArkanoNative -FilePath $powercfg -Arguments '/list' -IgnoreDryRun
        $ultimate = [regex]::Match($list.Output, '([0-9a-fA-F-]{36})\s+\((Máximo rendimiento|Ultimate Performance|Rendimiento máximo)\)')
        $guid = $null
        if ($ultimate.Success) { $guid = $ultimate.Groups[1].Value }
        else {
            $dup = Invoke-ArkanoNative -FilePath $powercfg -Arguments '-duplicatescheme e9a42b02-d5df-448d-aa00-03f14749eb61'
            $d = [regex]::Match($dup.Output, '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}')
            if ($d.Success) { $guid = $d.Value }
        }
        if ($guid) {
            $r = Invoke-ArkanoNative -FilePath $powercfg -Arguments "/setactive $guid"
            if ($r.ExitCode -eq 0) { Write-Arkano 'Plan de energía "Máximo rendimiento" activado.' -Type Success; return }
        }
    }
    $r = Invoke-ArkanoNative -FilePath $powercfg -Arguments '/setactive SCHEME_MIN'
    if ($r.ExitCode -eq 0) { Write-Arkano 'Plan de energía "Alto rendimiento" activado.' -Type Success }
    else { Write-Arkano 'No pude cambiar el plan de energía (puede que el equipo no lo permita, p. ej. con Modern Standby).' -Type Warning }
}

# ---------------------------------------------------------------------------
# Aplicar un ajuste
# ---------------------------------------------------------------------------
function Test-ArkanoStorePresent {
    # ¿Está la Microsoft Store instalada? (en ArkanoidOS Lite/Pro se elimina)
    try {
        if (Get-Command Get-AppxPackage -ErrorAction SilentlyContinue) {
            return [bool](Get-AppxPackage -Name 'Microsoft.WindowsStore' -ErrorAction Stop)
        }
    } catch { }
    return $false
}

function Get-ArkanoTweakFileList {
    # Normaliza 'files' (cadena u objeto { file, optional, label, minBuild }).
    param([Parameter(Mandatory = $true)]$Tweak)
    $list = foreach ($f in @($Tweak.files)) {
        if ($f -isnot [string] -and -not (Test-ArkanoTargetIncludes ([int](Get-ArkanoProperty $f 'minBuild')))) { continue }
        if ($f -is [string]) { [pscustomobject]@{ File = $f; Optional = $false; Label = $f } }
        else {
            $label = Get-ArkanoProperty $f 'label'; if (-not $label) { $label = $f.file }
            [pscustomobject]@{ File = $f.file; Optional = ((Get-ArkanoProperty $f 'optional') -eq $true); Label = $label }
        }
    }
    return @($list)
}

<#
    Devuelve todas las entradas de los .reg de un ajuste, numeradas, con su marca
    (flag) y si se seleccionan por defecto. La usan el selector de consola y la GUI.
    Los valores duplicados dentro de un archivo se muestran una sola vez con el
    valor que realmente queda aplicado (el último), igual que hace reg import.
#>
function Get-ArkanoTweakEntries {
    param([Parameter(Mandatory = $true)][string]$Id)
    $ctx = Get-ArkanoContext
    $tweak = Get-ArkanoTweak -Id $Id
    $regDir = Join-Path $ctx.AssetsDir 'reg_files'
    $flags = @(Get-ArkanoProperty $tweak 'flags') | Where-Object { $_ }
    $store = $null
    $index = 0
    $fileOrder = 0
    $result = New-Object System.Collections.Generic.List[object]
    foreach ($f in (Get-ArkanoTweakFileList -Tweak $tweak)) {
        $fileOrder++
        $path = Join-Path $regDir $f.File
        if (-not (Test-Path -LiteralPath $path)) { throw "No encontré el archivo de configuración '$($f.File)'." }
        $parsed = @(ConvertFrom-ArkanoRegFile -Path $path)
        # Deduplicar (último valor gana)
        $lastPos = @{}
        for ($i = 0; $i -lt $parsed.Count; $i++) {
            $e = $parsed[$i]
            if ($e.Action -ne 'DeleteKey') { $lastPos[('{0}|{1}' -f $e.Key, $e.Name).ToLowerInvariant()] = $i }
        }
        for ($i = 0; $i -lt $parsed.Count; $i++) {
            $e = $parsed[$i]
            if ($e.Action -ne 'DeleteKey' -and $lastPos[('{0}|{1}' -f $e.Key, $e.Name).ToLowerInvariant()] -ne $i) { continue }
            $flag = $null
            foreach ($fl in $flags) {
                if ($e.Key.IndexOf($fl.key, [StringComparison]::OrdinalIgnoreCase) -lt 0) { continue }
                $flName = [string](Get-ArkanoProperty $fl 'name')
                if ($e.Action -eq 'DeleteKey') { if ($flName -eq '' -or $flName -eq '*') { $flag = $fl; break } else { continue } }
                if ($flName -eq '*' -or $flName -ieq $e.Name) { $flag = $fl; break }
            }
            $selected = -not $f.Optional
            $reason = $null
            if ($flag) {
                $reason = $flag.reason
                $selected = ((Get-ArkanoProperty $flag 'defaultSelected') -eq $true) -and -not $f.Optional
                if ($selected -and (Get-ArkanoProperty $flag 'offIfStore') -eq $true) {
                    if ($null -eq $store) { $store = Test-ArkanoStorePresent }
                    if ($store) { $selected = $false; $reason += ' (Detecté la Microsoft Store en este equipo.)' }
                }
            }
            $index++
            $result.Add([pscustomobject]@{
                Index           = $index
                File            = $f.File
                FileOrder       = $fileOrder
                FileLabel       = $f.Label
                Optional        = $f.Optional
                Action          = $e.Action
                Key             = $e.Key
                RawName         = $e.RawName
                Name            = $e.Name
                Kind            = $e.Kind
                Data            = $e.Data
                Flagged         = [bool]$flag
                Reason          = $reason
                DefaultSelected = $selected
            })
        }
    }
    return $result.ToArray()
}

<#
    Aplica un ajuste del catálogo (no interactivo). Crea una copia de seguridad
    restaurable desde el menú de optimización.
    -Mode Full        : todo el contenido de los .reg (como el original), sin los extras opcionales.
    -Mode Recommended : la selección por defecto (sin las entradas marcadas como delicadas).
    -Mode Custom      : sólo las entradas indicadas en -SelectedIndex (ver Get-ArkanoTweakEntries).
#>
function Invoke-ArkanoTweak {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$Id,
        [ValidateSet('Full', 'Recommended', 'Custom')][string]$Mode = 'Full',
        [int[]]$SelectedIndex = @()
    )
    $ctx = Get-ArkanoContext
    $tweak = Get-ArkanoTweak -Id $Id
    $reason = Test-ArkanoTweakCompatibility -Tweak $tweak
    if ($reason) { return New-ArkanoResult -Success $false -Message "Este ajuste no está disponible en tu sistema. $reason" }

    try { $all = @(Get-ArkanoTweakEntries -Id $Id) }
    catch { return New-ArkanoResult -Success $false -Message $_.Exception.Message }
    switch ($Mode) {
        'Full'        { $chosen = @($all | Where-Object { -not $_.Optional }) }
        'Recommended' { $chosen = @($all | Where-Object { $_.DefaultSelected }) }
        'Custom'      { $chosen = @($all | Where-Object { $SelectedIndex -contains $_.Index }) }
    }
    if ($chosen.Count -eq 0) { return New-ArkanoResult -Success $true -Message "No seleccionaste ninguna entrada de '$($tweak.name)', así que no hice cambios." }
    Write-ArkanoLog ("Ajuste {0}: modo {1}, {2} de {3} entradas." -f $tweak.id, $Mode, $chosen.Count, $all.Count)

    $folder = New-ArkanoBackupFolder -Id $tweak.id -Description $tweak.name
    $errors = New-Object System.Collections.Generic.List[string]
    $regDir = Join-Path $ctx.AssetsDir 'reg_files'
    foreach ($group in ($chosen | Group-Object FileOrder | Sort-Object { [int]$_.Name })) {
        $file = $group.Group[0].File
        Write-Arkano ("Aplicando {0} ({1} de {2} entradas)..." -f $file, $group.Count, @($all | Where-Object { $_.File -eq $file }).Count) -Type Step
        $r = Invoke-ArkanoRegFile -Path (Join-Path $regDir $file) -BackupFolder $folder -Order ([int]$group.Name) -Id $tweak.id -Entries @($group.Group)
        if (-not $r.Success) { $errors.Add($r.Message) }
    }

    foreach ($action in @(Get-ArkanoProperty $tweak 'postActions')) {
        if (-not $action) { continue }
        switch ($action.type) {
            'stopServices'       { Stop-ArkanoServices -Services @($action.services) }
            'disableTasks'       { $n = Disable-ArkanoScheduledTasks -Tasks @($action.tasks) -BackupFolder $folder; if ($n -and -not $ctx.DryRun) { Write-Arkano "$n tareas programadas desactivadas." -Type Success } }
            'powerPlan'          { Set-ArkanoHighPerformancePowerPlan -BackupFolder $folder }
            'defenderRealtimeOff' {
                if (Get-Command Set-MpPreference -ErrorAction SilentlyContinue) {
                    if ($ctx.DryRun) { Write-Arkano '[SIMULACIÓN] Se desactivaría la protección en tiempo real de Defender.' -Type Muted }
                    else {
                        try { Set-MpPreference -DisableRealtimeMonitoring $true -ErrorAction Stop }
                        catch { Write-ArkanoLog "Set-MpPreference falló: $($_.Exception.Message)" 'WARN' }
                    }
                }
            }
        }
    }

    if ((Get-ArkanoProperty $tweak 'restartExplorer') -eq $true) { Restart-ArkanoExplorer }
    $reboot = ((Get-ArkanoProperty $tweak 'rebootRequired') -eq $true)

    if ($errors.Count -eq 0) {
        $msg = "¡Listo! '$($tweak.name)' se aplicó correctamente."
        if (-not $ctx.DryRun) { $msg += ' (Copia de seguridad creada; puedes revertirlo desde este mismo menú.)' }
        return New-ArkanoResult -Success $true -RebootRequired $reboot -Message $msg -Data $folder
    }
    return New-ArkanoResult -Success $false -RebootRequired $reboot -Data $folder -Message ("'{0}' se aplicó con errores: {1}" -f $tweak.name, ($errors -join ' | '))
}

# ---------------------------------------------------------------------------
# Administrador de programas de inicio
# Windows 8 y posteriores: el mismo mecanismo que el Administrador de tareas (claves StartupApproved).
# Windows 7 no las tiene en cuenta: allí se usa el de su Configuración del sistema (msconfig), que mueve
# la entrada desactivada de la clave Run a ...\Shared Tools\MSConfig\startupreg; así también se puede
# volver a activar desde msconfig.
# ---------------------------------------------------------------------------
$script:MsconfigStartupKey = 'SOFTWARE\Microsoft\Shared Tools\MSConfig\startupreg'

function Test-ArkanoMsconfigStartup { return ((Get-ArkanoContext).SystemInfo.Build -lt 9200) }

function Get-ArkanoStartupEntries {
    $sources = @(
        @{ Run = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'; Approved = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run'; Scope = 'Usuario'; Hive = 'HKCU'; SubKey = 'Software\Microsoft\Windows\CurrentVersion\Run' },
        @{ Run = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run'; Approved = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run'; Scope = 'Equipo'; Hive = 'HKLM'; SubKey = 'SOFTWARE\Microsoft\Windows\CurrentVersion\Run' },
        @{ Run = 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run'; Approved = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run32'; Scope = 'Equipo (32 bits)'; Hive = 'HKLM'; SubKey = 'SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run' }
    )
    $msconfig = Test-ArkanoMsconfigStartup
    $list = foreach ($s in $sources) {
        $run = Get-Item -LiteralPath $s.Run -ErrorAction SilentlyContinue
        if ($run) {
            $approved = if ($msconfig) { $null } else { Get-Item -LiteralPath $s.Approved -ErrorAction SilentlyContinue }
            foreach ($name in $run.GetValueNames()) {
                if (-not $name) { continue }
                $enabled = $true
                if ($approved) {
                    $bytes = $approved.GetValue($name)
                    if ($bytes -is [byte[]] -and $bytes.Length -gt 0 -and ($bytes[0] % 2) -eq 1) { $enabled = $false }
                }
                [pscustomobject]@{ Name = $name; Command = [string]$run.GetValue($name); Scope = $s.Scope; Enabled = $enabled
                                   ApprovedKey = $s.Approved; Hive = $s.Hive; RunSubKey = $s.SubKey }
            }
        }
        if ($msconfig) {
            # Entradas desactivadas por msconfig (o por ARKANO) que venían de esta clave Run.
            $root = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($script:MsconfigStartupKey)
            if (-not $root) { continue }
            try {
                foreach ($sub in $root.GetSubKeyNames()) {
                    $k = $root.OpenSubKey($sub)
                    if (-not $k) { continue }
                    try {
                        if ([string]$k.GetValue('hkey') -ne $s.Hive -or [string]$k.GetValue('key') -ne $s.SubKey) { continue }
                        $item = [string]$k.GetValue('item'); if (-not $item) { $item = $sub }
                        [pscustomobject]@{ Name = $item; Command = [string]$k.GetValue('command'); Scope = $s.Scope; Enabled = $false
                                           ApprovedKey = $s.Approved; Hive = $s.Hive; RunSubKey = $s.SubKey; MsconfigKey = $sub }
                    } finally { $k.Close() }
                }
            } finally { $root.Close() }
        }
    }
    return @($list)
}

function Set-ArkanoStartupEntryState {
    param([Parameter(Mandatory = $true)]$Entry, [Parameter(Mandatory = $true)][bool]$Enabled)
    if ((Test-ArkanoMsconfigStartup) -and $Entry.PSObject.Properties['RunSubKey']) {
        Set-ArkanoStartupEntryStateMsconfig -Entry $Entry -Enabled $Enabled
        return
    }
    $bytes = New-Object byte[] 12
    if ($Enabled) { $bytes[0] = 2 } else {
        $bytes[0] = 3
        $ft = [BitConverter]::GetBytes((Get-Date).ToFileTime())
        [Array]::Copy($ft, 0, $bytes, 4, 8)
    }
    Set-ArkanoRegValue -Path $Entry.ApprovedKey -Name $Entry.Name -Value $bytes -Type Binary
}

# Windows 7: desactivar = guardar la entrada en startupreg (formato de msconfig) y quitarla de Run;
# activar = devolverla a Run y borrar su copia de startupreg.
function Set-ArkanoStartupEntryStateMsconfig {
    param([Parameter(Mandatory = $true)]$Entry, [Parameter(Mandatory = $true)][bool]$Enabled)
    if ((Get-ArkanoContext).DryRun) {
        Write-Arkano ("[SIMULACIÓN] {0} el inicio automático de {1}" -f $(if ($Enabled) { 'Se activaría' } else { 'Se desactivaría' }), $Entry.Name) -Type Muted
        return
    }
    $hive = if ($Entry.Hive -eq 'HKCU') { [Microsoft.Win32.Registry]::CurrentUser } else { [Microsoft.Win32.Registry]::LocalMachine }
    $subName = if ($Entry.PSObject.Properties['MsconfigKey'] -and $Entry.MsconfigKey) { $Entry.MsconfigKey } else { $Entry.Name }
    $run = $hive.CreateSubKey($Entry.RunSubKey)
    try {
        if ($Enabled) {
            $run.SetValue($Entry.Name, [string]$Entry.Command, [Microsoft.Win32.RegistryValueKind]::String)
            $root = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($script:MsconfigStartupKey, $true)
            if ($root) { try { $root.DeleteSubKeyTree($subName, $false) } finally { $root.Close() } }
        } else {
            $now = Get-Date
            $k = [Microsoft.Win32.Registry]::LocalMachine.CreateSubKey("$($script:MsconfigStartupKey)\$subName")
            try {
                $k.SetValue('key', [string]$Entry.RunSubKey)
                $k.SetValue('item', [string]$Entry.Name)
                $k.SetValue('hkey', [string]$Entry.Hive)
                $k.SetValue('command', [string]$Entry.Command)
                $k.SetValue('inimapping', '0')
                foreach ($part in @(@('YEAR', $now.Year), @('MONTH', $now.Month), @('DAY', $now.Day), @('HOUR', $now.Hour), @('MINUTE', $now.Minute), @('SECOND', $now.Second))) {
                    $k.SetValue($part[0], [int]$part[1], [Microsoft.Win32.RegistryValueKind]::DWord)
                }
            } finally { $k.Close() }
            $run.DeleteValue($Entry.Name, $false)
        }
    } finally { $run.Close() }
    Write-ArkanoLog ("Inicio automático de {0} ({1}): {2} (método de msconfig)" -f $Entry.Name, $Entry.Scope, $(if ($Enabled) { 'activado' } else { 'desactivado' }))
}

# ---------------------------------------------------------------------------
# Eliminación de bloatware (sólo para el usuario actual; se puede reinstalar desde la Tienda)
# ---------------------------------------------------------------------------
$script:BloatPatterns = @(
    'Microsoft.BingNews', 'Microsoft.BingWeather', 'Microsoft.GetHelp', 'Microsoft.Getstarted',
    'Microsoft.MicrosoftSolitaireCollection', 'Microsoft.WindowsFeedbackHub', 'Microsoft.MicrosoftOfficeHub',
    'Microsoft.SkypeApp', 'Microsoft.People', 'Microsoft.ZuneVideo', 'Microsoft.MixedReality.Portal',
    'Microsoft.549981C3F5F10', 'Clipchamp.Clipchamp', 'Microsoft.Todos', 'MicrosoftCorporationII.MicrosoftFamily',
    '*CandyCrush*', 'king.com.*', '*Spotify*', 'Disney.*', '*TikTok*', 'Facebook.*', '*Twitter*', '*Instagram*',
    'AmazonVideo.PrimeVideo', '*BubbleWitch*', '*MarchofEmpires*', '*Netflix*', '*LinkedIn*'
)

function Get-ArkanoBloatApps {
    if (-not (Get-Command Get-AppxPackage -ErrorAction SilentlyContinue)) { return @() }
    $all = @(Get-AppxPackage -ErrorAction SilentlyContinue | Where-Object { -not $_.IsFramework -and $_.SignatureKind -ne 'System' })
    $found = foreach ($p in $all) {
        foreach ($pattern in $script:BloatPatterns) { if ($p.Name -like $pattern) { $p; break } }
    }
    return @($found | Sort-Object Name -Unique)
}

function Remove-ArkanoBloatApps {
    param([Parameter(Mandatory = $true)][object[]]$Packages)
    $ok = 0; $fail = 0
    foreach ($p in $Packages) {
        if ((Get-ArkanoContext).DryRun) { Write-Arkano "[SIMULACIÓN] Se desinstalaría $($p.Name)" -Type Muted; $ok++; continue }
        try { Remove-AppxPackage -Package $p.PackageFullName -ErrorAction Stop; $ok++; Write-Arkano "Desinstalada: $($p.Name)" -Type Success }
        catch { $fail++; Write-ArkanoLog "No se pudo desinstalar $($p.Name): $($_.Exception.Message)" 'WARN' }
    }
    return New-ArkanoResult -Success ($fail -eq 0) -Message ("Apps desinstaladas: {0}. Fallidas: {1}." -f $ok, $fail)
}

Export-ModuleMember -Function Get-ArkanoTweakCatalog, Get-ArkanoTweak, Test-ArkanoTweakCompatibility, `
    Get-ArkanoDefenderStatus, Invoke-ArkanoTweak, Get-ArkanoStartupEntries, Set-ArkanoStartupEntryState, `
    Get-ArkanoBloatApps, Remove-ArkanoBloatApps, Set-ArkanoHighPerformancePowerPlan, Get-ArkanoTweakEntries, Test-ArkanoStorePresent, Get-ArkanoTweakFileList
