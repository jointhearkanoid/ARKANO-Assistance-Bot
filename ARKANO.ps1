#Requires -Version 3.0
<#
.SYNOPSIS
    ARKANO Assistance Bot for ArkanoidOS, v1.0

.DESCRIPTION
    Bot de asistencia de ArkanoidOS: instalación de programas, personalización,
    optimización (con copia de seguridad automática del Registro), caja de
    herramientas y protección del sistema.

    Sin parámetros abre el menú interactivo. Los parámetros permiten usarlo de
    forma desatendida (scripts de post-instalación de ArkanoidOS o la futura GUI).

.PARAMETER DryRun
    Modo simulación: muestra lo que se haría sin cambiar nada en el sistema.

.PARAMETER Install
    Ids de programas a instalar sin menú (ver -ListSoftware). Ej.: -Install chrome,vlc,7zip

.PARAMETER Tweak
    Ids de ajustes de optimización a aplicar sin menú (ver -ListTweaks).

.PARAMETER TweakMode
    Full (predeterminado): aplica los .reg completos. Recommended: omite las entradas marcadas como delicadas y los extras opcionales.

.PARAMETER CreateRestorePoint
    Crea un punto de restauración con esta descripción (activa antes la Protección si hace falta).

.EXAMPLE
    .\ARKANO.ps1
.EXAMPLE
    .\ARKANO.ps1 -DryRun
.EXAMPLE
    .\ARKANO.ps1 -CreateRestorePoint "Antes de ARKANO" -Install firefox,vlc -Tweak games-priority,gamedvr-off
#>
[CmdletBinding()]
param(
    [switch]$DryRun,
    [string[]]$Install,
    [string[]]$Tweak,
    [ValidateSet("Full", "Recommended")][string]$TweakMode = "Full",
    [string]$CreateRestorePoint,
    [switch]$ListSoftware,
    [switch]$ListTweaks,
    [switch]$NoWelcome,
    [switch]$NoElevate
)

$ErrorActionPreference = 'Continue'
$root = $PSScriptRoot
if (-not $root) { $root = Split-Path -Parent $MyInvocation.MyCommand.Path }

# --- Ventana -------------------------------------------------------------------
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch { }

