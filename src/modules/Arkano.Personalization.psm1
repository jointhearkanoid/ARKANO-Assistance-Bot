#Requires -Version 3.0
<#
    ARKANO Assistance Bot for ArkanoidOS, v1.0
    Módulo: Arkano.Personalization
    Modo oscuro/claro, transparencia, color de énfasis, temas oficiales, sugerencias
    de Inicio, fuente del sistema, skins de Rainmeter y alineación de la barra de tareas.
#>

$script:PersonalizeKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'

# Paleta oficial sugerida de ArkanoidOS para el color de énfasis.
$script:AccentPresets = [ordered]@{
    'Azul ArkanoidOS'     = '#0078D4'
    'Cian Esland Valley'  = '#00B7C3'
    'Violeta HELIOS'      = '#8764B8'
    'Rojo Arkano'         = '#E81123'
    'Verde Moments'       = '#10893E'
    'Naranja Rocket'      = '#F7630C'
    'Rosa Neón'           = '#E3008C'
    'Grafito'             = '#4C4A48'
}

function Get-ArkanoAccentPresets { return $script:AccentPresets }

# --- Modo oscuro / claro -----------------------------------------------------
function Set-ArkanoThemeMode {
    param(
        [Parameter(Mandatory = $true)][ValidateSet('Dark', 'Light')][string]$Mode,
        [ValidateSet('Apps', 'System', 'Both')][string]$Scope = 'Both'
    )
    $reason = Test-ArkanoRequirement -MinBuild 14393
    if ($reason) { return New-ArkanoResult -Success $false -Message "El modo oscuro/claro sólo está disponible en ArkanoidOS 10 y 11. $reason" }
    $value = 0; if ($Mode -eq 'Light') { $value = 1 }
    if ($Scope -ne 'System') { Set-ArkanoRegValue -Path $script:PersonalizeKey -Name 'AppsUseLightTheme' -Value $value }
    if ($Scope -ne 'Apps') {
        if ((Get-ArkanoContext).SystemInfo.Build -ge 18362) { Set-ArkanoRegValue -Path $script:PersonalizeKey -Name 'SystemUsesLightTheme' -Value $value }
        else { Write-Arkano 'El modo del sistema (barra de tareas/Inicio) requiere Windows 10 1903 o superior; sólo se cambió el de las apps.' -Type Warning }
    }
    Restart-ArkanoExplorer
    $label = 'oscuro'; if ($Mode -eq 'Light') { $label = 'claro' }
    return New-ArkanoResult -Success $true -Message "Modo $label activado."
}

# --- Transparencia --------------------------------------------------------------
function Set-ArkanoTransparency {
    param([Parameter(Mandatory = $true)][bool]$Enabled)
    $reason = Test-ArkanoRequirement -MinBuild 10240
    if ($reason) { return New-ArkanoResult -Success $false -Message "Esta opción es para ArkanoidOS 10 y 11. $reason" }
    $v = 0; if ($Enabled) { $v = 1 }
    Set-ArkanoRegValue -Path $script:PersonalizeKey -Name 'EnableTransparency' -Value $v
    $state = 'desactivados'; if ($Enabled) { $state = 'activados' }
    return New-ArkanoResult -Success $true -Message "Efectos de transparencia $state."
}

function Get-ArkanoTransparency {
    try { return ([int](Get-ItemProperty -LiteralPath $script:PersonalizeKey -Name EnableTransparency -ErrorAction Stop).EnableTransparency -eq 1) }
    catch { return $true }
}

# --- Color de énfasis ----------------------------------------------------------
function ConvertFrom-ArkanoHexColor {
    param([Parameter(Mandatory = $true)][string]$Hex)
    $h = $Hex.Trim().TrimStart('#')
    if ($h -notmatch '^[0-9a-fA-F]{6}$') { throw "Color inválido: '$Hex'. Usa el formato #RRGGBB (ej.: #0078D4)." }
    return [pscustomobject]@{
        R = [Convert]::ToByte($h.Substring(0, 2), 16)
        G = [Convert]::ToByte($h.Substring(2, 2), 16)
        B = [Convert]::ToByte($h.Substring(4, 2), 16)
    }
}

function Get-ArkanoShade {
    # factor > 0 aclara hacia blanco, < 0 oscurece hacia negro
    param($Color, [double]$Factor)
    $f = { param($c) if ($Factor -ge 0) { [byte][Math]::Round($c + (255 - $c) * $Factor) } else { [byte][Math]::Round($c * (1 + $Factor)) } }
    return [pscustomobject]@{ R = (& $f $Color.R); G = (& $f $Color.G); B = (& $f $Color.B) }
}

