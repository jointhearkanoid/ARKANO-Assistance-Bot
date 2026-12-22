#Requires -Version 3.0
<#
    ARKANO Assistance Bot for ArkanoidOS, v1.0
    Módulo: Arkano.Menu
    Interfaz de consola: menús y conversaciones del bot. Toda la lógica vive en
    los demás módulos; aquí sólo se piden datos al usuario y se muestran resultados.
#>

# Activa las secuencias ANSI (color de 24 bits) en la consola de Windows 10/11. Devuelve $true si están disponibles.
$script:VtEnabled = $null
function Enable-ArkanoVirtualTerminal {
    if ($null -ne $script:VtEnabled) { return $script:VtEnabled }
    $script:VtEnabled = $false
    try {
        if ($Host.Name -ne 'ConsoleHost') { return $false }
        if ([Console]::IsOutputRedirected) { return $false }
        if ((Get-ArkanoContext).SystemInfo.Build -lt 10586) { return $false }
        if (-not ('ArkanoNative.Console' -as [type])) {
            Add-Type -Namespace ArkanoNative -Name Console -MemberDefinition @'
[DllImport("kernel32.dll", SetLastError = true)] public static extern IntPtr GetStdHandle(int nStdHandle);
[DllImport("kernel32.dll", SetLastError = true)] public static extern bool GetConsoleMode(IntPtr hConsoleHandle, out uint lpMode);
[DllImport("kernel32.dll", SetLastError = true)] public static extern bool SetConsoleMode(IntPtr hConsoleHandle, uint dwMode);
'@ -ErrorAction Stop
        }
        $handle = [ArkanoNative.Console]::GetStdHandle(-11)   # STD_OUTPUT_HANDLE
        $mode = [uint32]0
        if (-not [ArkanoNative.Console]::GetConsoleMode($handle, [ref]$mode)) { return $false }
        $script:VtEnabled = [ArkanoNative.Console]::SetConsoleMode($handle, ($mode -bor 0x0004))   # ENABLE_VIRTUAL_TERMINAL_PROCESSING
    } catch { $script:VtEnabled = $false }
    return $script:VtEnabled
}

# Logotipo de ARKANO, convertido pÃ­xel a pÃ­xel del logotipo oficial (medios bloques: cada carÃ¡cter
# representa 2 pÃ­xeles verticales). Degradado vertical del original: #0226EE (arriba) -> #4701FA (abajo).
$script:LogoLarge = @(
        '    ▀███████▄     ██████████████  ████       ▄██▀   ████████     ███████     ███ ▀█████████████▄',
        '    ▄███▀▀███     ███▀▀▀▀▀▀▀▀███  ███▀     ▄██▀     ███▀▀███▄     ██▀▀██▄   ███   ███▀▀▀▀▀▀▀▀██▀',
        '   ▄██▀   ▀███    ███▄▄▄▄▄▄▄▄██▀  ███ ███████▀    ▄██▀    ███    ███  ███   ███  ▄██▀       ███',
        ' ▄███      ███   ███▀██████████  ▄███▀▀▀▀▀███    ███▀     ████   ███  ▀███ ███▀  ███       ▄███',
        '▄███▄▄▄▄▄▄ ███   ███       ███▀  ███      ███▄  ███▄▄▄▄▄▄▄ ███  ███    ███▄███  ▄███▄▄▄▄▄▄▄███',
        '██████████ ███  ███        ███  ▄██▀       ███ ▄█████████████   ███    ▀█████▀  ▀████████████▀'
)
$script:LogoCompact = @(
        '    ███████     ████████████  ███      ▄██▀  ▀██████▄    ██████    ███ ▀████████████',
        '   ▄██▀ ▀███    ██       ███  ███    ▄██▀    ▄██  ███    ▄██ ███  ▄██  ▄██       ██',
        '  ███    ███   ███▄████████  ▄██▀██████    ▄██▀    ███   ██▀ ▀██  ███  ███      ███',
        '▄███▄▄▄▄▄ ███  ██▀▀▀▀▀▀▀███  ███     ██▄  ███▄▄▄▄▄ ███  ███   ███▄██  ▄██▄▄▄▄▄▄▄██▀',
        '█████████▄██  ███       ██  ▄██      ▀██ ▄████████████  ██▀   ▀█████  ▀██████████▀'
)

function Show-ArkanoLogo {
    $width = Get-ArkanoConsoleWidth
    $lines = $script:LogoLarge
    if ($width -lt 98) { $lines = $script:LogoCompact }
    $artWidth = ($lines | Measure-Object -Property Length -Maximum).Maximum
    $padLen = [Math]::Max(0, [int](($width - $artWidth) / 2))
    $pad = ' ' * $padLen
    $subtitle = 'Assistance Bot for ArkanoidOS'
    $subPad = ' ' * ($padLen + [Math]::Max(0, [int](($artWidth - $subtitle.Length) / 2)))
    $from = @(0x02, 0x26, 0xEE)
    $to   = @(0x47, 0x01, 0xFA)
    Write-Host ''
    if (Enable-ArkanoVirtualTerminal) {
        $esc = [char]27
        for ($r = 0; $r -lt $lines.Count; $r++) {
            $t = $r / [Math]::Max(1, $lines.Count - 1)
            $rgb = for ($c = 0; $c -lt 3; $c++) { [int]($from[$c] + ($to[$c] - $from[$c]) * $t) }
            [Console]::WriteLine(('{0}{1}[38;2;{2};{3};{4}m{5}{1}[0m' -f $pad, $esc, $rgb[0], $rgb[1], $rgb[2], $lines[$r]))
        }
        [Console]::WriteLine(('{0}{1}[1;97m{2}{1}[0m' -f $subPad, $esc, $subtitle))
    } else {
        # Consolas sin color de 24 bits (Windows 7/8.1): azul de la paleta de 16 colores.
        foreach ($l in $lines) { Write-Host ($pad + $l) -ForegroundColor Blue }
        Write-Host ($subPad + $subtitle) -ForegroundColor White
    }
    Write-Host ''
}