function Test-IsAdmin {
    $p = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
    return $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

$isAdmin = Test-IsAdmin
$baseTitle = 'ARKANO Assistance Bot for ArkanoidOS, v1.0'
try {
    if ($isAdmin) { $Host.UI.RawUI.WindowTitle = "Administrador: $baseTitle" }
    else { $Host.UI.RawUI.WindowTitle = "[No Administrador] $baseTitle" }
} catch { }

# --- Elevación -----------------------------------------------------------------
$isListing = $ListSoftware -or $ListTweaks
if (-not $isAdmin -and -not $DryRun -and -not $isListing) {
    if (-not $NoElevate) {
        Write-Host 'ARKANO > ' -ForegroundColor Cyan -NoNewline
        Write-Host 'Necesito privilegios de Administrador para hacer cambios en el sistema. Voy a pedírtelos...'
        $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"{0}"' -f $MyInvocation.MyCommand.Path))
        foreach ($key in $PSBoundParameters.Keys) {
            $val = $PSBoundParameters[$key]
            if ($val -is [switch]) { if ($val) { $argList += "-$key" } }
            elseif ($val -is [array]) { $argList += "-$key"; $argList += ('"{0}"' -f ($val -join ',')) }
            else { $argList += "-$key"; $argList += ('"{0}"' -f $val) }
        }
        try {
            Start-Process -FilePath (Get-Process -Id $PID).Path -ArgumentList $argList -Verb RunAs -ErrorAction Stop | Out-Null
            exit 0
        } catch { }
    }
    Write-Host ''
    Write-Host '¡Oh no! Algo ha pasado. :(' -ForegroundColor Red
    Write-Host 'No me has ejecutado con privilegios de Administrador, y muchas de las cosas que hago'
    Write-Host 'requieren cambios en el sistema que necesitan tu aprobación.'
    Write-Host "Cierra esta ventana y ejecútame de nuevo con clic derecho > 'Ejecutar como administrador'"
    Write-Host '(o usa ARKANO.cmd, que lo pide automáticamente). También puedes probarme con -DryRun.'
    Write-Host ''
    Write-Host 'Presiona cualquier tecla para salir...' -ForegroundColor Yellow
    try { $null = $Host.UI.RawUI.ReadKey('NoEcho,IncludeKeyDown') } catch { }
    exit 1
}

# --- Requisitos ----------------------------------------------------------------
if ($PSVersionTable.PSVersion.Major -lt 3) {
    Write-Host 'ARKANO necesita PowerShell 3.0 o superior (recomendado: Windows Management Framework 5.1).' -ForegroundColor Red
    exit 1
}

# --- Carga de módulos ----------------------------------------------------------
$moduleDir = Join-Path $root 'src\modules'
# Quitar la marca "descargado de Internet" (Mark of the Web) para que los módulos carguen.
if (Get-Command Unblock-File -ErrorAction SilentlyContinue) {
    Get-ChildItem -LiteralPath $root -Recurse -File -Include *.ps1, *.psm1, *.json, *.reg -ErrorAction SilentlyContinue |
        Unblock-File -ErrorAction SilentlyContinue
}
$modules = 'Arkano.Core', 'Arkano.Registry', 'Arkano.Software', 'Arkano.Optimization',
           'Arkano.Personalization', 'Arkano.Toolbox', 'Arkano.SystemProtection', 'Arkano.Menu'
foreach ($m in $modules) {
    try { Import-Module (Join-Path $moduleDir "$m.psm1") -Force -Global -DisableNameChecking -ErrorAction Stop }
    catch {
        Write-Host "No pude cargar el módulo $m : $($_.Exception.Message)" -ForegroundColor Red
        Write-Host 'Verifica que la carpeta src\modules esté completa.' -ForegroundColor Red
        exit 1
    }
}

Initialize-Arkano -Root $root -DryRun:$DryRun

# --- Modo desatendido ------------------------------------------------------------
if ($ListSoftware) {
    Get-ArkanoSoftwareCatalog | ForEach-Object {
        [pscustomobject]@{ Id = $_.id; Programa = $_.name; Compatible = -not (Test-ArkanoSoftwareCompatibility -Item $_); Instalado = Test-ArkanoSoftwareInstalled -Item $_ }
    } | Format-Table -AutoSize
    exit 0
}
if ($ListTweaks) {
    Get-ArkanoTweakCatalog | ForEach-Object {
        [pscustomobject]@{ Id = $_.id; Riesgo = $_.risk; Compatible = -not (Test-ArkanoTweakCompatibility -Tweak $_); Ajuste = $_.name }
    } | Format-Table -AutoSize
    exit 0
}

$unattended = $Install -or $Tweak -or $CreateRestorePoint
if ($unattended) {
    $failures = 0
    $Install = @($Install | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
    $Tweak = @($Tweak | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
    if ($CreateRestorePoint) {
        $st = Get-ArkanoSystemProtectionStatus
        if (-not $st.Enabled) { Write-ArkanoResult (Enable-ArkanoSystemProtection) }
        $r = New-ArkanoRestorePoint -Description $CreateRestorePoint; Write-ArkanoResult $r
        if (-not $r.Success) { $failures++ }
    }
    foreach ($id in $Install) {
        try { $r = Install-ArkanoSoftware -Id $id.Trim() } catch { $r = New-ArkanoResult -Success $false -Message $_.Exception.Message }
        Write-ArkanoResult $r; if (-not $r.Success) { $failures++ }
    }
    foreach ($id in $Tweak) {
        try { $r = Invoke-ArkanoTweak -Id $id.Trim() -Mode $TweakMode } catch { $r = New-ArkanoResult -Success $false -Message $_.Exception.Message }
        Write-ArkanoResult $r; if (-not $r.Success) { $failures++ }
    }
    Write-ArkanoLog "Ejecución desatendida terminada con $failures error(es)."
    exit $failures
}

# --- Sistema de esta rama (src\data\target.json) ---------------------------------
$target = (Get-ArkanoContext).Target
$family = (Get-ArkanoContext).SystemInfo.Family
if ($target -and $family -ne $target.system) {
    Write-Arkano "Esta edición del bot es para $($target.name), pero este equipo tiene $((Get-ArkanoContext).SystemInfo.ProductName)." -Type Warning
    if ('7', '8.1', '10', '11' -contains $family) {
        Write-Host "    La edición para tu sistema está en: https://github.com/jointhearkanoid/ARKANO-Assistance-Bot/tree/arkano-windows-$family"
    }
    if (-not (Read-ArkanoYesNo '¿Quieres continuar de todos modos?' -Default $false)) { exit 1 }
}

# --- Modo interactivo ------------------------------------------------------------
Start-ArkanoInteractive -NoWelcome:$NoWelcome
