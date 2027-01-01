<#
.SYNOPSIS
Removes PennyPusher. Your data stays, unless you ask to delete it. https://pennypusher.net/docs/manage/uninstall

.DESCRIPTION
It never removes Docker, an external database, or files in S3 or R2.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File uninstall.ps1

.EXAMPLE
powershell -ExecutionPolicy Bypass -File uninstall.ps1 -DeleteData
#>
[CmdletBinding()]
param(
    # Delete the data too. It asks for a typed confirmation.
    [switch]$DeleteData,
    # Where the last backup goes before data is deleted.
    [string]$BackupTo,
    # Don't make a last backup.
    [switch]$NoBackup,
    # Where PennyPusher is. Without it: the folder of this script.
    [string]$Dir,
    # Don't ask anything. With -DeleteData, also give -Confirm "delete my data".
    [switch]$Yes,
    [string]$Confirm,
    [switch]$Help
)

#@include common.ps1

$Left = New-Object System.Collections.ArrayList

function Get-DataPlaces {
    foreach ($name in 'DOCUMENTS_LOCATION', 'BACKUPS_LOCATION', 'STATE_LOCATION', 'DATABASE_LOCATION', 'REDIS_LOCATION') {
        $place = Get-EnvValue $name
        if ($place) { Get-FullPath $place }
    }
}