function Show-ArkanoWelcome {
    Show-ArkanoHeader 'BIENVENIDO AL ARKANO ASSISTANCE BOT FOR ArkanoidOS, v1.0'
    Write-Arkano '¡Hola! Te doy la bienvenida. Soy ARKANO, el bot automatizado oficial de ArkanoidOS,' -Type Bot
    Write-Host '         y estoy aquí para ayudarte a dar tus primeros pasos con ArkanoidOS, o ayudarte mientras lo usas.'
    Write-Host ''
    Write-Host 'Esto es de lo que soy capaz:'
    Write-Host ' - Descargar e instalar automáticamente el software y los programas que usas.'
    Write-Host ' - Configurar por ti perfiles de personalización, para hacer tu sistema más único.'
    Write-Host ' - Optimizar el sistema para desbloquear su potencial (siempre con copia de seguridad).'
    Write-Host ' - Darte acceso rápido a herramientas de mantenimiento y reparación.'
    Write-Host ''
    Write-Arkano 'Antes de optimizar, te recomiendo usar la opción 5 del menú principal para activar la' -Type Warning
    Write-Host '    Protección del sistema y crear un punto de restauración, por si algo no sale como esperabas.'
    Write-Host ''
    Write-Arkano ('Tu sistema: ' + (Get-ArkanoSystemSummary)) -Type Muted
    $ctx = Get-ArkanoContext
    if ($ctx.Target) { Write-Arkano ('Esta edición del bot es para ' + $ctx.Target.name + '.') -Type Muted }
    if (-not $ctx.SystemInfo.IsArkanoidOS) {
        Write-Arkano 'No detecté ArkanoidOS en este equipo. Puedo funcionar igual, pero algunas opciones están pensadas para ArkanoidOS.' -Type Muted
    }
    if ($ctx.DryRun) { Write-Arkano 'MODO SIMULACIÓN ACTIVO: no se realizará ningún cambio real en el sistema.' -Type Warning }
    Write-Host ''
}

function Show-ArkanoGoodbye {
    Write-Host ''
    Write-Arkano "¡Nos vemos! Si me necesitas de nuevo, me encontrarás en el Menú Extendido de ArkanoidOS, en la opción 'Iniciar ARKANO Assistance Bot'." -Type Bot
    Write-Arkano ("Registro de esta sesión: {0}" -f (Get-ArkanoContext).LogFile) -Type Muted
    Start-Sleep -Seconds 2
}

function Show-ArkanoResultAndWait {
    param($Result)
    Write-Host ''
    if ($Result) {
        Write-ArkanoResult $Result
        $manual = $null
        if ($Result.Data -is [hashtable] -and $Result.Data.ContainsKey('ManualUrl')) { $manual = $Result.Data.ManualUrl }
        if ($manual) { Open-ArkanoUrl $manual }
    }
    Wait-ArkanoKey
}

# Ofrece crear un punto de restauración antes del primer cambio importante de la sesión.
function Request-ArkanoSafetyRestorePoint {
    $ctx = Get-ArkanoContext
    if ($ctx.RestorePointAsked -or $ctx.DryRun) { return }
    $ctx.RestorePointAsked = $true
    $status = Get-ArkanoSystemProtectionStatus
    if (-not $status.Enabled) {
        Write-Arkano 'La Protección del sistema está desactivada, así que no podrías volver atrás con Restaurar sistema.' -Type Warning
        if (Read-ArkanoYesNo '¿Quieres que la active ahora y cree un punto de restauración antes de continuar?' -Default $true) {
            Write-ArkanoResult (Enable-ArkanoSystemProtection)
            $status = Get-ArkanoSystemProtectionStatus
        } else { return }
    }
    if ($status.Enabled -and (Read-ArkanoYesNo '¿Creo un punto de restauración antes de aplicar cambios? (recomendado)' -Default $true)) {
        Write-ArkanoResult (New-ArkanoRestorePoint -Description ('ARKANO - antes de cambios ' + (Get-Date -Format 'yyyy-MM-dd HH:mm')))
    }
}

# ============================================================================
# 1. Descarga / Instalación de programas
# ============================================================================
function Invoke-ArkanoSoftwareFlow {
    param([Parameter(Mandatory = $true)]$Item, [switch]$NoConfirm)
    $si = (Get-ArkanoContext).SystemInfo
    Write-Host ''
    Show-ArkanoSeparator
    Write-Arkano $Item.name -Type Step
    $notes = Get-ArkanoProperty $Item 'notes'
    if ($notes) { Write-Arkano $notes -Type Muted }

    $reason = Test-ArkanoSoftwareCompatibility -Item $Item
    if ($reason) { Write-Arkano "Lo siento, no puedo instalar $($Item.name) en tu sistema. $reason" -Type Error; return $null }

    $tiers = @(Get-ArkanoProperty $Item 'recommendedTiers') | Where-Object { $_ }
    if ($tiers.Count -gt 0 -and ($tiers -notcontains $si.ArkanoidTier)) {
        Write-Arkano ("Esta opción está recomendada sólo para ArkanoidOS {0}. En otras ediciones puede consumir más recursos de los esperados." -f ($tiers -join ' y ')) -Type Warning
        if (-not (Read-ArkanoYesNo '¿Quieres instalarlo de todos modos?' -Default $false)) { return $null }
    }
    if (Test-ArkanoSoftwareInstalled -Item $Item) {
        Write-Arkano "$($Item.name) ya está instalado en tu equipo." -Type Muted
        if (-not (Read-ArkanoYesNo '¿Quieres reinstalarlo o actualizarlo?' -Default $false)) { return $null }
    } elseif (-not $NoConfirm) {
        if (-not (Read-ArkanoYesNo "¿Deseas descargar e instalar $($Item.name)?" -Default $true)) {
            Write-Arkano 'De acuerdo. Si cambias de opinión, vuelve a elegir esta opción cuando quieras.' -Type Bot
            return $null
        }
    }
    return Install-ArkanoSoftware -Id $Item.id
}

