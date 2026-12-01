
[CmdletBinding()]
param (
    [Parameter(Mandatory)]
    [ValidateSet('Install', 'Uninstall')]
    [string] $Action,

    [Parameter(Mandatory)]
    [string] $MsysRoot,

    [Parameter(Mandatory)]
    [string] $Root,

    [Parameter(Mandatory)]
    [string] $CacheDir,

    [Parameter(Mandatory)]
    [string] $Package,

    [string] $PackageVersion,

    [switch] $CleanRoot
)

function Resolve-PackageName {
    param (
        [Parameter(Mandatory)]
        [string] $Package
    )

    return "$Package"
}

function ConvertTo-MsysPath {
    param (
        [Parameter(Mandatory)]
        [string] $Path
    )

    return $Path.Replace('\', '/')
}

$ErrorActionPreference = 'Stop'

# Resolve paths
$MsysRoot = [IO.Path]::GetFullPath($MsysRoot)
$Root = [IO.Path]::GetFullPath($Root)
$CacheDir = [IO.Path]::GetFullPath($CacheDir)

# $Pacman = Join-Path $MsysRoot 'usr\bin\pacman.exe'
$Pacman = 'pacman'
$Config = Join-Path $MsysRoot 'etc\pacman.conf'
$GpgDir = Join-Path $MsysRoot 'etc\pacman.d\gnupg'

# if (!(Test-Path $Pacman)) {
#     throw "Pacman not found: $Pacman"
# }

# if (!(Test-Path $Config)) {
#     throw "Pacman config not found: $Config"
# }

# Prepare directories
$DbPath = Join-Path $Root 'var\lib\pacman'
$LogDir = Join-Path $Root 'var\log'
$LogFile = Join-Path $LogDir 'pacman.log'

# Isolated MSYS2 environment
$OldEnvironment = @{
    PATH = $env:PATH
    MSYSTEM = $env:MSYSTEM
    MSYS2_PATH_TYPE = $env:MSYS2_PATH_TYPE
}

$PackageName = $Package
$Package = Resolve-PackageName $Package

try {
    $env:MSYSTEM = 'MSYS'
    $env:MSYS2_PATH_TYPE = ''

    # $env:PATH = @(
        # (Join-Path $MsysRoot 'usr\bin')
        # (Join-Path $MsysRoot 'ucrt64\bin')
        # $OldEnvironment.PATH
    # ) -join ';'

    # Common pacman arguments
    $CommonArgs = @(
        '--root', (ConvertTo-MsysPath $Root)
        '--dbpath', (ConvertTo-MsysPath $DbPath)
        '--cachedir', (ConvertTo-MsysPath $CacheDir)
        # '--config', (ConvertTo-MsysPath $Config)
        # '--gpgdir', $GpgDir
        '--logfile', (ConvertTo-MsysPath $LogFile)
        '--noconfirm'
    )

    switch ($Action) {
        'Install' {
            # Remove files extracted by Scoop before pacman installation
            if ($CleanRoot) {
                Get-ChildItem -LiteralPath "$Root" -Force |
                    Remove-Item -Recurse -Force
            }

            $Target = $Package

            if ($PackageVersion) {
                $Target = "$Package=$PackageVersion"
            }

            Write-Host "Installing $Target ..."

            New-Item -ItemType Directory -Force -Path $DbPath, $CacheDir, $LogDir | Out-Null
            # The root is isolated, so synchronize its repository DB
            & ucrt64 -c "$Pacman --sync -yy $CommonArgs --verbose"
            $SyncExitCode = $LASTEXITCODE
            if ($SyncExitCode -eq 0) {
                & ucrt64 -c "$Pacman --sync $CommonArgs --needed $Target --verbose"
                $PacmanExitCode = $LASTEXITCODE
                if ($PacmanExitCode -ne 0) {
                    throw "Pacman install failed with exit code: $PacmanExitCode"
                }
                # Copy msys runtime
                Write-Host -ForegroundColor Blue "Copying $MsysRoot\usr\bin\msys-2.0.dll to $Root\\usr\\bin"
                Copy-Item "$MsysRoot\usr\bin\msys-2.0.dll" "$Root\usr\bin" -Force
            } else {
                throw "Pacman sync failed with exit code: $SyncExitCode"
            }
        }

        'Uninstall' {
            Write-Host "Uninstalling $Package ..."

            & ucrt64 -c "$Pacman --query $CommonArgs $Package"
            $QueryExitCode = $LASTEXITCODE

            if ($QueryExitCode -eq 0) {
                & ucrt64 -c "$Pacman --remove $CommonArgs --cascade --recursive --nosave --unneeded $Package"
                $PacmanExitCode = $LASTEXITCODE

                if ($PacmanExitCode -ne 0) {
                    throw "Pacman remove failed with exit code: $PacmanExitCode"
                }
            }
            elseif ($QueryExitCode -eq 1) {
                Write-Host "$Package is not installed."
            }
            else {
                throw "Pacman query failed with exit code: $QueryExitCode"
            }
        }
    }

    if ($LASTEXITCODE -ne 0) {
        throw "Pacman failed with exit code: $LASTEXITCODE"
    }
}
finally {
    # Restore caller environment
    $env:PATH = $OldEnvironment.PATH
    $env:MSYSTEM = $OldEnvironment.MSYSTEM
    $env:MSYS2_PATH_TYPE = $OldEnvironment.MSYS2_PATH_TYPE
}
