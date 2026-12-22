#Requires -Version 3.0
<#
    ARKANO Assistance Bot for ArkanoidOS, v1.0
    Módulo: Arkano.Software
    Descarga e instalación de programas a partir de src\data\software.json.
    Estrategia: winget (si existe) -> descarga directa desde la web oficial -> abrir la página oficial.
#>

$script:SoftwareCatalog = $null

# Códigos de salida de winget que significan "ya está instalado / no hay actualización".
$script:WingetAlreadyInstalled = @(-1978335189, -1978335135, -1978335212)

function Get-ArkanoSoftwareCatalog {
    if (-not $script:SoftwareCatalog) { $script:SoftwareCatalog = @((Get-ArkanoData -Name 'software').items | Where-Object { (Get-ArkanoProperty $_ 'legacy') -or (Test-ArkanoTargetIncludes ([int](Get-ArkanoProperty $_ 'minBuild'))) }) }
    return $script:SoftwareCatalog
}

function Get-ArkanoSoftware {
    param([Parameter(Mandatory = $true)][string]$Id)
    $item = Get-ArkanoSoftwareCatalog | Where-Object { $_.id -ieq $Id } | Select-Object -First 1
    if (-not $item) { throw "No existe el programa '$Id' en el catálogo o no está disponible en esta versión de Windows." }
    return $item
}

function Get-ArkanoInstalledPrograms {
    $roots = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
    )
    $list = foreach ($r in $roots) {
        Get-ItemProperty -Path $r -ErrorAction SilentlyContinue | Where-Object { $_.PSObject.Properties['DisplayName'] -and $_.DisplayName }
    }
    return @($list)
}

function Test-ArkanoSoftwareInstalled {
    param([Parameter(Mandatory = $true)]$Item, $InstalledPrograms)
    $detect = Get-ArkanoProperty $Item 'detect'
    if (-not $detect) { return $false }
    foreach ($p in @(Get-ArkanoProperty $detect 'paths')) {
        if (-not $p) { continue }
        $path = Expand-ArkanoPath $p
        if ($path -notmatch '%' -and (Test-Path -LiteralPath $path)) { return $true }
    }
    $pattern = Get-ArkanoProperty $detect 'displayName'
    if ($pattern) {
        if ($null -eq $InstalledPrograms) { $InstalledPrograms = Get-ArkanoInstalledPrograms }
        foreach ($prog in $InstalledPrograms) { if ($prog.DisplayName -match $pattern) { return $true } }
    }
    return $false
}

# Devuelve el texto del motivo si el programa no es compatible con este equipo, o $null.
function Test-ArkanoSoftwareCompatibility {
    param([Parameter(Mandatory = $true)]$Item)
    $si = (Get-ArkanoContext).SystemInfo
    $legacy = Get-ArkanoProperty $Item 'legacy'
    if ($legacy -and $si.Build -le [int]$legacy.maxBuild) {
        $src = Get-ArkanoProperty $legacy.sources $si.Architecture
        if ($src) { return $null }
    }
    $archs = @(Get-ArkanoProperty $Item 'architectures')
    if ($archs.Count -eq 1 -and $null -eq $archs[0]) { $archs = @() }
    $reason = Test-ArkanoRequirement -MinBuild ([int](Get-ArkanoProperty $Item 'minBuild')) -Architectures $archs
    if ($reason) { return $reason }
    $sources = Get-ArkanoProperty $Item 'sources'
    if (-not (Get-ArkanoProperty $sources $si.Architecture) -and -not (Get-ArkanoProperty $sources 'any') -and -not (Get-ArkanoProperty $Item 'winget')) {
        return "No hay un instalador disponible para la arquitectura $($si.Architecture)."
    }
    return $null
}

function Get-ArkanoSoftwareSource {
    param([Parameter(Mandatory = $true)]$Item)
    $si = (Get-ArkanoContext).SystemInfo
    $legacy = Get-ArkanoProperty $Item 'legacy'
    if ($legacy -and $si.Build -le [int]$legacy.maxBuild) {
        $src = Get-ArkanoProperty $legacy.sources $si.Architecture
        if ($src) { return [pscustomobject]@{ Source = $src; Legacy = $true; Note = (Get-ArkanoProperty $legacy 'note') } }
    }
    $src = Get-ArkanoProperty $Item.sources $si.Architecture
    if (-not $src) { $src = Get-ArkanoProperty $Item.sources 'any' }
    return [pscustomobject]@{ Source = $src; Legacy = $false; Note = $null }
}

# Convierte una fuente (url/github/scrape/page) en una URL de descarga directa.
function Resolve-ArkanoDownloadUrl {
    param([Parameter(Mandatory = $true)]$Source)
    switch ($Source.type) {
        'url' { return $Source.url }
        'page' { return $null }
        'github' {
            $api = "https://api.github.com/repos/$($Source.repo)/releases/latest"
            $json = Get-ArkanoWebContent -Url $api -Headers @{ 'Accept' = 'application/vnd.github+json' }
            $release = $json | ConvertFrom-Json
            $asset = @($release.assets | Where-Object { $_.name -match $Source.assetPattern }) | Select-Object -First 1
            if (-not $asset) { throw "No encontré el instalador en la última versión publicada de $($Source.repo)." }
            return $asset.browser_download_url
        }
        'scrape' {
            $html = Get-ArkanoWebContent -Url $Source.page
            $m = [regex]::Match($html, $Source.pattern)
            if (-not $m.Success) { throw "No encontré el enlace de descarga en $($Source.page) (la página pudo haber cambiado)." }
            $url = $m.Value
            $base = Get-ArkanoProperty $Source 'baseUrl'
            if ($url -notmatch '^https?://' -and $base) { $url = (New-Object Uri ([Uri]$base), $url).AbsoluteUri }
            return $url
        }
        default { throw "Tipo de fuente desconocido: $($Source.type)" }
    }
}