function Show-ArkanoSoftwareMenu {
    while ($true) {
        $catalog = @(Get-ArkanoSoftwareCatalog)
        $installed = Get-ArkanoInstalledPrograms
        $items = foreach ($s in $catalog) {
            $tag = ''; $note = ''
            if (Test-ArkanoSoftwareInstalled -Item $s -InstalledPrograms $installed) { $tag = '[Instalado]' }
            $reason = Test-ArkanoSoftwareCompatibility -Item $s
            if ($reason) { $note = 'No disponible en este equipo.' }
            elseif (@(Get-ArkanoProperty $s 'recommendedTiers') -contains 'VIP') { $note = 'Recomendado para ArkanoidOS + (Plus) y VIP.' }
            @{ Label = "Descargar / instalar $($s.name)"; Tag = $tag; Note = $note }
        }
        $choice = Show-ArkanoMenu -Title 'DESCARGA E INSTALACIÓN DE SOFTWARE O PROGRAMAS' -Items @($items) `
            -ExtraKeys @{ 'M' = 'Instalar varios programas a la vez' } -BackLabel 'Regresar al menú principal'
        if ($choice -eq '0') { return }
        if ($choice -ieq 'M') {
            $nums = Read-ArkanoMultiChoice -Prompt 'Escribe los números de los programas (ej.: 1,4,6-8)' -Max $catalog.Count
            if ($nums.Count -eq 0) { continue }
            Write-Arkano ('Instalaré: ' + (($nums | ForEach-Object { $catalog[$_ - 1].name }) -join ', ')) -Type Bot
            if (-not (Read-ArkanoYesNo '¿Continuar?' -Default $true)) { continue }
            $summary = foreach ($n in $nums) {
                $r = Invoke-ArkanoSoftwareFlow -Item $catalog[$n - 1] -NoConfirm
                if ($r) { Write-ArkanoResult $r; [pscustomobject]@{ Programa = $catalog[$n - 1].name; Resultado = $(if ($r.Success) { 'OK' } else { 'Error' }) } }
            }
            Write-Host ''; Show-ArkanoHeader 'RESUMEN'; $summary | Format-Table -AutoSize | Out-Host
            Wait-ArkanoKey
            continue
        }
        $r = Invoke-ArkanoSoftwareFlow -Item $catalog[[int]$choice - 1]
        Show-ArkanoResultAndWait $r
    }
}

# ============================================================================
# 2. Personalización
# ============================================================================
function Show-ArkanoPersonalizationMenu {
    while ($true) {
        $items = @(
            @{ Label = 'Activar el modo oscuro o claro para todas las aplicaciones (sólo ArkanoidOS 10 y 11)'; MinBuild = 10240 },
            @{ Label = 'Activar / desactivar los efectos de transparencia'; MinBuild = 10240 },
            'Cambiar el color de énfasis del sistema',
            @{ Label = 'Aplicar los temas para Windows oficiales de ArkanoidOS'; MinBuild = 9200 },
            @{ Label = 'Desactivar "Mostrar sugerencias ocasionalmente en Inicio"'; MinBuild = 10240 },
            'Cambiar la fuente del sistema',
            'Instalar skin de Rainmeter (sólo si tienes Rainmeter instalado)',
            @{ Label = 'Cambiar la alineación de la barra de tareas (sólo ArkanoidOS 11)'; MinBuild = 22000 }
        )
        $choice = Show-ArkanoMenu -Title 'CONFIGURAR EL ASPECTO / PERSONALIZACIÓN DEL SISTEMA' -Items $items -BackLabel 'Regresar al menú principal'
        $r = $null
        switch ($choice) {
            '0' { return }
            '1' {
                $m = Read-ArkanoChoice -Prompt '¿Qué modo prefieres? [O] Oscuro / [C] Claro' -Valid @('O', 'C')
                $s = Read-ArkanoChoice -Prompt '¿Dónde aplicarlo? [T] Apps y sistema / [A] Sólo apps / [S] Sólo sistema (barra de tareas e Inicio)' -Valid @('T', 'A', 'S')
                $mode = 'Dark'; if ($m -eq 'C') { $mode = 'Light' }
                $scope = @{ 'T' = 'Both'; 'A' = 'Apps'; 'S' = 'System' }[$s]
                $r = Set-ArkanoThemeMode -Mode $mode -Scope $scope
            }
            '2' {
                $on = Get-ArkanoTransparency
                $txt = 'desactivados'; if ($on) { $txt = 'activados' }
                Write-Arkano "Ahora mismo los efectos de transparencia están $txt." -Type Bot
                $verb = 'activarlos'; if ($on) { $verb = 'desactivarlos' }
                if (Read-ArkanoYesNo "¿Quieres $verb?" -Default $true) { $r = Set-ArkanoTransparency -Enabled (-not $on) }
            }
            '3' {
                $presets = Get-ArkanoAccentPresets
                $names = @($presets.Keys)
                Write-Host ''
                for ($i = 0; $i -lt $names.Count; $i++) { Write-Host ('  {0}. {1} ({2})' -f ($i + 1), $names[$i], $presets[$names[$i]]) }
                Write-Host '  P. Personalizado (escribe un color #RRGGBB)'
                $valid = @(1..$names.Count | ForEach-Object { [string]$_ }) + 'P'
                $c = Read-ArkanoChoice -Prompt 'Elige un color' -Valid $valid
                if ($c -eq 'P') { $hex = Read-Host 'Escribe el color en formato #RRGGBB (ej.: #0078D4)' } else { $hex = $presets[$names[[int]$c - 1]] }
                $taskbar = Read-ArkanoYesNo '¿Mostrar el color en Inicio y la barra de tareas?' -Default $false
                $titles = Read-ArkanoYesNo '¿Mostrar el color en las barras de título de las ventanas?' -Default $true
                $r = Set-ArkanoAccentColor -Hex $hex -ShowOnStartAndTaskbar $taskbar -ShowOnTitleBars $titles
            }
            '4' {
                $packs = @(Get-ArkanoThemePacks)
                if ($packs.Count -eq 0) { $r = New-ArkanoResult -Success $false -Message 'No encontré temas en src\assets\themes.'; break }
                Write-Host ''
                for ($i = 0; $i -lt $packs.Count; $i++) { Write-Host ('  {0}. {1}' -f ($i + 1), $packs[$i].Name) }
                $c = Read-ArkanoChoice -Prompt 'Elige el tema (0 para cancelar)' -Valid (@('0') + @(1..$packs.Count | ForEach-Object { [string]$_ }))
                if ($c -ne '0') { $r = Install-ArkanoThemePack -Path $packs[[int]$c - 1].Path }
            }
            '5' { if (Read-ArkanoYesNo '¿Desactivo las sugerencias y recomendaciones del menú Inicio?' -Default $true) { $r = Disable-ArkanoStartSuggestions } }
            '6' {
                Write-Arkano 'Puedo cambiar la fuente de la interfaz de Windows (Segoe UI) por otra fuente instalada.' -Type Bot
                Write-Arkano 'Se guarda una copia de seguridad y puedes volver a la fuente original desde aquí mismo.' -Type Muted
                $c = Read-ArkanoChoice -Prompt '[C] Cambiar fuente / [R] Restaurar la fuente predeterminada / [L] Ver fuentes instaladas / [0] Cancelar' -Valid @('C', 'R', 'L', '0')
                if ($c -eq 'L') { Get-ArkanoInstalledFonts | Format-Wide -Column 3 -Property { $_ } | Out-Host; $c = Read-ArkanoChoice -Prompt '[C] Cambiar fuente / [0] Cancelar' -Valid @('C', '0') }
                if ($c -eq 'C') {
                    $font = (Read-Host 'Escribe el nombre exacto de la fuente (ej.: Bahnschrift)').Trim()
                    if ($font -and (Read-ArkanoYesNo "¿Cambiar la fuente del sistema a '$font'?" -Default $true)) { $r = Set-ArkanoSystemFont -FontName $font }
                } elseif ($c -eq 'R') { $r = Set-ArkanoSystemFont -RestoreDefault }
            }
            '7' {
                if (-not (Get-ArkanoRainmeterPath)) { $r = New-ArkanoResult -Success $false -Message 'Rainmeter no está instalado. Instálalo primero desde "Descarga / Instalación de programas".'; break }
                $skins = @(Get-ArkanoRainmeterSkins)
                Write-Host ''
                for ($i = 0; $i -lt $skins.Count; $i++) { Write-Host ('  {0}. {1}' -f ($i + 1), $skins[$i].Name) }
                Write-Host '  R. Usar otro archivo .rmskin (escribir la ruta)'
                $validSkins = @('0', 'R')
                if ($skins.Count -gt 0) { $validSkins += @(1..$skins.Count | ForEach-Object { [string]$_ }) }
                else { Write-Arkano 'No hay skins incluidos en src\assets\rainmeter_skins; puedes indicar la ruta de uno.' -Type Muted }
                $c = Read-ArkanoChoice -Prompt 'Elige un skin (0 para cancelar)' -Valid $validSkins
                if ($c -eq 'R') { $path = (Read-Host 'Ruta completa del archivo .rmskin').Trim().Trim('"'); $r = Install-ArkanoRainmeterSkin -Path $path }
                elseif ($c -ne '0') { $r = Install-ArkanoRainmeterSkin -Path $skins[[int]$c - 1].Path }
            }
            '8' {
                $c = Read-ArkanoChoice -Prompt '[I] Izquierda / [C] Centro' -Valid @('I', 'C')
                $al = 'Center'; if ($c -eq 'I') { $al = 'Left' }
                $r = Set-ArkanoTaskbarAlignment -Alignment $al
            }
        }
        if ($r) { Show-ArkanoResultAndWait $r }
    }
}

# ============================================================================
# 3. Optimización
# ============================================================================
function Invoke-ArkanoStartupManager {
    $entries = @(Get-ArkanoStartupEntries)
    if ($entries.Count -eq 0) { Write-Arkano 'No encontré programas de inicio registrados.' -Type Muted; return }
    while ($true) {
        Write-Host ''
        Show-ArkanoHeader 'ADMINISTRADOR DE PROGRAMAS DE INICIO'
        for ($i = 0; $i -lt $entries.Count; $i++) {
            $e = $entries[$i]
            $state = '[Activado]  '; $color = 'Green'
            if (-not $e.Enabled) { $state = '[Desactivado]'; $color = 'DarkGray' }
            Write-Host ('{0,3}. ' -f ($i + 1)) -NoNewline -ForegroundColor Cyan
            Write-Host $state -NoNewline -ForegroundColor $color
            Write-Host (' {0}  ({1})' -f $e.Name, $e.Scope)
        }
        $nums = Read-ArkanoMultiChoice -Prompt 'Números de los programas a activar/desactivar (Enter para terminar)' -Max $entries.Count
        if ($nums.Count -eq 0) { return }
        foreach ($n in $nums) {
            $e = $entries[$n - 1]
            Set-ArkanoStartupEntryState -Entry $e -Enabled (-not $e.Enabled)
            $e.Enabled = -not $e.Enabled
        }
        Write-Arkano 'Cambios guardados. Se aplicarán en el próximo inicio de sesión.' -Type Success
    }
}

function Invoke-ArkanoBloatRemoval {
    $apps = @(Get-ArkanoBloatApps)
    if ($apps.Count -eq 0) { Write-Arkano 'No encontré apps preinstaladas no deseadas. ¡Tu sistema ya está limpio!' -Type Success; return }
    Write-Host ''
    Write-Arkano 'Encontré estas apps preinstaladas que puedes quitar (se pueden reinstalar desde Microsoft Store):' -Type Bot
    for ($i = 0; $i -lt $apps.Count; $i++) { Write-Host ('  {0,2}. {1}' -f ($i + 1), $apps[$i].Name) }
    $nums = Read-ArkanoMultiChoice -Prompt 'Números de las apps a desinstalar (ej.: 1,3,5-7; Enter para no quitar ninguna)' -Max $apps.Count
    if ($nums.Count -eq 0) { return }
    Write-ArkanoResult (Remove-ArkanoBloatApps -Packages @($nums | ForEach-Object { $apps[$_ - 1] }))
}

function Format-ArkanoEntryName {
    param($Entry)
    $key = $Entry.Key -replace '^HKEY_LOCAL_MACHINE', 'HKLM' -replace '^HKEY_CURRENT_USER', 'HKCU' -replace '^HKEY_CLASSES_ROOT', 'HKCR' -replace '^HKEY_USERS', 'HKU'
    if ($Entry.Action -eq 'DeleteKey') { return "Borrar clave $key" }
    $name = $Entry.Name; if ($name -eq '') { $name = '(Predeterminado)' }
    return "$key\$name"
}

# Selector de entradas: devuelve los índices elegidos, o $null si se cancela.
function Select-ArkanoTweakEntries {
    param([Parameter(Mandatory = $true)][object[]]$Entries)
    $selected = @{}
    foreach ($e in $Entries) { $selected[$e.Index] = [bool]$e.DefaultSelected }
    while ($true) {
        Write-Host ''
        Show-ArkanoHeader 'SELECCIONA LAS ENTRADAS A APLICAR'
        $lastFile = $null
        foreach ($e in $Entries) {
            if ($e.FileLabel -ne $lastFile) {
                $lastFile = $e.FileLabel
                $suffix = ''; if ($e.Optional) { $suffix = '  (opcional)' }
                Write-Host ''; Write-Host ("== {0}{1}" -f $e.FileLabel, $suffix) -ForegroundColor Cyan
            }
            $mark = '[ ]'; $color = 'DarkGray'
            if ($selected[$e.Index]) { $mark = '[x]'; $color = 'Green' }
            Write-Host (' {0} ' -f $mark) -NoNewline -ForegroundColor $color
            Write-Host ('{0,3}. ' -f $e.Index) -NoNewline -ForegroundColor Cyan
            $value = ''
            if ($e.Action -eq 'SetValue') { $value = ' = ' + $e.Data; if ($value.Length -gt 50) { $value = $value.Substring(0, 47) + '...' } }
            elseif ($e.Action -eq 'DeleteValue') { $value = ' (se elimina el valor)' }
            Write-Host ((Format-ArkanoEntryName $e) + $value) -NoNewline
            if ($e.Flagged) { Write-Host '  (!)' -ForegroundColor Yellow } else { Write-Host '' }
            if ($e.Flagged) { Write-Host ('          ' + $e.Reason) -ForegroundColor Yellow }
        }
        $count = @($selected.Keys | Where-Object { $selected[$_] }).Count
        Write-Host ''
        Write-Arkano ("Seleccionadas: {0} de {1}." -f $count, $Entries.Count) -Type Bot
        Write-Host 'Escribe números para marcar/desmarcar (ej.: 1,3,5-7), T = seleccionar todo, D = desactivar todo,'
        Write-Host 'R = restablecer la selección recomendada, A = aplicar la selección, C = cancelar.'
        $answer = (Read-Host 'Tu elección').Trim()
        switch -Regex ($answer) {
            '^[Aa]$' { return @($selected.Keys | Where-Object { $selected[$_] } | Sort-Object) }
            '^[Cc]$' { return $null }
            '^[Tt]$' { foreach ($k in @($selected.Keys)) { $selected[$k] = $true }; continue }
            '^[Dd]$' { foreach ($k in @($selected.Keys)) { $selected[$k] = $false }; continue }
            '^[Rr]$' { foreach ($e in $Entries) { $selected[$e.Index] = [bool]$e.DefaultSelected }; continue }
            '^[\d,;\s\-]+$' {
                foreach ($part in ($answer -split '[,;\s]+' | Where-Object { $_ })) {
                    $a = $null; $b = $null
                    if ($part -match '^(\d+)-(\d+)$') { $a = [int]$Matches[1]; $b = [int]$Matches[2] }
                    elseif ($part -match '^\d+$') { $a = [int]$part; $b = $a }
                    if ($null -eq $a) { continue }
                    if ($a -gt $b) { $t = $a; $a = $b; $b = $t }
                    for ($i = $a; $i -le $b; $i++) { if ($selected.ContainsKey($i)) { $selected[$i] = -not $selected[$i] } }
                }
                continue
            }
            default { Write-Arkano 'No entendí tu elección. Usa números, T, D, R, A o C.' -Type Warning }
        }
    }
}

function Invoke-ArkanoTweakFlow {
    param([Parameter(Mandatory = $true)]$Tweak)
    $si = (Get-ArkanoContext).SystemInfo
    Write-Host ''
    Show-ArkanoSeparator
    Write-Arkano $Tweak.name -Type Step
    foreach ($line in @($Tweak.description)) { Write-Host "   $line" }
    $reason = Test-ArkanoTweakCompatibility -Tweak $Tweak
    if ($reason) { return New-ArkanoResult -Success $false -Message "Este ajuste no está disponible en tu sistema. $reason" }

    $warnTiers = @(Get-ArkanoProperty $Tweak 'warnTiers') | Where-Object { $_ }
    if ($warnTiers -contains $si.ArkanoidTier) { Write-Arkano "No se recomienda en ArkanoidOS $($si.ArkanoidTier)." -Type Warning }

    switch ($Tweak.risk) {
        'alto'  { Write-Arkano 'Riesgo: ALTO. Reduce la seguridad del sistema.' -Type Error }
        'medio' { Write-Arkano 'Riesgo: medio. Se creará una copia de seguridad para poder revertirlo.' -Type Warning }
        default { Write-Arkano 'Riesgo: bajo.' -Type Muted }
    }

    if ((Get-ArkanoProperty $Tweak 'precheck') -eq 'defender') {
        $d = Get-ArkanoDefenderStatus
        if ($d -and $d.TamperProtection) {
            Write-Arkano 'La "Protección contra alteraciones" de Windows Defender está ACTIVADA, y mientras lo esté Windows ignorará este ajuste.' -Type Warning
            Write-Host '   Desactívala tú mismo en: Seguridad de Windows > Protección antivirus y contra amenazas >'
            Write-Host '   Administrar la configuración > Protección contra alteraciones. Después vuelve a esta opción.'
            if (Read-ArkanoYesNo '¿Abro Seguridad de Windows ahora?' -Default $true) { Open-ArkanoUrl 'windowsdefender://threatsettings' }
            return $null
        }
    }

    try { $entries = @(Get-ArkanoTweakEntries -Id $Tweak.id) }
    catch { return New-ArkanoResult -Success $false -Message $_.Exception.Message }
    $files = @(Get-ArkanoTweakFileList -Tweak $Tweak)
    Write-Host ''
    Write-Arkano ("Archivos de configuración: {0} ({1} entradas)." -f (($files | ForEach-Object { $_.File }) -join ', '), $entries.Count) -Type Muted
    $optional = @($files | Where-Object { $_.Optional })
    foreach ($o in $optional) { Write-Arkano "Opcional: $($o.Label) (sólo en 'Personalizar')." -Type Muted }
    $flagged = @($entries | Where-Object { $_.Flagged -and -not $_.Optional })
    if ($flagged.Count -gt 0) {
        Write-Arkano 'Entradas que conviene revisar (puedes desmarcarlas en "Personalizar"):' -Type Warning
        foreach ($e in $flagged) { Write-Host ('   - {0}: {1}' -f (Format-ArkanoEntryName $e), $e.Reason) -ForegroundColor Yellow }
    }

    Write-Host ''
    $c = Read-ArkanoChoice -Prompt '[T] Aplicar todo el .reg / [P] Personalizar (elegir entradas) / [N] Omitir' -Valid @('T', 'P', 'N')
    if ($c -eq 'N') { Write-Arkano 'De acuerdo, omití este ajuste. No hice ningún cambio.' -Type Bot; return $null }
    $mode = 'Full'
    $selection = @()
    if ($c -eq 'P') {
        $selection = Select-ArkanoTweakEntries -Entries $entries
        if ($null -eq $selection) { Write-Arkano 'Selección cancelada. No hice ningún cambio.' -Type Bot; return $null }
        if (@($selection).Count -eq 0) { Write-Arkano 'No seleccionaste ninguna entrada, así que omití este ajuste.' -Type Bot; return $null }
        $mode = 'Custom'
    }
    if ($Tweak.risk -eq 'alto') {
        $confirm = Read-Host 'Este ajuste es de riesgo ALTO. Para confirmar, escribe CONFIRMAR'
        if ($confirm -cne 'CONFIRMAR') { Write-Arkano 'Confirmación incorrecta. No hice ningún cambio.' -Type Bot; return $null }
    }
    if ($Tweak.risk -ne 'bajo') { Request-ArkanoSafetyRestorePoint }

    $r = Invoke-ArkanoTweak -Id $Tweak.id -Mode $mode -SelectedIndex @($selection)
    Write-ArkanoResult $r
    switch (Get-ArkanoProperty $Tweak 'followUp') {
        'startupManager' { if (Read-ArkanoYesNo '¿Quieres elegir ahora qué programas no deben iniciar con Windows?' -Default $true) { Invoke-ArkanoStartupManager } }
        'bloatRemoval'   { if (Read-ArkanoYesNo '¿Quieres revisar y desinstalar las apps preinstaladas no deseadas?' -Default $false) { Invoke-ArkanoBloatRemoval } }
    }
    return $null
}

function Show-ArkanoBackupMenu {
    $backups = @(Get-ArkanoRegBackup)
    if ($backups.Count -eq 0) { Write-Arkano 'Todavía no hay copias de seguridad de ajustes.' -Type Muted; Wait-ArkanoKey; return }
    Write-Host ''
    Show-ArkanoHeader 'REVERTIR AJUSTES (COPIAS DE SEGURIDAD DEL REGISTRO)'
    $show = [Math]::Min($backups.Count, 30)
    for ($i = 0; $i -lt $show; $i++) { Write-Host ('{0,3}. {1:yyyy-MM-dd HH:mm}  {2}' -f ($i + 1), $backups[$i].Date, $backups[$i].Description) }
    $c = Read-ArkanoChoice -Prompt 'Número de la copia a restaurar (0 para cancelar)' -Valid (@('0') + @(1..$show | ForEach-Object { [string]$_ }))
    if ($c -eq '0') { return }
    $b = $backups[[int]$c - 1]
    if (Read-ArkanoYesNo "¿Revertir '$($b.Description)'?" -Default $true) { Show-ArkanoResultAndWait (Restore-ArkanoRegBackup -Path $b.Path) }
}

function Show-ArkanoOptimizationMenu {
    while ($true) {
        $tweaks = @(Get-ArkanoTweakCatalog)
        $items = foreach ($t in $tweaks) {
            $note = ''
            if (Test-ArkanoTweakCompatibility -Tweak $t) { $note = 'No disponible en esta versión de Windows.' }
            elseif ($t.risk -eq 'alto') { $note = '¡Usar con precaución!' }
            @{ Label = $t.name; Note = $note }
        }
        $choice = Show-ArkanoMenu -Title 'OPTIMIZACIÓN DEL SISTEMA' -Items @($items) -BackLabel 'Regresar al menú principal' `
            -ExtraKeys @{ 'R' = 'Revertir un ajuste aplicado (copias de seguridad)'; 'I' = 'Administrador de programas de inicio' }
        switch ($choice) {
            '0' { return }
            'R' { Show-ArkanoBackupMenu; continue }
            'I' { Invoke-ArkanoStartupManager; Wait-ArkanoKey; continue }
            default {
                $r = Invoke-ArkanoTweakFlow -Tweak $tweaks[[int]$choice - 1]
                Show-ArkanoResultAndWait $r
            }
        }
    }
}

