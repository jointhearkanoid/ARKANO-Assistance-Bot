#Requires -Version 3.0
<#
    ARKANO Assistance Bot for ArkanoidOS, v1.0
    Módulo: Arkano.Registry
    Importación segura de archivos .reg con copia de seguridad automática.

    Antes de importar un .reg, el bot lee el valor ACTUAL de cada entrada que el
    archivo va a modificar y genera un "undo.reg" que devuelve el sistema a su
    estado anterior (valores previos, valores que no existían -> se borran,
    claves creadas -> se eliminan, claves borradas -> se exportan con reg export).
    Las copias se guardan en %ProgramData%\ARKANO\Backups\<fecha>_<id>\.
#>

$script:HiveMap = @{
    'HKEY_LOCAL_MACHINE'  = [Microsoft.Win32.RegistryHive]::LocalMachine
    'HKLM'                = [Microsoft.Win32.RegistryHive]::LocalMachine
    'HKEY_CURRENT_USER'   = [Microsoft.Win32.RegistryHive]::CurrentUser
    'HKCU'                = [Microsoft.Win32.RegistryHive]::CurrentUser
    'HKEY_CLASSES_ROOT'   = [Microsoft.Win32.RegistryHive]::ClassesRoot
    'HKCR'                = [Microsoft.Win32.RegistryHive]::ClassesRoot
    'HKEY_USERS'          = [Microsoft.Win32.RegistryHive]::Users
    'HKU'                 = [Microsoft.Win32.RegistryHive]::Users
    'HKEY_CURRENT_CONFIG' = [Microsoft.Win32.RegistryHive]::CurrentConfig
    'HKCC'                = [Microsoft.Win32.RegistryHive]::CurrentConfig
}