function Invoke-ArkanoWingetInstall {
    param([Parameter(Mandatory = $true)][string]$PackageId)
    $winget = (Get-ArkanoContext).SystemInfo.WingetPath
    $wingetArgs = @('install', '--id', $PackageId, '--exact', '--silent', '--accept-source-agreements', '--accept-package-agreements')
    Write-Arkano "Instalando con winget ($PackageId)..." -Type Step
    $code = Invoke-ArkanoConsoleTool -FilePath $winget -Arguments $wingetArgs
    return $code
}

<#
    Instala un programa del catálogo (no interactivo).
    -Method Auto: winget si está disponible, si no descarga directa.
    Devuelve un resultado; Data.ManualUrl indica que hay que descargarlo a mano.
#>
function Install-ArkanoSoftware {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$Id,
        [ValidateSet('Auto', 'Winget', 'Direct')][string]$Method = 'Auto'
    )
    $ctx = Get-ArkanoContext
    $item = Get-ArkanoSoftware -Id $Id
    $name = $item.name

    $reason = Test-ArkanoSoftwareCompatibility -Item $item
    if ($reason) { return New-ArkanoResult -Success $false -Message "$name no se puede instalar en este equipo. $reason" }

    $resolved = Get-ArkanoSoftwareSource -Item $item
    $wingetId = Get-ArkanoProperty $item 'winget'
    $useWinget = ($Method -ne 'Direct') -and $wingetId -and $ctx.SystemInfo.WingetPath -and -not $resolved.Legacy

    if ($useWinget) {
        $code = Invoke-ArkanoWingetInstall -PackageId $wingetId
        if ($code -eq 0) { return New-ArkanoResult -Success $true -Message "$name se instaló correctamente." }
        if ($script:WingetAlreadyInstalled -contains $code) { return New-ArkanoResult -Success $true -Message "$name ya estaba instalado y al día." }
        Write-Arkano ("winget no pudo instalar {0} (código {1}). Probaré con la descarga directa desde la web oficial..." -f $name, $code) -Type Warning
        if ($Method -eq 'Winget') { return New-ArkanoResult -Success $false -Message "winget no pudo instalar $name (código $code)." }
    }

    $source = $resolved.Source
    if ($resolved.Note) { Write-Arkano $resolved.Note -Type Warning }
    if (-not $source) { return New-ArkanoResult -Success $false -Message "No hay una fuente de descarga para $name en este equipo." }

    # Fase 1: descarga
    $fallbackPage = Get-ArkanoProperty $source 'fallbackPage'
    try {
        Write-Arkano "Fase 1 de 2: buscando y descargando $name..." -Type Step
        $url = Resolve-ArkanoDownloadUrl -Source $source
        if (-not $url) {
            $page = $source.url
            return New-ArkanoResult -Success $false -Data @{ ManualUrl = $page } -Message "$name no tiene un instalador directo para este equipo; te abriré su página oficial para descargarlo."
        }
        $ext = '.exe'
        if ($item.installer.type -eq 'msi') { $ext = '.msi' }
        if ($ctx.DryRun) {
            Write-Arkano "[SIMULACIÓN] Se descargaría: $url" -Type Muted
            $installerPath = Join-Path $ctx.DownloadDir ("$Id$ext")
        } else {
            $installerPath = Invoke-ArkanoDownload -Url $url -DefaultExtension $ext
        }
    } catch {
        $msg = "No pude descargar $name. Revisa tu conexión a Internet. Detalle: $($_.Exception.Message)"
        $data = $null
        if ($fallbackPage) { $data = @{ ManualUrl = $fallbackPage }; $msg += ' Te abriré la página oficial para descargarlo manualmente.' }
        return New-ArkanoResult -Success $false -Message $msg -Data $data
    }
    Write-Arkano "Fase 1 de 2: descarga de $name completada." -Type Success

    # Fase 2: instalación
    Write-Arkano "Fase 2 de 2: instalando $name (esto puede tardar unos minutos)..." -Type Step
    try {
        $code = Invoke-ArkanoInstaller -Path $installerPath -Arguments $item.installer.silentArgs -Type $item.installer.type
    } catch {
        return New-ArkanoResult -Success $false -Message "No pude ejecutar el instalador de ${name}: $($_.Exception.Message)"
    } finally {
        if (-not $ctx.DryRun) { Remove-Item -LiteralPath $installerPath -Force -ErrorAction SilentlyContinue }
    }

    $reboot = ($code -eq 3010 -or $code -eq 1641)
    if ($code -ne 0 -and -not $reboot) {
        return New-ArkanoResult -Success $false -Message "El instalador de $name terminó con el código de error $code."
    }
    if (-not $ctx.DryRun) {
        Start-Sleep -Seconds 2
        if (-not (Test-ArkanoSoftwareInstalled -Item $item)) {
            return New-ArkanoResult -Success $true -RebootRequired $reboot -Message "El instalador de $name terminó sin errores, pero no pude confirmar la instalación. Búscalo en el menú Inicio."
        }
    }
    return New-ArkanoResult -Success $true -RebootRequired $reboot -Message "$name se instaló correctamente. Lo encontrarás en el menú Inicio ;)"
}

Export-ModuleMember -Function Get-ArkanoSoftwareCatalog, Get-ArkanoSoftware, Test-ArkanoSoftwareInstalled, `
    Test-ArkanoSoftwareCompatibility, Get-ArkanoInstalledPrograms, Resolve-ArkanoDownloadUrl, `
    Get-ArkanoSoftwareSource, Install-ArkanoSoftware
