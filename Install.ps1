param(
    [string]$AfterEffectsRoot = 'D:\Adobe files\Adobe After Effects 2026\Support Files',
    [int]$VectorCraftPort = 7979
)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$source = Join-Path $projectRoot 'dist\VectorCraft Bridge.jsx'
$panelFolder = Join-Path $AfterEffectsRoot 'Scripts\ScriptUI Panels'
$target = Join-Path $panelFolder 'VectorCraft Bridge.jsx'
if (-not (Test-Path -LiteralPath $source)) { throw 'Build first with: npm run build' }
if (-not (Test-Path -LiteralPath $panelFolder)) { throw "After Effects ScriptUI Panels folder not found: $panelFolder" }
Copy-Item -LiteralPath $source -Destination $target -Force
$tokenFile = [Environment]::GetEnvironmentVariable('VECTORCRAFT_CONTROL_TOKEN_FILE', 'User')
$token = [Environment]::GetEnvironmentVariable('VECTORCRAFT_CONTROL_TOKEN', 'User')
if (-not [string]::IsNullOrWhiteSpace($tokenFile)) {
    if (-not (Test-Path -LiteralPath $tokenFile)) { throw "VECTORCRAFT_CONTROL_TOKEN_FILE does not exist: $tokenFile" }
    $token = (Get-Content -LiteralPath $tokenFile -Raw).Trim()
    if ($token.Length -lt 16) { throw "VECTORCRAFT_CONTROL_TOKEN_FILE does not contain a valid token: $tokenFile" }
    $env:VECTORCRAFT_CONTROL_TOKEN_FILE = $tokenFile
    $authMessage = 'Using the existing VectorCraft control-token file.'
} else {
    if ([string]::IsNullOrWhiteSpace($token) -or $token.Trim().Length -lt 16) {
        $bytes = [byte[]]::new(32)
        [Security.Cryptography.RandomNumberGenerator]::Fill($bytes)
        $token = ([Convert]::ToHexString($bytes)).ToLowerInvariant()
        [Environment]::SetEnvironmentVariable('VECTORCRAFT_CONTROL_TOKEN', $token, 'User')
        $authMessage = 'Created a new private VectorCraft control token for this user.'
    } else {
        $token = $token.Trim()
        $authMessage = 'Reusing the existing VectorCraft control token for this user.'
    }
    $env:VECTORCRAFT_CONTROL_TOKEN = $token
}
$bridgeAuthFolder = Join-Path $env:APPDATA 'VAULTR\VectorCraft Bridge'
$bridgeTokenFile = Join-Path $bridgeAuthFolder 'control.token'
if (-not (Test-Path -LiteralPath $bridgeAuthFolder)) { New-Item -ItemType Directory -Path $bridgeAuthFolder -Force | Out-Null }
[IO.File]::WriteAllText($bridgeTokenFile, $token, [Text.UTF8Encoding]::new($false))
try {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent().User
    $acl = [Security.AccessControl.FileSecurity]::new()
    $acl.SetOwner($identity)
    $acl.SetAccessRuleProtection($true, $false)
    $acl.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new($identity, [Security.AccessControl.FileSystemRights]::Read -bor [Security.AccessControl.FileSystemRights]::Write, [Security.AccessControl.AccessControlType]::Allow))
    Set-Acl -LiteralPath $bridgeTokenFile -AclObject $acl
} catch {
    Write-Warning 'The bridge token file was created, but its Windows ACL could not be tightened.'
}
$currentPort = [Environment]::GetEnvironmentVariable('VECTORCRAFT_CONTROL_PORT', 'User')
if ($currentPort -ne [string]$VectorCraftPort) {
    [Environment]::SetEnvironmentVariable('VECTORCRAFT_CONTROL_PORT', [string]$VectorCraftPort, 'User')
}
$env:VECTORCRAFT_CONTROL_PORT = [string]$VectorCraftPort
if (-not ('VaultrEnvironmentBroadcast' -as [type])) {
    Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class VaultrEnvironmentBroadcast {
    [DllImport("user32.dll", CharSet = CharSet.Auto, SetLastError = true)]
    public static extern IntPtr SendMessageTimeout(IntPtr hWnd, uint Msg, UIntPtr wParam, string lParam, uint flags, uint timeout, out UIntPtr result);
}
'@
}
$broadcastResult = [UIntPtr]::Zero
[void][VaultrEnvironmentBroadcast]::SendMessageTimeout([IntPtr]0xffff, 0x001A, [UIntPtr]::Zero, 'Environment', 0x0002, 5000, [ref]$broadcastResult)
Write-Output "Installed panel: $target"
Write-Output "Set VECTORCRAFT_CONTROL_PORT=$VectorCraftPort for your user account."
Write-Output $authMessage
Write-Output 'Stored the matching token in the private VAULTR bridge settings folder for After Effects.'
Write-Output 'Restart VectorCraft and After Effects, then open Window > VectorCraft Bridge.jsx.'
