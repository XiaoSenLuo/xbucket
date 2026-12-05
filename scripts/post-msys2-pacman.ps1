
[CmdletBinding()]
param (
    [Parameter(Mandatory)]
    [ValidateSet('Install', 'Uninstall')]
    [string] $Action,

    [Parameter(Mandatory)]
    [string] $Root,

    [Parameter(Mandatory)]
    [string] $MsysRoot,

    [Parameter(Mandatory)]
    [string] $Shim
)

$ErrorActionPreference = 'Stop'

# Resolve paths
$MsysRoot = [IO.Path]::GetFullPath($MsysRoot)
$Shim = [IO.Path]::GetFullPath($Shim)


switch ($Action) {
    'Install' {
        if (Test-Path $Shim) {
            $msysEnv = @(
                "env!:MSYSTEM = MSYS",
                "env!:MSYS2_PATH_TYPE = ''",
                "env!:PATH = $Root\usr\bin;$msysRoot\usr\local\bin;$msysRoot\usr\bin;$msysRoot\bin;%PATH%;%~dp0"
            ) -join "`r`n"
            $msysEnv | Out-UTF8File "$Shim" -Append
            Write-Host "Added env to $Shim : `r`n$msysEnv"
        }
    }
    'Uninstall' {
        Write-Host ""
    }
}