# ============================================================================
# 4. Caja de Herramientas
# ============================================================================
function Read-ArkanoDriveLetter {
    param([string]$Prompt = 'Letra de la unidad', [switch]$ExcludeSystem)
    $vols = @(Get-ArkanoVolumes)
    if ($ExcludeSystem) { $vols = @($vols | Where-Object { -not $_.IsSystem }) }
    if ($vols.Count -eq 0) { Write-Arkano 'No hay unidades disponibles para esta operación.' -Type Warning; return $null }
    $vols | Format-Table Letter, Label, FileSystem, Type, SizeGB, FreeGB -AutoSize | Out-Host
    $valid = @($vols | ForEach-Object { $_.Letter.Substring(0, 1) }) + '0'
    $c = Read-ArkanoChoice -Prompt "$Prompt (sólo la letra, 0 para cancelar)" -Valid $valid
    if ($c -eq '0') { return $null }
    return ($c.ToUpperInvariant() + ':')
}

function Show-ArkanoOfficeLicenseList {
    $lic = @(Get-ArkanoOfficeLicenses)
    if ($lic.Count -eq 0) { Write-Arkano 'No hay claves de producto instaladas en Office.' -Type Muted }
    else {
        Write-Arkano 'Claves de producto instaladas en Office:' -Type Bot
        for ($i = 0; $i -lt $lic.Count; $i++) { Write-Host ('  {0}. ...-{1}  {2}  [{3}]' -f ($i + 1), $lic[$i].Last5, $lic[$i].Name, $lic[$i].Status) }
    }
    return $lic
}