function Confirm-Deleting {
    Title 'Delete all data'
    Say 'This deletes everything in PennyPusher, for everyone who uses it: accounts, budgets, expenses, documents,'
    Say "settings and backups. It can't be undone. Everything in these folders goes:"
    Get-DataPlaces | ForEach-Object { Say "  $_" }
    if ((Get-Mark 'database') -eq 'external') { Say "Your external database is not touched. Delete `"$(Get-EnvValue 'DB_NAME')`" on $(Get-EnvValue 'DB_HOST') there yourself." }
    if ((Get-EnvValue 'DOCUMENT_STORAGE_BACKEND') -eq 's3') { Say "Your documents in the bucket `"$(Get-EnvValue 'DOCUMENT_S3_BUCKET')`" are not touched. Delete them there yourself." }
    $reply = if ($script:Interactive) { Ask 'Type "delete my data" to go on' } else { $Confirm }
    if ($reply -ne 'delete my data') { Fail 'Stopped.' @('Nothing was removed.') }
}

function Save-LastBackup {
    if ($NoBackup) { return }
    $target = $BackupTo
    if (-not $target -and $script:Interactive) {
        if (-not (Ask-YesNo 'Make a last backup first, outside this folder?' $true)) { return }
        $target = Ask 'File for the backup' (Join-Path $HOME "pennypusher-backup-$(Get-Date -Format 'yyyy-MM-dd').tar.gz")
    }
    if (-not $target) { Fail 'Say what to do with a last backup.' @('Use -BackupTo FILE, or -NoBackup.') }
    $target = Get-AbsolutePath $target
    if (-not (Test-Path -LiteralPath (Split-Path $target -Parent))) { Fail "There is no folder $(Split-Path $target -Parent)." @('Nothing was removed.') }
    foreach ($place in @(Get-DataPlaces) + $script:Dir) {
        if (Test-Inside $target $place) { Fail "The backup would be in $place, which is about to be deleted." @('Choose another place. Nothing was removed.') }
    }
    if (Test-Path -LiteralPath $target) { Fail "There is already a file $target." @('Nothing was removed.') }
    if (-not (Get-ServerState)) {
        Say 'Starting PennyPusher for the backup'
        [void](Invoke-ComposeLogged @('up', '-d'))
        if ((Wait-Ready) -ne 0) { Fail "PennyPusher doesn't start, so it can't make a backup." @('Nothing was removed. Use -NoBackup to go on without one.') }
    }
    $done = Invoke-Manage @('backup', '--label', 'last')
    Add-LogLine ($done.Out + $done.Error)
    # Copied by Docker, because PowerShell would change the bytes on the way.
    $archive = if ($done.Out -match '(?m)^Backup written to (\S+)') { $Matches[1] } else { '' }
    $copied = $archive -and (Invoke-ComposeLogged @('cp', "api:$archive", $target))
    if ($copied) {
        # Read to the end where it was made, and just as large here. A copy that was cut off is noticed.
        $check = 'import os, sys, tarfile; assert "data.json" in tarfile.open(sys.argv[1]).getnames(); print("SIZE", os.path.getsize(sys.argv[1]))'
        $size = (Invoke-Compose @('exec', '-T', 'api', 'python', '-c', $check, $archive)).Out
        $copied = $size -match '(?m)^SIZE (\d+)' -and [long]$Matches[1] -eq (Get-Item -LiteralPath $target).Length
    }
    if (-not $copied) { Fail 'The backup did not work.' @('Nothing was removed.') }
    Copy-Item -LiteralPath (Join-Path $script:Dir '.env') -Destination "$target.env"
    Protect-Path $target
    Protect-Path "$target.env"
    Good "Backup: $target"
    Say "  Its settings, with your license key: $target.env. Keep both files safe: they hold everything."
}

# The server also prints log lines.
function Select-MachineId([string]$Text) { $Text -split "`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ -match '^[0-9A-Za-z-]{8,64}$' } | Select-Object -Last 1 }

function Get-Machine {
    $machine = Select-MachineId (Invoke-Manage @('machine_id')).Out
    if (-not $machine) {
        if ((Get-Mark 'database') -eq 'mariadb') { [void](Invoke-Compose @('up', '-d', '--wait', 'database')) }
        $machine = Select-MachineId (Invoke-ManageAlone @('machine_id')).Out
    }
    [string]$machine
}

# The license counts this computer as one of its machines. With the data gone, a new installation would be another one.
# Having no internet must not stop the uninstall, so this doesn't use Send-Portal, which does.
function Send-Release([string]$Machine) {
    if ($Machine) {
        try {
            $body = @{ license_key = $script:LicenseKey; app = $AppId; installation_id = $Machine } | ConvertTo-Json -Compress
            $answer = Invoke-WebRequest -Uri "$LicenseApi/api/v1/runtime/license/release/" -Method Post -Body $body -ContentType 'application/json' -UseBasicParsing -TimeoutSec 30
            if ($answer.StatusCode -eq 200) { Good 'Your license can be used on another computer'; return }
        } catch { Add-LogLine "$_" }
    }
    [void]$Left.Add("Your license may still count this computer. Before you install PennyPusher somewhere else, write to $Support.")
}

function Remove-Data {
    foreach ($place in Get-DataPlaces) {
        if (-not (Test-Path -LiteralPath $place)) { continue }
        [void](Invoke-Program 'docker' @('run', '--rm', '--user', '0', '--entrypoint', 'find', '-v', "${place}:/folder", "${ServerImage}:$($script:ServerTag)", '/folder', '-mindepth', '1', '-delete'))
        try { Remove-Item -LiteralPath $place -Recurse -Force } catch { [void]$Left.Add("Could not delete $place") }
    }
    $data = Join-Path $script:Dir 'data'
    if ((Test-Path -LiteralPath $data) -and -not (Get-ChildItem -LiteralPath $data -Force)) { Remove-Item -LiteralPath $data }
}

# Only files that the scripts made. Anything else in the folder is the person's own.
function Remove-OwnFiles {
    $script:LogFile = ''
    foreach ($name in '.env', '.env.example', 'compose.yml', 'compose.new.yml', 'nginx.conf.template', 'nginx.conf.new.template', 'compose.changed.yml', 'nginx.conf.changed.template', '.pennypusher', 'update.ps1', 'uninstall.ps1', 'certificates/database-ca.pem', 'previous', 'setup-before', 'logs') {
        $path = Join-Path $script:Dir $name
        if (Test-Path -LiteralPath $path) { try { Remove-Item -LiteralPath $path -Recurse -Force } catch { [void]$Left.Add("Could not delete $path") } }
    }
    $certificates = Join-Path $script:Dir 'certificates'
    if ((Test-Path -LiteralPath $certificates) -and -not (Get-ChildItem -LiteralPath $certificates -Force)) { Remove-Item -LiteralPath $certificates }
    if (Get-ChildItem -LiteralPath $script:Dir -Force) { [void]$Left.Add("There are other files in $($script:Dir), so it was not deleted."); return }
    # Windows keeps a folder that a program is in.
    Set-Location ([IO.Path]::GetTempPath())
    try { Remove-Item -LiteralPath $script:Dir } catch { [void]$Left.Add("The empty folder $($script:Dir)") }
}

if ($Help) { Get-Help $PSCommandPath -Detailed; exit 0 }
if ($Yes -or $env:PP_YES) { $Yes = $true; $script:Interactive = $false }
New-Work
# Not $Dir: that is the same variable as the folder in the shared part, which starts empty.
Find-Installation $PSBoundParameters['Dir']
Start-Log 'uninstall'
$script:ServerTag = Get-EnvValue 'SERVER_IMAGE_TAG'
Title "Remove PennyPusher from $($script:Dir)"
if (-not (Test-Docker)) { Fail "Docker isn't running, so its containers can't be removed." @('Start Docker Desktop and run this again. Your data is untouched.') }
if (-not $DeleteData -and $script:Interactive) {
    $DeleteData = (Choose 'What about your data?' 'keep' @('keep', 'Keep it, so it is there if you install PennyPusher again', 'delete', 'Delete it too')) -eq 'delete'
}
$machine = ''
if ($DeleteData) {
    Confirm-Deleting
    Save-LastBackup
    $machine = Get-Machine
} elseif ($script:Interactive) { if (-not (Ask-YesNo 'Remove PennyPusher and keep the data?' $true)) { Fail 'Stopped.' @('Nothing was removed.') } }
elseif (-not $Yes) { Fail 'This needs -Yes when there is nobody to ask.' }

Title 'Removing'
$down = @('down', '--remove-orphans', '--timeout', '30')
if ($DeleteData) { $down += '--volumes' }
if (-not (Invoke-ComposeLogged $down)) { [void]$Left.Add('Some containers. See them with: docker ps -a') }
if ($DeleteData) { Send-Release $machine; Remove-Data }
"${ServerImage}:$($script:ServerTag)", "${WebImage}:$(Get-EnvValue 'WEB_IMAGE_TAG')", "${ServerImage}:$(Get-Previous 'server')", "${WebImage}:$(Get-Previous 'web')" |
    Where-Object { $_ -notlike '*:' -and (Test-Image $_) } | ForEach-Object { if (-not (Remove-Image $_)) { [void]$Left.Add("The image $_") } }
if ($OnWindows -and -not $env:PP_BUNDLE) { Remove-Item -LiteralPath (Join-Path ([Environment]::GetFolderPath('Programs')) 'PennyPusher.url') -ErrorAction SilentlyContinue }
if ($DeleteData) { Remove-OwnFiles } else { Set-Mark 'state' 'kept' }

Title 'PennyPusher is removed'
if (-not $DeleteData) {
    Say "Your data is still in $($script:Dir) and in Docker."
    Say "To use it again, run install.ps1. To delete it, run: $RunScript $(Quote (Join-Path $script:Dir 'uninstall.ps1')) -DeleteData"
}
if ($Left.Count) { Say 'Left over:'; $Left | ForEach-Object { Say "  - $_" } }
Say 'Docker is still installed. So are the images it shares with other programs, such as nginx and redis.'
Say "Your license and account still exist. How to delete those: $Docs/account/account"
Remove-Work
exit 0