function Set-ArkanoAccentColor {
    param(
        [Parameter(Mandatory = $true)][string]$Hex,
        [bool]$ShowOnStartAndTaskbar = $false,
        [bool]$ShowOnTitleBars = $true
    )
    try { $c = ConvertFrom-ArkanoHexColor $Hex } catch { return New-ArkanoResult -Success $false -Message $_.Exception.Message }
    $si = (Get-ArkanoContext).SystemInfo
    # ColorizationColor (ARGB) funciona desde Windows 7 (Aero) hasta Windows 11.
    $argb = [uint32](([uint32]0xC4 -shl 24) -bor ([uint32]$c.R -shl 16) -bor ([uint32]$c.G -shl 8) -bor [uint32]$c.B)
    Set-ArkanoRegValue -Path 'HKCU:\Software\Microsoft\Windows\DWM' -Name 'ColorizationColor' -Value $argb
    Set-ArkanoRegValue -Path 'HKCU:\Software\Microsoft\Windows\DWM' -Name 'ColorizationAfterglow' -Value $argb

    if ($si.Build -ge 10240) {
        # AccentColor usa el orden ABGR.
        $abgr = [uint32](([uint32]0xFF -shl 24) -bor ([uint32]$c.B -shl 16) -bor ([uint32]$c.G -shl 8) -bor [uint32]$c.R)
        $dark = Get-ArkanoShade $c -0.25
        $abgrDark = [uint32](([uint32]0xFF -shl 24) -bor ([uint32]$dark.B -shl 16) -bor ([uint32]$dark.G -shl 8) -bor [uint32]$dark.R)
        Set-ArkanoRegValue -Path 'HKCU:\Software\Microsoft\Windows\DWM' -Name 'AccentColor' -Value $abgr
        Set-ArkanoRegValue -Path 'HKCU:\Software\Microsoft\Windows\DWM' -Name 'ColorPrevalence' -Value ([int]$ShowOnTitleBars)

        # AccentPalette: 8 colores RGBA (3 claros, base, 3 oscuros, complemento)
        $shades = @(0.60, 0.40, 0.20, 0.0, -0.20, -0.40, -0.60, -0.75)
        $palette = New-Object byte[] 32
        for ($i = 0; $i -lt 8; $i++) {
            $s = Get-ArkanoShade $c $shades[$i]
            $palette[$i * 4] = $s.R; $palette[$i * 4 + 1] = $s.G; $palette[$i * 4 + 2] = $s.B; $palette[$i * 4 + 3] = 0
        }
        $accentKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Accent'
        Set-ArkanoRegValue -Path $accentKey -Name 'AccentPalette' -Value $palette -Type Binary
        Set-ArkanoRegValue -Path $accentKey -Name 'AccentColorMenu' -Value $abgr
        Set-ArkanoRegValue -Path $accentKey -Name 'StartColorMenu' -Value $abgrDark
        Set-ArkanoRegValue -Path $script:PersonalizeKey -Name 'ColorPrevalence' -Value ([int]$ShowOnStartAndTaskbar)
        Set-ArkanoRegValue -Path 'HKCU:\Control Panel\Desktop' -Name 'AutoColorization' -Value '0' -Type String
    }
    Restart-ArkanoExplorer
    return New-ArkanoResult -Success $true -Message ("Color de énfasis cambiado a {0}. Si algún elemento no se actualiza, cierra sesión y vuelve a entrar." -f $Hex.ToUpperInvariant())
}

# --- Temas oficiales -------------------------------------------------------------
function Get-ArkanoThemePacks {
    $dir = Join-Path (Get-ArkanoContext).AssetsDir 'themes'
    if (-not (Test-Path -LiteralPath $dir)) { return @() }
    $items = Get-ChildItem -LiteralPath $dir -File | Where-Object { $_.Extension -in '.deskthemepack', '.themepack', '.theme' } | ForEach-Object {
        $display = ($_.BaseName -replace '_', ' ') -replace 'Resurrection OS', 'ArkanoidOS'
        [pscustomobject]@{ Name = $display; Path = $_.FullName; Extension = $_.Extension }
    }
    return @($items)
}

