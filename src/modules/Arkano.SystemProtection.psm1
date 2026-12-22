#Requires -Version 3.0
<#
    ARKANO Assistance Bot for ArkanoidOS, v1.0
    Módulo: Arkano.SystemProtection
    Protección del sistema y puntos de restauración. Usa la clase WMI SystemRestore
    directamente, así funciona en Windows PowerShell 3.0-5.1 y en PowerShell 7.
#>

$script:SrKey = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore'

function Invoke-ArkanoSystemRestoreMethod {
    param([Parameter(Mandatory = $true)][string]$Method, [hashtable]$Arguments = @{})
    if (Get-Command Invoke-CimMethod -ErrorAction SilentlyContinue) {
        try {
            $r = Invoke-CimMethod -Namespace 'root/default' -ClassName SystemRestore -MethodName $Method -Arguments $Arguments -ErrorAction Stop
            return [int]$r.ReturnValue
        } catch { Write-ArkanoLog "Invoke-CimMethod SystemRestore.$Method falló: $($_.Exception.Message)" 'WARN' }
    }
    $class = [wmiclass]'\\.\root\default:SystemRestore'
    switch ($Method) {
        'Enable'             { return [int]$class.Enable($Arguments.Drive).ReturnValue }
        'CreateRestorePoint' { return [int]$class.CreateRestorePoint($Arguments.Description, $Arguments.RestorePointType, $Arguments.EventType).ReturnValue }
    }
    return -1
}

# Indica si la Protección del sistema está activada en la unidad del sistema.
function Get-ArkanoSystemProtectionStatus {
    $drive = $env:SystemDrive
    $disabledByPolicy = $false
    try {
        $pol = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\SystemRestore' -ErrorAction Stop
        if ($pol.PSObject.Properties['DisableSR'] -and $pol.DisableSR -eq 1) { $disabledByPolicy = $true }
    } catch { }

    # Las unidades protegidas se registran en SPP\Clients con el GUID de su volumen.
    $enabled = $false
    try {
        $clients = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SPP\Clients' -ErrorAction Stop
        $value = $clients.'{09F7EDC5-294E-4180-AF6A-FB0E6A0E9513}'
        if ($value) {
            $vol = Get-ArkanoCimInstance -ClassName Win32_Volume -Filter ("DriveLetter='{0}'" -f $drive)
            if ($vol -and $vol.DeviceID) {
                $guid = [regex]::Match($vol.DeviceID, '\{[0-9a-fA-F-]+\}').Value
                $enabled = (@($value) -join ' ') -match [regex]::Escape($guid)
            } else { $enabled = $true }
        }
    } catch { }

    $last = $null
    $points = @(Get-ArkanoRestorePoints)
    if ($points.Count -gt 0) { $last = $points[0] }
    return [pscustomobject]@{
        Drive            = $drive
        Enabled          = [bool]$enabled
        DisabledByPolicy = $disabledByPolicy
        RestorePoints    = $points.Count
        LastRestorePoint = $last
    }
}

function Get-ArkanoRestorePoints {
    $rp = Get-ArkanoCimInstance -ClassName SystemRestore -Namespace 'root\default'
    $list = foreach ($p in @($rp)) {
        if (-not $p) { continue }
        $date = $null
        try { $date = [Management.ManagementDateTimeConverter]::ToDateTime($p.CreationTime) } catch { }
        [pscustomobject]@{ Number = $p.SequenceNumber; Description = $p.Description; Date = $date }
    }
    return @($list | Sort-Object Number -Descending)
}