function Show-ArkanoOfficeMenu {
    $info = Get-ArkanoOfficeInfo
    if (-not $info.Installed) { return New-ArkanoResult -Success $false -Message 'No encontré Microsoft Office instalado en este equipo.' }
    if (-not $info.OsppPath) { return New-ArkanoResult -Success $false -Message 'Office está instalado, pero no encontré OSPP.VBS (la herramienta de licencias de Office).' }
    Write-Host ''
    Write-Arkano 'Activaré Office con los scripts oficiales de Office (OSPP.VBS) y TU clave de licencia,' -Type Bot
    Write-Host '         ya sea comprada o por volumen, sin usar activadores de terceros como KMSPico.'
    if ($info.ClickToRunProducts) { Write-Arkano "Productos detectados: $($info.ClickToRunProducts)" -Type Muted }
    if ($info.ClickToRunProducts -match '(?i)O365|M365') { Write-Arkano 'Microsoft 365 se activa iniciando sesión con tu cuenta en cualquier app de Office.' -Type Muted }
    Write-Host ''
    Write-Host '  E. Ver el estado de las licencias (/dstatus)'
    Write-Host '  A. Asistente de activación (/unpkey, /inpkey, [KMS opcional], /act)'
    Write-Host '  Q. Desinstalar una clave de producto (/unpkey)'
    Write-Host '  K. Módulo KMS de empresa: configurar o quitar el servidor KMS de tu organización'
    Write-Host '  M. Abrir mi cuenta de Microsoft 365'
    Write-Host '  0. Cancelar'
    $c = Read-ArkanoChoice -Prompt 'Elige una opción' -Valid @('E', 'A', 'Q', 'K', 'M', '0')
    switch ($c) {
        '0' { return $null }
        'E' { return Get-ArkanoOfficeLicenseStatus }
        'M' { Open-ArkanoUrl 'https://account.microsoft.com/services'; return New-ArkanoResult -Success $true -Message 'Abrí tu cuenta de Microsoft en el navegador.' }
        'Q' {
            $lic = @(Show-ArkanoOfficeLicenseList)
            if ($lic.Count -eq 0) { return $null }
            $n = Read-ArkanoChoice -Prompt 'Número de la clave a desinstalar (0 para cancelar)' -Valid (@('0') + @(1..$lic.Count | ForEach-Object { [string]$_ }))
            if ($n -eq '0') { return $null }
            return Remove-ArkanoOfficeKey -Last5 $lic[[int]$n - 1].Last5
        }
        'K' {
            Write-Arkano 'Módulo KMS de empresa (opcional): sólo para claves por volumen de tu organización, con su propio servidor KMS.' -Type Warning
            Write-Arkano 'El uso de este módulo y del servidor que indiques corre bajo tu responsabilidad.' -Type Muted
            $k = Read-ArkanoChoice -Prompt '[S] Configurar servidor KMS / [Q] Quitar servidor KMS configurado / [0] Cancelar' -Valid @('S', 'Q', '0')
            if ($k -eq 'Q') { return Remove-ArkanoOfficeKmsHost }
            if ($k -eq 'S') {
                $kmsHost = (Read-Host 'Nombre o IP del servidor KMS de tu organización').Trim()
                if (-not $kmsHost) { return $null }
                $port = (Read-Host 'Puerto (Enter = 1688)').Trim(); if (-not $port) { $port = '1688' }
                if ($port -notmatch '^\d{1,5}$') { return New-ArkanoResult -Success $false -Message 'Puerto inválido.' }
                return Set-ArkanoOfficeKmsHost -KmsHost $kmsHost -Port ([int]$port)
            }
            return $null
        }
        'A' {
            $lic = @(Show-ArkanoOfficeLicenseList)
            $remove = @()
            if ($lic.Count -gt 0 -and (Read-ArkanoYesNo '¿Desinstalar antes alguna de estas claves? (recomendado si cambias de clave o de edición)' -Default $false)) {
                $nums = Read-ArkanoMultiChoice -Prompt 'Números de las claves a desinstalar (ej.: 1,2)' -Max $lic.Count
                $remove = @($nums | ForEach-Object { $lic[$_ - 1].Last5 })
            }
            $key = (Read-Host 'Escribe tu clave de licencia (XXXXX-XXXXX-XXXXX-XXXXX-XXXXX)').Trim().ToUpperInvariant()
            if ($key -notmatch '^[A-Z0-9]{5}(-[A-Z0-9]{5}){4}$') { return New-ArkanoResult -Success $false -Message 'La clave no tiene el formato XXXXX-XXXXX-XXXXX-XXXXX-XXXXX.' }
            $kmsHost = $null; $kmsPort = 1688
            Write-Arkano 'Módulo KMS de empresa: DESACTIVADO por defecto. Actívalo sólo si tu clave es por volumen (KMS)' -Type Muted
            Write-Host '    y tu organización te indicó su servidor KMS. Su uso corre bajo tu responsabilidad.' -ForegroundColor DarkGray
            if (Read-ArkanoYesNo '¿Activar el módulo KMS de empresa para esta activación?' -Default $false) {
                $kmsHost = (Read-Host 'Nombre o IP del servidor KMS de tu organización').Trim()
                $port = (Read-Host 'Puerto (Enter = 1688)').Trim()
                if ($port -match '^\d{1,5}$') { $kmsPort = [int]$port }
                if (-not $kmsHost) { $kmsHost = $null }
            }
            Write-Host ''
            Write-Arkano 'Resumen de la activación:' -Type Bot
            if ($remove.Count -gt 0) { Write-Host ('  - Desinstalar claves: ...-' + ($remove -join ', ...-')) }
            Write-Host ('  - Registrar clave: {0}-XXXXX-XXXXX-XXXXX-{1}' -f $key.Substring(0, 5), $key.Substring(24, 5))
            if ($kmsHost) { Write-Host "  - Servidor KMS: ${kmsHost}:$kmsPort" }
            Write-Host '  - Activar Office (/act)'
            if (-not (Read-ArkanoYesNo '¿Continuar?' -Default $true)) { return $null }
            return Invoke-ArkanoOfficeActivation -ProductKey $key -RemoveKeys $remove -KmsHost $kmsHost -KmsPort $kmsPort
        }
    }
}