function Install-ArkanoThemePack {
    param([Parameter(Mandatory = $true)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { return New-ArkanoResult -Success $false -Message 'No encontré el archivo del tema.' }
    if ([IO.Path]::GetExtension($Path) -eq '.deskthemepack') {
        $reason = Test-ArkanoRequirement -MinBuild 9200
        if ($reason) { return New-ArkanoResult -Success $false -Message "Los temas .deskthemepack requieren ArkanoidOS 8 o superior. $reason" }
    }
    if ((Get-ArkanoContext).DryRun) { Write-Arkano "[SIMULACIÓN] Se aplicaría el tema $Path" -Type Muted }
    else { Start-Process -FilePath $Path }
    return New-ArkanoResult -Success $true -Message 'Tema enviado a Windows: se abrirá la ventana de Personalización y se aplicará automáticamente.'
}

# --- Sugerencias en Inicio -------------------------------------------------------
function Disable-ArkanoStartSuggestions {
    $reason = Test-ArkanoRequirement -MinBuild 10240
    if ($reason) { return New-ArkanoResult -Success $false -Message "Esta opción es para ArkanoidOS 10 y 11. $reason" }
    $cdm = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'
    foreach ($name in @('SystemPaneSuggestionsEnabled', 'SubscribedContent-338388Enabled', 'SubscribedContent-338389Enabled', 'SubscribedContent-338393Enabled', 'SubscribedContent-353694Enabled', 'SubscribedContent-353696Enabled')) {
        Set-ArkanoRegValue -Path $cdm -Name $name -Value 0
    }
    # Windows 11: recomendaciones de Inicio (consejos, accesos directos, apps nuevas)
    Set-ArkanoRegValue -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -Name 'Start_IrisRecommendations' -Value 0
    return New-ArkanoResult -Success $true -Message "'Mostrar sugerencias ocasionalmente en Inicio' desactivado."
}

# --- Fuente del sistema ------------------------------------------------------------
$script:SegoeFamily = [ordered]@{
    'Segoe UI (TrueType)'                  = 'segoeui.ttf'
    'Segoe UI Black (TrueType)'            = 'seguibl.ttf'
    'Segoe UI Black Italic (TrueType)'     = 'seguibli.ttf'
    'Segoe UI Bold (TrueType)'             = 'segoeuib.ttf'
    'Segoe UI Bold Italic (TrueType)'      = 'segoeuiz.ttf'
    'Segoe UI Italic (TrueType)'           = 'segoeuii.ttf'
    'Segoe UI Light (TrueType)'            = 'segoeuil.ttf'
    'Segoe UI Light Italic (TrueType)'     = 'seguili.ttf'
    'Segoe UI Semibold (TrueType)'         = 'seguisb.ttf'
    'Segoe UI Semibold Italic (TrueType)'  = 'seguisbi.ttf'
    'Segoe UI Semilight (TrueType)'        = 'segoeuisl.ttf'
    'Segoe UI Semilight Italic (TrueType)' = 'seguisli.ttf'
}

function Get-ArkanoInstalledFonts {
    try {
        Add-Type -AssemblyName System.Drawing -ErrorAction Stop
        $collection = New-Object System.Drawing.Text.InstalledFontCollection
        return @($collection.Families | ForEach-Object { $_.Name } | Sort-Object -Unique)
    } catch { return @() }
}

function Set-ArkanoSystemFont {
    param([string]$FontName, [switch]$RestoreDefault)
    $fontsKey = 'HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts'
    $substKey = 'HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion\FontSubstitutes'
    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add("[$fontsKey]")
    if ($RestoreDefault) {
        $fontsDir = Join-Path $env:SystemRoot 'Fonts'
        foreach ($k in $script:SegoeFamily.Keys) {
            if (Test-Path -LiteralPath (Join-Path $fontsDir $script:SegoeFamily[$k])) { $lines.Add(('"{0}"="{1}"' -f $k, $script:SegoeFamily[$k])) }
        }
        $lines.Add(''); $lines.Add("[$substKey]"); $lines.Add('"Segoe UI"=-')
        $desc = 'Restaurar la fuente predeterminada (Segoe UI)'
    } else {
        if (-not $FontName) { return New-ArkanoResult -Success $false -Message 'Debes indicar el nombre de una fuente.' }
        $installed = Get-ArkanoInstalledFonts
        if ($installed.Count -gt 0 -and ($installed -notcontains $FontName)) {
            return New-ArkanoResult -Success $false -Message "La fuente '$FontName' no está instalada. Instálala primero (clic derecho en el archivo .ttf > Instalar para todos los usuarios)."
        }
        foreach ($k in $script:SegoeFamily.Keys) { $lines.Add(('"{0}"=""' -f $k)) }
        $lines.Add(''); $lines.Add("[$substKey]"); $lines.Add(('"Segoe UI"="{0}"' -f $FontName.Replace('"', '')))
        $desc = "Cambiar la fuente del sistema a $FontName"
    }
    $r = Invoke-ArkanoRegContent -Lines $lines.ToArray() -Id 'system-font' -Description $desc
    if (-not $r.Success) { return $r }
    return New-ArkanoResult -Success $true -RebootRequired $true -Message "${desc}: listo. Cierra sesión o reinicia para ver el cambio."
}

# --- Rainmeter ----------------------------------------------------------------------
function Get-ArkanoRainmeterPath {
    $candidates = @()
    $reg = Get-ArkanoRegistryString 'HKLM:\SOFTWARE\WOW6432Node\Rainmeter' '(default)'
    if (-not $reg) { $reg = Get-ArkanoRegistryString 'HKLM:\SOFTWARE\Rainmeter' '(default)' }
    if ($reg) { $candidates += $reg }
    $candidates += (Expand-ArkanoPath '%ProgramW6432%\Rainmeter'), (Join-Path ${env:ProgramFiles(x86)} 'Rainmeter')
    foreach ($c in $candidates) {
        if ($c -and (Test-Path -LiteralPath (Join-Path $c 'Rainmeter.exe'))) { return $c }
    }
    return $null
}

function Get-ArkanoRainmeterSkins {
    $dir = Join-Path (Get-ArkanoContext).AssetsDir 'rainmeter_skins'
    if (-not (Test-Path -LiteralPath $dir)) { return @() }
    return @(Get-ChildItem -LiteralPath $dir -Filter '*.rmskin' -File | ForEach-Object { [pscustomobject]@{ Name = $_.BaseName; Path = $_.FullName } })
}

function Install-ArkanoRainmeterSkin {
    param([Parameter(Mandatory = $true)][string]$Path)
    $rm = Get-ArkanoRainmeterPath
    if (-not $rm) { return New-ArkanoResult -Success $false -Message 'Rainmeter no está instalado. Instálalo primero desde el menú "Descarga / Instalación de programas".' }
    if (-not (Test-Path -LiteralPath $Path) -or [IO.Path]::GetExtension($Path) -ne '.rmskin') {
        return New-ArkanoResult -Success $false -Message 'El archivo indicado no existe o no es un paquete .rmskin.'
    }
    $installer = Join-Path $rm 'SkinInstaller.exe'
    if ((Get-ArkanoContext).DryRun) { Write-Arkano "[SIMULACIÓN] Se ejecutaría $installer `"$Path`"" -Type Muted }
    else { Start-Process -FilePath $installer -ArgumentList ('"{0}"' -f $Path) -Wait }
    return New-ArkanoResult -Success $true -Message 'Se abrió el instalador de skins de Rainmeter. Sigue sus indicaciones para terminar.'
}

# --- Barra de tareas (Windows 11) ---------------------------------------------------
function Set-ArkanoTaskbarAlignment {
    param([Parameter(Mandatory = $true)][ValidateSet('Left', 'Center')][string]$Alignment)
    $reason = Test-ArkanoRequirement -MinBuild 22000
    if ($reason) { return New-ArkanoResult -Success $false -Message "Esta opción es sólo para ArkanoidOS 11. $reason" }
    $v = 1; if ($Alignment -eq 'Left') { $v = 0 }
    Set-ArkanoRegValue -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -Name 'TaskbarAl' -Value $v
    $txt = 'centro'; if ($Alignment -eq 'Left') { $txt = 'izquierda' }
    return New-ArkanoResult -Success $true -Message "Elementos de la barra de tareas alineados a la $txt."
}

Export-ModuleMember -Function Get-ArkanoAccentPresets, Set-ArkanoThemeMode, Set-ArkanoTransparency, Get-ArkanoTransparency, `
    Set-ArkanoAccentColor, Get-ArkanoThemePacks, Install-ArkanoThemePack, Disable-ArkanoStartSuggestions, `
    Get-ArkanoInstalledFonts, Set-ArkanoSystemFont, Get-ArkanoRainmeterPath, Get-ArkanoRainmeterSkins, `
    Install-ArkanoRainmeterSkin, Set-ArkanoTaskbarAlignment