function Enable-ArkanoSystemProtection {
    param([ValidateRange(1, 50)][int]$MaxPercent = 10)
    $status = Get-ArkanoSystemProtectionStatus
    if ($status.DisabledByPolicy) {
        return New-ArkanoResult -Success $false -Message 'La Protección del sistema está deshabilitada por una directiva de grupo (DisableSR). Quita esa directiva primero.'
    }
    $drive = $env:SystemDrive + '\'
    if ((Get-ArkanoContext).DryRun) {
        Write-Arkano "[SIMULACIÓN] Se activaría la Protección del sistema en $drive con un máximo de $MaxPercent %." -Type Muted
        return New-ArkanoResult -Success $true -Message 'Simulación completada.'
    }
    # El servicio de instantáneas de volumen debe poder iniciarse.
    Set-Service -Name VSS -StartupType Manual -ErrorAction SilentlyContinue
    $code = Invoke-ArkanoSystemRestoreMethod -Method 'Enable' -Arguments @{ Drive = $drive }
    if ($code -ne 0) { return New-ArkanoResult -Success $false -Message "No pude activar la Protección del sistema (código $code)." }
    $vss = Invoke-ArkanoNative -FilePath (Get-ArkanoSystemTool 'vssadmin.exe') -Arguments ("resize shadowstorage /for={0} /on={0} /maxsize={1}%" -f $env:SystemDrive, $MaxPercent)
    if ($vss.ExitCode -ne 0) { Write-ArkanoLog "vssadmin resize falló: $($vss.Output) $($vss.Error)" 'WARN' }
    return New-ArkanoResult -Success $true -Message "¡Protección del sistema activada en $drive! Usará como máximo el $MaxPercent % del disco para puntos de restauración."
}

function New-ArkanoRestorePoint {
    param([Parameter(Mandatory = $true)][string]$Description)
    $Description = $Description.Trim()
    if (-not $Description) { return New-ArkanoResult -Success $false -Message 'El nombre del punto de restauración no puede estar vacío.' }
    if ($Description.Length -gt 200) { $Description = $Description.Substring(0, 200) }
    $status = Get-ArkanoSystemProtectionStatus
    if (-not $status.Enabled) {
        return New-ArkanoResult -Success $false -Message 'La Protección del sistema está desactivada. Actívala primero (opción 1 de este menú).'
    }
    if ((Get-ArkanoContext).DryRun) {
        Write-Arkano "[SIMULACIÓN] Se crearía el punto de restauración '$Description'." -Type Muted
        return New-ArkanoResult -Success $true -Message 'Simulación completada.'
    }
    # Windows sólo permite un punto cada 24 h por defecto: levantar el límite temporalmente.
    $previous = $null
    try { $previous = (Get-ItemProperty -LiteralPath $script:SrKey -Name SystemRestorePointCreationFrequency -ErrorAction Stop).SystemRestorePointCreationFrequency } catch { }
    Set-ArkanoRegValue -Path $script:SrKey -Name 'SystemRestorePointCreationFrequency' -Value 0
    try {
        Write-Arkano 'Creando el punto de restauración (puede tardar uno o dos minutos)...' -Type Step
        $before = @(Get-ArkanoRestorePoints).Count
        # RestorePointType 12 = MODIFY_SETTINGS, EventType 100 = BEGIN_SYSTEM_CHANGE
        $code = Invoke-ArkanoSystemRestoreMethod -Method 'CreateRestorePoint' -Arguments @{ Description = $Description; RestorePointType = [uint32]12; EventType = [uint32]100 }
        $after = @(Get-ArkanoRestorePoints).Count
    } finally {
        if ($null -eq $previous) { Remove-ItemProperty -LiteralPath $script:SrKey -Name SystemRestorePointCreationFrequency -ErrorAction SilentlyContinue }
        else { Set-ArkanoRegValue -Path $script:SrKey -Name 'SystemRestorePointCreationFrequency' -Value ([int]$previous) }
    }
    if ($code -eq 0 -and $after -gt $before) { return New-ArkanoResult -Success $true -Message "¡Punto de restauración '$Description' creado correctamente!" }
    if ($code -eq 0) { return New-ArkanoResult -Success $true -Message "Windows aceptó crear '$Description', pero aún no aparece en la lista; verifica en unos minutos." }
    return New-ArkanoResult -Success $false -Message "No pude crear el punto de restauración (código $code). Comprueba que haya espacio libre en el disco."
}

function Start-ArkanoSystemRestoreUI {
    if ((Get-ArkanoContext).DryRun) { Write-Arkano '[SIMULACIÓN] Se abriría rstrui.exe' -Type Muted }
    else { Start-Process -FilePath (Get-ArkanoSystemTool 'rstrui.exe') }
    return New-ArkanoResult -Success $true -Message 'Se abrió la utilidad Restaurar sistema.'
}

Export-ModuleMember -Function Get-ArkanoSystemProtectionStatus, Get-ArkanoRestorePoints, Enable-ArkanoSystemProtection, `
    New-ArkanoRestorePoint, Start-ArkanoSystemRestoreUI