function Split-ArkanoRegKey {
    param([Parameter(Mandatory = $true)][string]$Key)
    $idx = $Key.IndexOf('\')
    if ($idx -lt 0) { $hiveName = $Key; $sub = '' } else { $hiveName = $Key.Substring(0, $idx); $sub = $Key.Substring($idx + 1) }
    $hive = $script:HiveMap[$hiveName.ToUpperInvariant()]
    if ($null -eq $hive) { throw "Rama del Registro no reconocida: $hiveName" }
    return [pscustomobject]@{ Hive = $hive; SubKey = $sub.TrimEnd('\') }
}

function Open-ArkanoRegBaseKey {
    param([Microsoft.Win32.RegistryHive]$Hive)
    $view = [Microsoft.Win32.RegistryView]::Default
    if ([Environment]::Is64BitOperatingSystem) { $view = [Microsoft.Win32.RegistryView]::Registry64 }
    return [Microsoft.Win32.RegistryKey]::OpenBaseKey($Hive, $view)
}

function Test-ArkanoRegKey {
    param([Parameter(Mandatory = $true)][string]$Key)
    $p = Split-ArkanoRegKey $Key
    $base = Open-ArkanoRegBaseKey $p.Hive
    try {
        if (-not $p.SubKey) { return $true }
        $k = $base.OpenSubKey($p.SubKey, $false)
        if ($k) { $k.Close(); return $true }
        return $false
    } catch { return $true }   # Sin permiso de lectura: existe pero está protegida
    finally { $base.Close() }
}

# Lee el estado actual de un valor. Exists = $null cuando no se pudo leer (permisos).
function Get-ArkanoRegValueSnapshot {
    param([Parameter(Mandatory = $true)][string]$Key, [string]$Name = '')
    $p = Split-ArkanoRegKey $Key
    $base = Open-ArkanoRegBaseKey $p.Hive
    try {
        $sub = $base.OpenSubKey($p.SubKey, $false)
        if (-not $sub) { return [pscustomobject]@{ KeyExists = $false; Exists = $false; Kind = $null; Value = $null } }
        try {
            if (@($sub.GetValueNames()) -notcontains $Name) {
                return [pscustomobject]@{ KeyExists = $true; Exists = $false; Kind = $null; Value = $null }
            }
            $kind  = $sub.GetValueKind($Name)
            $value = $sub.GetValue($Name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
            return [pscustomobject]@{ KeyExists = $true; Exists = $true; Kind = [string]$kind; Value = $value }
        } finally { $sub.Close() }
    } catch {
        return [pscustomobject]@{ KeyExists = $null; Exists = $null; Kind = $null; Value = $null }
    } finally { $base.Close() }
}

function ConvertFrom-ArkanoRegString {
    param([string]$Text)
    $sb = New-Object Text.StringBuilder
    for ($i = 0; $i -lt $Text.Length; $i++) {
        $c = $Text[$i]
        if ($c -eq '\' -and $i + 1 -lt $Text.Length) { [void]$sb.Append($Text[$i + 1]); $i++ }
        else { [void]$sb.Append($c) }
    }
    return $sb.ToString()
}

<#
    Analiza un archivo .reg y devuelve sus entradas:
      Action = SetValue | DeleteValue | DeleteKey ; Key ; Name ; Kind ; Data (texto original)
#>
function ConvertFrom-ArkanoRegFile {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][string]$Path)
    $text = [IO.File]::ReadAllText($Path)   # Detecta BOM UTF-16/UTF-8
    $raw = $text -split "`r?`n"
    $entries = New-Object System.Collections.Generic.List[object]
    $warnings = New-Object System.Collections.Generic.List[string]

    $header = ($raw | Where-Object { $_.Trim() } | Select-Object -First 1)
    if ($header) { $header = $header.Trim().TrimStart([char]0xFEFF) }
    # Se aceptan encabezados con texto extra (créditos), como en los .reg originales.
    if (-not $header -or (-not $header.StartsWith('Windows Registry Editor Version 5.00') -and -not $header.StartsWith('REGEDIT4'))) {
        throw "El archivo '$Path' no tiene un encabezado válido de archivo .reg."
    }

    # Unir líneas de continuación (datos hex que terminan en '\')
    $lines = New-Object System.Collections.Generic.List[string]
    $buffer = $null
    foreach ($line in $raw) {
        $t = $line.TrimEnd()
        if ($null -ne $buffer) {
            $buffer += $t.Trim()
            if ($buffer.EndsWith('\')) { $buffer = $buffer.Substring(0, $buffer.Length - 1); continue }
            $lines.Add($buffer); $buffer = $null; continue
        }
        if ($t -match '^\s*(@|"(?:[^"\\]|\\.)*")\s*=\s*hex' -and $t.EndsWith('\')) {
            $buffer = $t.Substring(0, $t.Length - 1); continue
        }
        $lines.Add($t)
    }
    if ($null -ne $buffer) { $lines.Add($buffer) }

    $currentKey = $null
    $headerSkipped = $false
    foreach ($line in $lines) {
        $t = $line.Trim().TrimStart([char]0xFEFF)
        if (-not $t) { continue }
        if (-not $headerSkipped) { $headerSkipped = $true; continue }
        if ($t.StartsWith(';') -or $t.StartsWith('//')) { continue }
        if ($t -match '^\[-(.+)\]$') {
            $entries.Add([pscustomobject]@{ Action = 'DeleteKey'; Key = $Matches[1].Trim(); RawName = $null; Name = $null; Kind = $null; Data = $null })
            $currentKey = $null; continue
        }
        if ($t -match '^\[(.+)\]$') { $currentKey = $Matches[1].Trim(); continue }
        if ($t -match '^(@|"((?:[^"\\]|\\.)*)")\s*=\s*(.*)$') {
            if (-not $currentKey) { $warnings.Add("Valor fuera de una clave: $t"); continue }
            $rawName = $Matches[1]
            $name = ''
            if ($Matches[1] -ne '@') { $name = ConvertFrom-ArkanoRegString $Matches[2] }
            $data = $Matches[3].Trim()
            $kind = $null
            if ($data -eq '-') { $entries.Add([pscustomobject]@{ Action = 'DeleteValue'; Key = $currentKey; RawName = $rawName; Name = $name; Kind = $null; Data = $null }); continue }
            elseif ($data -match '^"(.*)"$') { $kind = 'String' }
            elseif ($data -match '^dword:[0-9a-fA-F]{1,8}$') { $kind = 'DWord' }
            elseif ($data -match '^hex\(b\):') { $kind = 'QWord' }
            elseif ($data -match '^hex\(2\):') { $kind = 'ExpandString' }
            elseif ($data -match '^hex\(7\):') { $kind = 'MultiString' }
            elseif ($data -match '^hex(\([0-9a-fA-F]+\))?:') { $kind = 'Binary' }
            else { $warnings.Add("Dato no reconocido en [$currentKey] '$name': $data"); continue }
            $entries.Add([pscustomobject]@{ Action = 'SetValue'; Key = $currentKey; RawName = $rawName; Name = $name; Kind = $kind; Data = $data })
            continue
        }
        $warnings.Add("Línea ignorada: $t")
    }
    foreach ($w in $warnings) { Write-ArkanoLog "[$([IO.Path]::GetFileName($Path))] $w" 'WARN' }
    return $entries.ToArray()
}

function ConvertTo-ArkanoRegEscaped { param([string]$Text) return $Text.Replace('\', '\\').Replace('"', '\"') }

function ConvertTo-ArkanoHexList { param([byte[]]$Bytes) return (($Bytes | ForEach-Object { $_.ToString('x2') }) -join ',') }

# Convierte un valor leído del Registro a una línea de archivo .reg.
function Format-ArkanoRegValueLine {
    param([string]$Name, [string]$Kind, $Value)
    $n = '@'
    if ($Name -ne '') { $n = '"' + (ConvertTo-ArkanoRegEscaped $Name) + '"' }
    switch ($Kind) {
        'String'       { return $n + '="' + (ConvertTo-ArkanoRegEscaped ([string]$Value)) + '"' }
        'DWord'        { $u = [BitConverter]::ToUInt32([BitConverter]::GetBytes([int32]$Value), 0); return $n + '=dword:' + $u.ToString('x8') }
        'QWord'        { return $n + '=hex(b):' + (ConvertTo-ArkanoHexList ([BitConverter]::GetBytes([int64]$Value))) }
        'Binary'       { return $n + '=hex:' + (ConvertTo-ArkanoHexList ([byte[]]$Value)) }
        'ExpandString' { return $n + '=hex(2):' + (ConvertTo-ArkanoHexList ([Text.Encoding]::Unicode.GetBytes([string]$Value + "`0"))) }
        'MultiString'  { return $n + '=hex(7):' + (ConvertTo-ArkanoHexList ([Text.Encoding]::Unicode.GetBytes(((@($Value) -join "`0") + "`0`0")))) }
        default        { return $null }
    }
}

function Get-ArkanoTopMissingKey {
    # Devuelve la clave ancestro más alta que no existe (la que se crearía primero).
    param([string]$Key)
    $missing = $null
    $current = $Key
    while ($current -and $current.Contains('\') -and -not (Test-ArkanoRegKey $current)) {
        $missing = $current
        $current = $current.Substring(0, $current.LastIndexOf('\'))
    }
    return $missing
}

# Crea la copia de seguridad (undo) para las entradas de un .reg. Devuelve la ruta del undo.
function New-ArkanoRegBackup {
    param(
        [Parameter(Mandatory = $true)][object[]]$Entries,
        [Parameter(Mandatory = $true)][string]$Folder,
        [Parameter(Mandatory = $true)][string]$Prefix,
        [string]$SourceName = ''
    )
    if (-not (Test-Path -LiteralPath $Folder)) { New-Item -ItemType Directory -Path $Folder -Force | Out-Null }
    $createdRoots = New-Object System.Collections.Generic.List[string]
    $byKey = [ordered]@{}
    $unreadable = 0
    $deletedIndex = 0
    $reg = Get-ArkanoSystemTool 'reg.exe'

    foreach ($e in $Entries) {
        if ($e.Action -eq 'DeleteKey') {
            if (Test-ArkanoRegKey $e.Key) {
                $deletedIndex++
                $file = Join-Path $Folder ('{0}_deleted_{1}.reg' -f $Prefix, $deletedIndex)
                $r = Invoke-ArkanoNative -FilePath $reg -Arguments ('export "{0}" "{1}" /y' -f $e.Key, $file) -IgnoreDryRun
                if ($r.ExitCode -ne 0) { Write-ArkanoLog "No se pudo exportar la clave $($e.Key): $($r.Error)" 'WARN' }
            }
            continue
        }
        # ¿La clave se creará ahora? Entonces el undo la elimina.
        $skip = $false
        foreach ($root in $createdRoots) { if ($e.Key.StartsWith($root + '\', 'OrdinalIgnoreCase') -or $e.Key -ieq $root) { $skip = $true; break } }
        if ($skip) { continue }
        $missingRoot = Get-ArkanoTopMissingKey $e.Key
        if ($missingRoot) { $createdRoots.Add($missingRoot); continue }

        $snap = Get-ArkanoRegValueSnapshot -Key $e.Key -Name $e.Name
        if ($null -eq $snap.Exists) { $unreadable++; continue }
        if (-not $byKey.Contains($e.Key)) { $byKey[$e.Key] = [ordered]@{} }
        if ($byKey[$e.Key].Contains($e.Name)) { continue }   # Conservar el primer estado (el original)
        if ($snap.Exists) {
            $line = Format-ArkanoRegValueLine -Name $e.Name -Kind $snap.Kind -Value $snap.Value
            if (-not $line) { $line = '; (tipo no soportado para la copia: ' + $snap.Kind + ') ' + $e.Name }
        } else {
            $n = '@'; if ($e.Name -ne '') { $n = '"' + (ConvertTo-ArkanoRegEscaped $e.Name) + '"' }
            $line = $n + '=-'
        }
        $byKey[$e.Key][$e.Name] = $line
    }

    $sb = New-Object Text.StringBuilder
    [void]$sb.AppendLine('Windows Registry Editor Version 5.00')
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine("; Copia de seguridad generada por ARKANO Assistance Bot - $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')")
    if ($SourceName) { [void]$sb.AppendLine("; Revierte los cambios de: $SourceName") }
    [void]$sb.AppendLine('')
    foreach ($root in $createdRoots) { [void]$sb.AppendLine("[-$root]"); [void]$sb.AppendLine('') }
    foreach ($key in $byKey.Keys) {
        [void]$sb.AppendLine("[$key]")
        foreach ($line in $byKey[$key].Values) { [void]$sb.AppendLine($line) }
        [void]$sb.AppendLine('')
    }
    $undo = Join-Path $Folder ('{0}_undo.reg' -f $Prefix)
    [IO.File]::WriteAllText($undo, $sb.ToString(), [Text.Encoding]::Unicode)
    if ($unreadable -gt 0) { Write-ArkanoLog "$unreadable valores no se pudieron leer para la copia de seguridad (permisos)." 'WARN' }
    return $undo
}

function New-ArkanoBackupFolder {
    param([Parameter(Mandatory = $true)][string]$Id, [string]$Description = '')
    $ctx = Get-ArkanoContext
    $folder = Join-Path $ctx.BackupDir ('{0}_{1}' -f (Get-Date -Format 'yyyyMMdd-HHmmss'), ($Id -replace '[^\w\-]', '_'))
    if ($ctx.DryRun) { return $folder }
    New-Item -ItemType Directory -Path $folder -Force | Out-Null
    $info = "Id: $Id`r`nDescripción: $Description`r`nFecha: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')`r`nSistema: $(Get-ArkanoSystemSummary)`r`n"
    [IO.File]::WriteAllText((Join-Path $folder 'info.txt'), $info, [Text.Encoding]::UTF8)
    return $folder
}

<#
    Importa un archivo .reg creando antes su copia de seguridad.
    -BackupFolder permite agrupar varios .reg de un mismo ajuste en una sola copia.
#>
function Invoke-ArkanoRegFile {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [string]$BackupFolder,
        [int]$Order = 1,
        [string]$Id = 'reg',
        # Subconjunto de entradas a aplicar (del selector). Si se omite, se aplica el archivo completo.
        [object[]]$Entries
    )
    $ctx = Get-ArkanoContext
    $fileName = [IO.Path]::GetFileName($Path)
    if (-not (Test-Path -LiteralPath $Path)) {
        return New-ArkanoResult -Success $false -Message "No encontré el archivo de configuración '$fileName'. Verifica que la carpeta src\assets\reg_files esté completa."
    }
    if ($PSBoundParameters.ContainsKey('Entries')) { $entries = @($Entries) }
    else {
        try { $entries = @(ConvertFrom-ArkanoRegFile -Path $Path) }
        catch { return New-ArkanoResult -Success $false -Message $_.Exception.Message }
    }
    if ($entries.Count -eq 0) { return New-ArkanoResult -Success $true -Message "'$fileName': no seleccionaste ninguna entrada, así que lo omití." }

    $sets = @($entries | Where-Object { $_.Action -eq 'SetValue' }).Count
    $dels = @($entries | Where-Object { $_.Action -ne 'SetValue' }).Count
    if ($ctx.DryRun) {
        Write-Arkano ("[SIMULACIÓN] {0}: {1} valores a establecer, {2} eliminaciones." -f $fileName, $sets, $dels) -Type Muted
        foreach ($e in $entries) {
            Write-Arkano ("    {0} [{1}] {2} {3}" -f $e.Action, $e.Key, $e.Name, $e.Data) -Type Muted
        }
        return New-ArkanoResult -Success $true -Message "Simulación de $fileName completada." -Data $entries
    }

    if (-not $BackupFolder) { $BackupFolder = New-ArkanoBackupFolder -Id $Id -Description $fileName }
    $prefix = $Order.ToString('00')
    try { $undo = New-ArkanoRegBackup -Entries $entries -Folder $BackupFolder -Prefix $prefix -SourceName $fileName }
    catch { return New-ArkanoResult -Success $false -Message "No pude crear la copia de seguridad del Registro, así que no apliqué '$fileName' por seguridad: $($_.Exception.Message)" }

    # Se importa una copia normalizada con las entradas elegidas; el archivo original no se modifica.
    $tempDir = Join-Path $env:TEMP 'ARKANO'
    if (-not (Test-Path -LiteralPath $tempDir)) { New-Item -ItemType Directory -Path $tempDir -Force | Out-Null }
    $tempFile = Join-Path $tempDir ('{0}_{1}_{2}.reg' -f $Id, $prefix, (Get-Date -Format 'yyyyMMddHHmmssfff'))
    [IO.File]::WriteAllText($tempFile, (ConvertTo-ArkanoRegText -Entries $entries -Comment "Origen: $fileName"), [Text.Encoding]::Unicode)
    $reg = Get-ArkanoSystemTool 'reg.exe'
    try { $r = Invoke-ArkanoNative -FilePath $reg -Arguments ('import "{0}"' -f $tempFile) }
    finally { Remove-Item -LiteralPath $tempFile -Force -ErrorAction SilentlyContinue }
    if ($r.ExitCode -eq 0) {
        Write-ArkanoLog "Importado $fileName (copia: $undo)" 'OK'
        return New-ArkanoResult -Success $true -Message "Configuración '$fileName' aplicada correctamente." -Data $undo
    }
    $detail = ($r.Error + ' ' + $r.Output).Trim()
    Write-ArkanoLog "Error importando ${fileName}: $detail" 'ERROR'
    return New-ArkanoResult -Success $false -Data $undo -Message ("Windows no permitió aplicar por completo '{0}' (algunas claves pueden estar protegidas). Detalle: {1}" -f $fileName, $detail)
}

# Convierte entradas analizadas de nuevo a texto .reg (respetando el orden original).
function ConvertTo-ArkanoRegText {
    param([Parameter(Mandatory = $true)][object[]]$Entries, [string]$Comment = '')
    $sb = New-Object Text.StringBuilder
    [void]$sb.AppendLine('Windows Registry Editor Version 5.00')
    [void]$sb.AppendLine('')
    if ($Comment) { [void]$sb.AppendLine("; $Comment"); [void]$sb.AppendLine('') }
    $currentKey = $null
    foreach ($e in $Entries) {
        if ($e.Action -eq 'DeleteKey') {
            [void]$sb.AppendLine(''); [void]$sb.AppendLine("[-$($e.Key)]"); $currentKey = $null; continue
        }
        if ($e.Key -ne $currentKey) { [void]$sb.AppendLine(''); [void]$sb.AppendLine("[$($e.Key)]"); $currentKey = $e.Key }
        $n = $e.RawName
        if (-not $n) { $n = '@'; if ($e.Name -ne '') { $n = '"' + (ConvertTo-ArkanoRegEscaped $e.Name) + '"' } }
        if ($e.Action -eq 'DeleteValue') { [void]$sb.AppendLine("$n=-") }
        else { [void]$sb.AppendLine("$n=$($e.Data)") }
    }
    return $sb.ToString()
}

# Genera un archivo .reg temporal a partir de líneas y lo aplica con copia de seguridad.
function Invoke-ArkanoRegContent {
    param([Parameter(Mandatory = $true)][string[]]$Lines, [Parameter(Mandatory = $true)][string]$Id, [string]$Description = '')
    $content = "Windows Registry Editor Version 5.00`r`n`r`n" + ($Lines -join "`r`n") + "`r`n"
    $dir = Join-Path $env:TEMP 'ARKANO'
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $file = Join-Path $dir ("{0}_{1}.reg" -f $Id, (Get-Date -Format 'yyyyMMddHHmmss'))
    [IO.File]::WriteAllText($file, $content, [Text.Encoding]::Unicode)
    $folder = New-ArkanoBackupFolder -Id $Id -Description $Description
    try { return Invoke-ArkanoRegFile -Path $file -BackupFolder $folder -Id $Id }
    finally { Remove-Item -LiteralPath $file -Force -ErrorAction SilentlyContinue }
}

# Lista las copias de seguridad disponibles (más reciente primero).
function Get-ArkanoRegBackup {
    $ctx = Get-ArkanoContext
    if (-not (Test-Path -LiteralPath $ctx.BackupDir)) { return @() }
    $items = foreach ($dir in (Get-ChildItem -LiteralPath $ctx.BackupDir -Directory | Sort-Object Name -Descending)) {
        $desc = $dir.Name
        $infoFile = Join-Path $dir.FullName 'info.txt'
        if (Test-Path -LiteralPath $infoFile) {
            $line = (Get-Content -LiteralPath $infoFile -Encoding UTF8 | Where-Object { $_ -like 'Descripción:*' } | Select-Object -First 1)
            if ($line) { $desc = $line.Substring($line.IndexOf(':') + 1).Trim() }
        }
        [pscustomobject]@{ Name = $dir.Name; Path = $dir.FullName; Description = $desc; Date = $dir.CreationTime }
    }
    return @($items)
}

# Restaura una copia de seguridad: importa los undo en orden inverso.
function Restore-ArkanoRegBackup {
    param([Parameter(Mandatory = $true)][string]$Path)
    $ctx = Get-ArkanoContext
    if (-not (Test-Path -LiteralPath $Path)) { return New-ArkanoResult -Success $false -Message 'No encontré esa copia de seguridad.' }
    $reg = Get-ArkanoSystemTool 'reg.exe'
    $files = Get-ChildItem -LiteralPath $Path -Filter '*.reg' | Sort-Object Name -Descending
    $prefixes = @($files | ForEach-Object { $_.Name.Substring(0, 2) } | Sort-Object -Unique -Descending)
    $errors = 0
    foreach ($prefix in $prefixes) {
        $group = @($files | Where-Object { $_.Name.StartsWith($prefix) })
        $ordered = @($group | Where-Object { $_.Name -like '*_deleted_*' }) + @($group | Where-Object { $_.Name -like '*_undo.reg' })
        foreach ($f in $ordered) {
            $r = Invoke-ArkanoNative -FilePath $reg -Arguments ('import "{0}"' -f $f.FullName)
            if ($r.ExitCode -ne 0) { $errors++; Write-ArkanoLog "Error restaurando $($f.Name): $($r.Error)" 'ERROR' }
        }
    }
    # Reactivar tareas programadas desactivadas por el ajuste
    $tasksFile = Join-Path $Path 'tasks_disabled.txt'
    if (Test-Path -LiteralPath $tasksFile) {
        $schtasks = Get-ArkanoSystemTool 'schtasks.exe'
        foreach ($task in (Get-Content -LiteralPath $tasksFile -Encoding UTF8 | Where-Object { $_ })) {
            [void](Invoke-ArkanoNative -FilePath $schtasks -Arguments ('/Change /TN "{0}" /Enable' -f $task))
        }
    }
    # Restaurar el plan de energía anterior
    $powerFile = Join-Path $Path 'power_scheme.txt'
    if (Test-Path -LiteralPath $powerFile) {
        $guid = (Get-Content -LiteralPath $powerFile -Encoding UTF8 | Select-Object -First 1)
        if ($guid) { [void](Invoke-ArkanoNative -FilePath (Get-ArkanoSystemTool 'powercfg.exe') -Arguments "/setactive $guid") }
    }
    if ($errors -eq 0) {
        return New-ArkanoResult -Success $true -RebootRequired $true -Message 'Copia de seguridad restaurada correctamente.'
    }
    return New-ArkanoResult -Success $false -RebootRequired $true -Message "La restauración terminó con $errors error(es). Revisa el registro (log) para más detalles."
}

Export-ModuleMember -Function ConvertFrom-ArkanoRegFile, Get-ArkanoRegValueSnapshot, Test-ArkanoRegKey, `
    New-ArkanoRegBackup, New-ArkanoBackupFolder, Invoke-ArkanoRegFile, Invoke-ArkanoRegContent, `
    Get-ArkanoRegBackup, Restore-ArkanoRegBackup, Format-ArkanoRegValueLine, ConvertTo-ArkanoRegText