function Show-ArkanoToolboxMenu {
    while ($true) {
        $items = @(
            'Ejecutar CHKDSK',
            'Ejecutar la herramienta SFC (System File Checker)',
            @{ Label = 'Escanear el sistema en busca de daños (DISM /ScanHealth)'; MinBuild = 9200 },
            @{ Label = 'Escanear el sistema en busca de daños y repararlos (DISM /RestoreHealth)'; MinBuild = 9200 },
            'Ejecutar DISKPART (discos, volúmenes y particiones desde la línea de comandos)',
            'Liberar espacio en disco (cleanmgr)',
            'Activar Office (con tu clave de producto)',
            'Conoce tu IP (ipconfig)',
            'Limpia la caché del DNS (ipconfig /flushdns)',
            'Formatea unidades (¡úsala con cuidado!)',
            'Lista de todos los procesos activos en el sistema',
            'Matar o terminar procesos o árboles de procesos activos',
            'Ejecuta el WinSAT (hacer un benchmark del PC)',
            'Detectar, descargar y actualizar controladores (Método DriversCloud)',
            @{ Label = 'Detectar, descargar y actualizar controladores (Método Intel DSA)'; MinBuild = 10240 },
            'Realiza un ping de la red (ping google.com)',
            'Limpiar archivos temporales'
        )
        $choice = Show-ArkanoMenu -Title 'CAJA DE HERRAMIENTAS DE ArkanoidOS' -Items $items -BackLabel 'Regresar al menú principal'
        $r = $null
        switch ($choice) {
            '0' { return }
            '1' {
                $d = Read-ArkanoDriveLetter -Prompt '¿Qué unidad quieres revisar?'
                if (-not $d) { break }
                Write-Host '  1. Sólo revisar (no cambia nada)'
                $modes = @('1', '3')
                if (Test-ArkanoTargetIncludes 9200) { $modes = @('1', '2', '3'); Write-Host '  2. Análisis en línea sin desmontar la unidad (/scan, ArkanoidOS 8+)' }
                Write-Host '  3. Revisar y reparar errores (/f; en la unidad del sistema se programa al reiniciar)'
                $m = Read-ArkanoChoice -Prompt 'Modo' -Valid $modes
                $r = Invoke-ArkanoChkdsk -Drive $d -Mode (@{ '1' = 'ReadOnly'; '2' = 'Online'; '3' = 'Fix' }[$m])
            }
            '2' { Write-Arkano 'El análisis de SFC tarda entre 5 y 20 minutos. No cierres esta ventana.' -Type Bot; $r = Invoke-ArkanoSfc }
            '3' { $r = Invoke-ArkanoDism -Operation ScanHealth }
            '4' { Write-Arkano 'DISM /RestoreHealth necesita conexión a Internet y puede tardar bastante.' -Type Bot; $r = Invoke-ArkanoDism -Operation RestoreHealth }
            '5' {
                Write-Arkano 'DISKPART puede borrar discos y particiones de forma irreversible. Úsalo sólo si sabes lo que haces.' -Type Warning
                if (Read-ArkanoYesNo '¿Abrir DISKPART?' -Default $false) { $r = Start-ArkanoDiskpart }
            }
            '6' { $r = Start-ArkanoCleanmgr }
            '7' {
                $r = Show-ArkanoOfficeMenu
            }
            '8' {
                $all = Read-ArkanoYesNo '¿Quieres ver la información detallada (ipconfig /all)?' -Default $false
                $r = Show-ArkanoIpConfig -All:$all
                Write-ArkanoResult $r
                if (Read-ArkanoYesNo '¿Consultar también tu IP pública? (se consulta el servicio api.ipify.org)' -Default $false) { $r = Get-ArkanoPublicIp } else { $r = $null; Wait-ArkanoKey }
            }
            '9' { $r = Clear-ArkanoDnsCache }
            '10' {
                Write-Arkano '¡ATENCIÓN! Formatear BORRA TODOS LOS DATOS de la unidad elegida. La unidad del sistema está protegida.' -Type Error
                $d = Read-ArkanoDriveLetter -Prompt '¿Qué unidad quieres formatear?' -ExcludeSystem
                if (-not $d) { break }
                $fs = Read-ArkanoChoice -Prompt 'Sistema de archivos: NTFS / exFAT / FAT32' -Valid @('NTFS', 'exFAT', 'FAT32')
                $label = Read-Host 'Nombre (etiqueta) para la unidad (puede quedar vacío)'
                $quick = Read-ArkanoYesNo '¿Formato rápido?' -Default $true
                $confirm = Read-Host "Para confirmar que quieres BORRAR TODO en $d escribe la letra de la unidad otra vez"
                if ($confirm.Trim().TrimEnd(':').ToUpperInvariant() -ne $d.Substring(0, 1)) { $r = New-ArkanoResult -Success $false -Message 'Confirmación incorrecta. No formateé nada.'; break }
                $r = Format-ArkanoDrive -Drive $d -FileSystem $fs -Label $label -Quick $quick
            }
            '11' {
                $s = Read-ArkanoChoice -Prompt 'Ordenar por: [M] Memoria / [C] CPU / [N] Nombre' -Valid @('M', 'C', 'N')
                $list = Get-ArkanoProcessList -SortBy (@{ 'M' = 'Memory'; 'C' = 'CPU'; 'N' = 'Name' }[$s])
                $list | Format-Table PID, Nombre, 'Memoria (MB)', 'CPU (s)', Ventana -AutoSize | Out-Host -Paging
                $r = New-ArkanoResult -Success $true -Message ("{0} procesos activos." -f $list.Count)
            }
            '12' {
                $target = (Read-Host 'Escribe el nombre del proceso (ej.: chrome) o su PID').Trim()
                if (-not $target) { break }
                $tree = Read-ArkanoYesNo '¿Terminar también todos sus procesos hijos (árbol de procesos)?' -Default $false
                if (Read-ArkanoYesNo "¿Seguro que quieres terminar '$target'? Se perderán los datos no guardados." -Default $false) { $r = Stop-ArkanoProcess -Target $target -Tree $tree }
            }
            '13' { $r = Invoke-ArkanoWinSAT }
            '14' { $r = Start-ArkanoDriversCloud }
            '15' { $r = Start-ArkanoIntelDsa }
            '16' { Write-Arkano 'Realizando ping de la red a google.com...' -Type Bot; $r = Test-ArkanoPing -HostName 'google.com' }
            '17' {
                $wu = Read-ArkanoYesNo '¿Limpiar también la caché de descargas de Windows Update?' -Default $false
                $r = Clear-ArkanoTempFiles -IncludeWindowsUpdateCache:$wu
            }
        }
        if ($r) { Show-ArkanoResultAndWait $r }
    }
}

# ============================================================================
# 5. Protección del sistema
# ============================================================================
function Show-ArkanoSystemProtectionMenu {
    while ($true) {
        Clear-Host
        Show-ArkanoHeader 'ACTIVAR LA PROTECCIÓN DEL SISTEMA | CREAR PUNTOS DE RESTAURACIÓN'
        $st = Get-ArkanoSystemProtectionStatus
        if ($st.Enabled) { Write-Arkano "La Protección del sistema está ACTIVADA en $($st.Drive)" -Type Success }
        else { Write-Arkano "La Protección del sistema está DESACTIVADA en $($st.Drive)" -Type Warning }
        Write-Arkano ("Puntos de restauración existentes: {0}" -f $st.RestorePoints) -Type Muted
        if ($st.LastRestorePoint) { Write-Arkano ("Último: '{0}' ({1})" -f $st.LastRestorePoint.Description, $st.LastRestorePoint.Date) -Type Muted }
        $items = @(
            'Activar la Protección del sistema',
            'Crear un punto de restauración (¡no lo uses en exceso, puede llenar el disco!)',
            'Ver los puntos de restauración existentes',
            'Abrir Restaurar sistema (volver a un punto anterior)'
        )
        $choice = Show-ArkanoMenu -Title 'OPCIONES' -Items $items -BackLabel 'Regresar al menú principal' -NoClear
        $r = $null
        switch ($choice) {
            '0' { return }
            '1' {
                if ($st.Enabled) { $r = New-ArkanoResult -Success $true -Message 'La Protección del sistema ya está activada. ¡Todo en orden!'; break }
                $pct = Read-ArkanoChoice -Prompt 'Espacio máximo para puntos de restauración: 5, 10 o 15 (% del disco)' -Valid @('5', '10', '15')
                $r = Enable-ArkanoSystemProtection -MaxPercent ([int]$pct)
            }
            '2' {
                Write-Arkano 'De acuerdo, vamos a crear un punto de restauración.' -Type Bot
                $name = (Read-Host '¿Cómo quieres llamarlo? Usa un nombre fácil de identificar').Trim()
                if (-not $name) { $r = New-ArkanoResult -Success $false -Message 'El nombre no puede estar vacío.'; break }
                if (Read-ArkanoYesNo "Se creará el punto '$name'. ¿Confirmas?" -Default $true) { $r = New-ArkanoRestorePoint -Description $name }
                else { Write-Arkano 'Ok. No he creado el punto de restauración.' -Type Bot }
            }
            '3' {
                $pts = @(Get-ArkanoRestorePoints)
                if ($pts.Count -eq 0) { $r = New-ArkanoResult -Success $true -Message 'No hay puntos de restauración todavía.' }
                else { $pts | Format-Table Number, Date, Description -AutoSize | Out-Host; Wait-ArkanoKey }
            }
            '4' { $r = Start-ArkanoSystemRestoreUI }
        }
        if ($r) { Show-ArkanoResultAndWait $r }
    }
}

# ============================================================================
# Menú principal
# ============================================================================
function Start-ArkanoInteractive {
    param([switch]$NoWelcome)
    Clear-Host
    Show-ArkanoLogo
    if (-not $NoWelcome) {
        Show-ArkanoWelcome
        if (-not (Read-ArkanoYesNo '¿Estás listo para comenzar?' -Default $true)) { Show-ArkanoGoodbye; return }
    }
    while ($true) {
        $items = @(
            'Descarga / Instalación de programas',
            'Configurar aspecto / personalización del sistema',
            'Optimizar el sistema',
            'Caja de Herramientas de ArkanoidOS',
            @{ Label = 'Activar Protección del sistema / Crear punto de restauración'; Tag = '(¡Recomendado!)' }
        )
        Clear-Host
        Show-ArkanoLogo
        Write-Arkano ('Sistema: ' + (Get-ArkanoSystemSummary)) -Type Muted
        if ((Get-ArkanoContext).DryRun) { Write-Arkano 'MODO SIMULACIÓN: no se realizará ningún cambio real.' -Type Warning }
        $choice = Show-ArkanoMenu -Title 'MENÚ PRINCIPAL' -Items $items -BackLabel 'Salir' -NoClear `
            -Prompt 'Ingresa el número de la opción que desees usar'
        switch ($choice) {
            '1' { Show-ArkanoSoftwareMenu }
            '2' { Show-ArkanoPersonalizationMenu }
            '3' { Show-ArkanoOptimizationMenu }
            '4' { Show-ArkanoToolboxMenu }
            '5' { Show-ArkanoSystemProtectionMenu }
            '0' { Show-ArkanoGoodbye; return }
        }
    }
}

Export-ModuleMember -Function Start-ArkanoInteractive, Show-ArkanoLogo
