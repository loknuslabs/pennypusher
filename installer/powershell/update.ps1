<#
.SYNOPSIS
Updates PennyPusher, or goes back to the version before. https://pennypusher.net/docs/manage/update

.DESCRIPTION
It makes a backup first, and puts everything back if the new version doesn't work.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File update.ps1

.EXAMPLE
powershell -ExecutionPolicy Bypass -File update.ps1 -Rollback
#>
[CmdletBinding()]
param(
    # Only say whether there is a newer version.
    [switch]$Check,
    # Go back to the version before the last update, with the data of that moment.
    [switch]$Rollback,
    # These versions instead of the newest ones your license allows.
    [string]$ServerVersion,
    [string]$WebVersion,
    # Where PennyPusher is. Without it: the folder of this script.
    [string]$Dir,
    # Don't ask anything. It also uses the newest version of this script.
    [switch]$Yes,
    # Use this script, also when there is a newer version of it.
    [switch]$KeepScript,
    # With -Yes: if going back needs it, PennyPusher's tables in an external database may be deleted and filled again
    # from the backup.
    [switch]$ResetExternalDatabase,
    [switch]$Help
)

#@include common.ps1

$SetupFiles = 'compose.yml', 'nginx.conf.template', '.pennypusher'

function Get-Channel([string]$Tag) { if ($Tag -like '*-beta') { 'beta' } else { 'stable' } }

# Sets ServerTag and WebTag to what should run.
function Select-Update {
    $servers = Get-Tags 'server'
    $script:ServerTag = $script:NowServer
    $script:WebTag = $script:NowWeb
    if ($ServerVersion) {
        if ($ServerVersion -cnotin $servers) { Fail "Your license doesn't allow server version $ServerVersion, or it doesn't exist." @("You can use: $(($servers | Select-Object -First 8) -join ' ')") }
        if (Test-Newer $script:NowServer $ServerVersion) {
            Fail "Version $ServerVersion is older than the one you have, $($script:NowServer)." @("An older version can't read newer data. To go back to the version before the last update, use -Rollback.")
        }
        $script:ServerTag = $ServerVersion
    } else {
        # The newest one with a web version to go with it. Someone on stable never gets a beta without asking for it.
        $newest = $servers | Where-Object {
            (Test-Newer $_ $script:NowServer) -and -not ((Get-Channel $script:NowServer) -eq 'stable' -and (Get-Channel $_) -eq 'beta') -and (-not $script:NowWeb -or (Get-WebTagsFor $_))
        } | Select-Object -First 1
        if ($newest) { $script:ServerTag = $newest }
    }
    if (-not $script:NowWeb) { return }
    if ($WebVersion) {
        if ($WebVersion -cnotin (Get-Tags 'client')) { Fail "There is no web version $WebVersion for your license." }
        $script:WebTag = $WebVersion
    } else {
        $works = @(Get-WebTagsFor $script:ServerTag)
        if ($works -and (Test-Newer $works[0] $script:NowWeb)) { $script:WebTag = $works[0] }
    }
}

# Reads an archive to the end, so a broken one is found now and not when it is needed, and moves it.
$ArchiveCheck = @'
#@python archive_check
'@

# A backup that daily cleaning doesn't touch, and a copy of the settings, which are not in it.
function New-Backup {
    Say 'Making a backup'
    $script:Stamp = [DateTime]::UtcNow.ToString('yyyyMMddTHHmmssZ')
    $done = Invoke-Manage @('backup', '--label', 'before-update')
    Add-LogLine ($done.Out + $done.Error)
    if ($done.Code -ne 0 -or $done.Out -notmatch '(?m)^Backup written to (\S+)') { return $false }
    $backup = "/backups/updates/$($script:Stamp).tar.gz"
    $checked = Invoke-Compose @('exec', '-T', 'api', 'python', '-', $Matches[1], $backup) $ArchiveCheck
    if ($checked.Code -ne 0) { Add-LogLine ($checked.Out + $checked.Error); return $false }
    $new = Join-Path $script:Dir 'previous.new'
    if (Test-Path -LiteralPath $new) { Remove-Item -LiteralPath $new -Recurse -Force }
    [void](New-Item -ItemType Directory -Path $new)
    foreach ($name in '.env', 'compose.yml', 'nginx.conf.template', '.pennypusher') { Copy-Item -LiteralPath (Join-Path $script:Dir $name) -Destination $new }
    Write-Lines (Join-Path $new 'about') @("backup=$backup", "server=$($script:NowServer)", "web=$($script:NowWeb)")
    Good 'Backup made and checked'
    $true
}

function Confirm-DatabaseReset {
    if ((Get-Mark 'database') -ne 'external' -or $ResetExternalDatabase -or $env:PP_RESET_EXTERNAL_DATABASE) { return $true }
    if (-not $script:Interactive) { return $false }
    Say ''
    Warn 'Going back means changing your external database.'
    Say "PennyPusher's tables in `"$(Get-EnvValue 'DB_NAME')`" on $(Get-EnvValue 'DB_HOST') are deleted and filled again from the backup."
    Say 'So is every table that was added to this database since that backup, also by another program.'
    (Ask 'Type "reset my database" to go on, or press Enter to do it yourself later') -eq 'reset my database'
}

# The version to go back to has to be on this computer before anything is stopped.
function Get-PreviousVersion {
    $server = Get-Previous 'server'
    $web = Get-Previous 'web'
    ((Test-Image "${ServerImage}:$server") -or (Get-Image $ServerImage $server '')) -and
    (-not $web -or (Test-Image "${WebImage}:$web") -or (Get-Image $WebImage $web ''))
}

# Puts back the version, settings and data from before the update.
function Restore-Previous {
    $backup = Get-Previous 'backup'
    $version = Get-Previous 'server'
    Title "Going back to $version"
    # Docker may not be able to read the setup files of a refresh that was stopped halfway.
    if ((Get-Mark 'setup') -eq 'changing') { Restore-SetupFiles }
    [void](Invoke-Compose @('stop'))
    if (-not (Confirm-DatabaseReset)) {
        Fail 'PennyPusher is stopped, and your external database was not touched.' @(
            "The backup is $backup, in the backups folder.",
            "To go back later, run: $RunScript $(Quote (Join-Path $script:Dir 'update.ps1')) -Rollback",
            "To do it by hand: $Docs/manage/update#going-back-by-hand")
    }
    [void](Invoke-Compose @('down', '--remove-orphans'))
    foreach ($name in '.env', 'compose.yml', 'nginx.conf.template', '.pennypusher') { Copy-Item -LiteralPath (Join-Path $script:Dir "previous/$name") -Destination (Join-Path $script:Dir $name) -Force }
    $setupBefore = Join-Path $script:Dir 'setup-before'
    if (Test-Path -LiteralPath $setupBefore) { Remove-Item -LiteralPath $setupBefore -Recurse -Force }
    # Until this is done, the database can be empty. Nothing else may start then, and no backup may be deleted.
    Set-Mark 'state' 'going-back'
    # Only what the restore needs. The old version must not start before the old data is back.
    $needed = if ((Get-Mark 'database') -eq 'mariadb') { 'database', 'redis' } else { , 'redis' }
    if (-not (Invoke-ComposeLogged (@('up', '-d', '--wait') + $needed))) { return $false }
    Say 'Putting the data back'
    $done = Invoke-ManageAlone @('restore', $backup, '--yes', '--rebuild')
    Add-LogLine ($done.Out + $done.Error)
    if ($done.Code -ne 0) { return $false }
    if (-not (Invoke-ComposeLogged @('up', '-d', '--remove-orphans')) -or (Wait-Ready ($version -replace '-beta$', '')) -ne 0) { return $false }
    Set-Mark 'state' 'installed'
    $true
}

function Restore-Everything([string]$Broken) {
    Write-ContainerLogs
    Warn "Version $Broken doesn't work here. Everything is put back as it was."
    if (-not (Restore-Previous)) { Fail-GoingBack }
    Remove-Item -LiteralPath (Join-Path $script:Dir 'previous') -Recurse -Force
    Fail "The update did not work. PennyPusher runs version $(Get-EnvValue 'SERVER_IMAGE_TAG') again, with all your data." @('Please send us the file below.')
}

# An update or a way back that was stopped halfway, for example because the computer was switched off.
function Complete-Started {
    $state = Get-Mark 'state'
    if ($state -eq 'going-back') {
        Warn 'Going back to an older version was stopped halfway. That has to be finished first.'
        $script:Rollback = $true
    } elseif ($state -eq 'updating' -and -not $script:Rollback) {
        Warn 'The last update was stopped halfway. Going on with it.'
        $tag = Get-EnvValue 'SERVER_IMAGE_TAG'
        if (-not (Invoke-ComposeLogged @('up', '-d', '--remove-orphans')) -or (Wait-Ready ($tag -replace '-beta$', '')) -ne 0) { Restore-Everything $tag }
        Set-Mark 'state' 'installed'
        Good "PennyPusher runs version $tag"
    }
    if (-not $script:Rollback) { Complete-SetupFiles }
}

function Fail-GoingBack {
    Write-ContainerLogs
    Fail 'Going back did not work either. PennyPusher is not running.' @(
        "Your data is safe in the backup $(Get-Previous 'backup'), in the backups folder. Don't delete it.",
        "You can try again: $RunScript $(Quote (Join-Path $script:Dir 'update.ps1')) -Rollback",
        "Please send us the file below. $Docs/manage/update#going-back-by-hand")
}

function Start-Rollback {
    if (-not (Test-Path -LiteralPath (Join-Path $script:Dir 'previous/about'))) { Fail 'There is nothing to go back to.' @('This folder has no backup of an update.') }
    Title "Go back to server $(Get-Previous 'server')"
    Warn "Everything that was added or changed since $([IO.Path]::GetFileName((Get-Previous 'backup')) -replace '\.tar\.gz$', '') (UTC) is lost."
    if ($script:Interactive) { if (-not (Ask-YesNo 'Go back?' $false)) { Fail 'Stopped.' @('Nothing was changed.') } }
    elseif (-not $Yes) { Fail 'This needs -Yes when there is nobody to ask.' }
    if (-not (Get-PreviousVersion)) { Fail "Version $(Get-Previous 'server') could not be downloaded." @('Nothing was changed. Check your internet connection and try again.') }
    if (-not (Restore-Previous)) { Fail-GoingBack }
    Remove-Item -LiteralPath (Join-Path $script:Dir 'previous') -Recurse -Force
    Good "PennyPusher runs version $(Get-EnvValue 'SERVER_IMAGE_TAG') again"
}

function Get-DatabaseImage([string]$Path) { Read-Lines $Path | ForEach-Object { if ($_ -match '^ *image: *(mariadb:.*)$') { $Matches[1].Trim() } } }

# The scripts and setup files of this release, when PennyPusher itself is up to date. Otherwise a mistake in them would stay
# until the next version of PennyPusher.
#
# While the mark "setup" is "changing", the new files never worked yet and the old ones are in setup-before. Whatever stops
# this, Complete-SetupFiles puts those back.
function Update-SetupFiles {
    if (-not (Test-Release $InstallerVersion) -or -not ($script:Interactive -or $Yes)) { return }
    $known = Get-Mark 'installer'
    if ((Test-Release $known) -and -not (Test-Newer $InstallerVersion $known)) { return }
    $setup = Get-Mark 'setup'
    if ($setup -eq "later-$InstallerVersion") { return }
    if ($setup -eq "failed-$InstallerVersion" -and -not $script:Interactive) {
        # A scheduled update would otherwise try this again every night.
        Warn "The setup files of version $InstallerVersion didn't work here before. To try them again, run this without -Yes."
        return
    }
    if (-not (Test-Running)) {
        Note 'PennyPusher is stopped, so it stays as it is. Its setup files are renewed when you run this while it runs.'
        return
    }
    Get-Bundle
    $compose = Join-Path $script:Dir 'compose.yml'
    $bundled = Join-Path $script:Work "bundle/compose.$(Get-Mark 'database').yml"
    if ((Test-Ours 'compose.yml' 'compose_sum' $bundled) -and "$(Get-DatabaseImage $compose)" -ne "$(Get-DatabaseImage $bundled)") {
        Note 'The newer setup files bring another version of the database. That waits for the next update, which makes a backup first.'
        Set-Mark 'setup' "later-$InstallerVersion"
        return
    }
    $old = Join-Path $script:Dir 'setup-before'
    foreach ($folder in $old, "$old.new") { if (Test-Path -LiteralPath $folder) { Remove-Item -LiteralPath $folder -Recurse -Force } }
    [void](New-Item -ItemType Directory -Path "$old.new")
    # Before the copy, so that the copy says it too.
    Set-Mark 'setup' 'changing'
    foreach ($name in $SetupFiles) { Copy-Item -LiteralPath (Join-Path $script:Dir $name) -Destination "$old.new" }
    Move-Item -LiteralPath "$old.new" -Destination $old
    Install-Files (Get-Mark 'database')
    $changed = $false
    foreach ($name in 'compose.yml', 'nginx.conf.template') {
        if ((Get-FileHash -LiteralPath (Join-Path $script:Dir $name)).Hash -ne (Get-FileHash -LiteralPath (Join-Path $old $name)).Hash) { $changed = $true }
    }
    if ($changed) {
        Say 'The setup files are newer. PennyPusher is away for a moment.'
        if (-not (Restart-WithFiles ($script:NowServer -replace '-beta$', ''))) {
            Write-ContainerLogs
            Restore-SetupFiles
            $works = Restart-WithFiles
            Set-Mark 'setup' "failed-$InstallerVersion"
            Remove-Item -LiteralPath $old -Recurse -Force
            if (-not $works) { Fail "The new setup files don't work here. The old ones are back, but PennyPusher doesn't answer with them either." @('Your data was not touched. Please send us the file below.') }
            Fail "The new setup files don't work here. PennyPusher runs with the old ones again." @('Please send us the file below.')
        }
    }
    Set-Mark 'installer' $script:FilesVersion
    Set-Mark 'setup' 'finished'
    Remove-Item -LiteralPath $old -Recurse -Force
    Good "The scripts and setup files are version $($script:FilesVersion)"
}

# They have the mark "changing" too, so until that is taken away, the next run does this again.
function Restore-SetupFiles {
    $old = Join-Path $script:Dir 'setup-before'
    if (-not (Test-Path -LiteralPath $old)) { return }
    foreach ($file in @('compose.yml', 'compose_sum', 'compose.changed.yml'), @('nginx.conf.template', 'nginx_sum', 'nginx.conf.changed.template')) {
        $name, $mark, $kept = $file
        # Somebody may have changed the new one after the interruption.
        $now = (Get-FileHash -LiteralPath (Join-Path $script:Dir $name)).Hash
        if ($now -ne (Get-Mark $mark) -and $now -ne (Get-FileHash -LiteralPath (Join-Path $old $name)).Hash) {
            Copy-Item -LiteralPath (Join-Path $script:Dir $name) -Destination (Join-Path $script:Dir $kept) -Force
            Warn "You changed $name. Your version is now in $kept."
        }
    }
    foreach ($name in $SetupFiles) { Copy-Item -LiteralPath (Join-Path $old $name) -Destination (Join-Path $script:Dir $name) -Force }
}

# When renewing the setup files was stopped halfway.
function Complete-SetupFiles {
    if ((Get-Mark 'setup') -ne 'changing') { return }
    if ($Check) {
        Warn 'Renewing the setup files was stopped halfway. To finish it, run this without -Check.'
        return
    }
    $old = Join-Path $script:Dir 'setup-before'
    $there = Test-Path -LiteralPath $old
    if ($there) {
        Warn 'Renewing the setup files was stopped halfway. Putting the old ones back first.'
        Restore-SetupFiles
        # Without this container, somebody took PennyPusher down, for example to restore a backup by hand.
        if ((Invoke-Compose @('ps', '--all', '--quiet', 'api')).Out.Trim()) {
            # Not the end: a newer version of these files may be what repairs it.
            if (-not (Restart-WithFiles)) { Warn "PennyPusher doesn't answer with the old setup files." }
        }
    }
    Set-Mark 'setup' 'finished'
    if ($there) { Remove-Item -LiteralPath $old -Recurse -Force }
}

if ($Help) { Get-Help $PSCommandPath -Detailed; exit 0 }
if ($Yes -or $env:PP_YES) { $Yes = $true; $script:Interactive = $false }
New-Work
# Not $Dir: that is the same variable as the folder in the shared part, which starts empty.
Find-Installation $PSBoundParameters['Dir']
if ((Get-Mark 'state') -notin 'installed', 'updating', 'going-back') { Fail "The installation in $($script:Dir) is not finished." @('Run install.ps1 again first.') }
Start-Log 'update'
Confirm-Docker
Complete-Started
$script:NowServer = Get-EnvValue 'SERVER_IMAGE_TAG'
$script:NowWeb = if (Get-EnvValue 'WEB_UPSTREAM') { '' } else { Get-EnvValue 'WEB_IMAGE_TAG' }

# Going back has to work without internet, and with the script that made the backup.
if ($Rollback) { Start-Rollback; Remove-Work; exit 0 }
# The new script runs in a temporary folder, so it can't find PennyPusher beside it.
$options = [hashtable]$PSBoundParameters
$options['Dir'] = $script:Dir
Use-NewestScript 'update.ps1' $options ($Check -or -not ($script:Interactive -or $Yes))

if (-not (Test-License $script:LicenseKey)) { Fail "Your license doesn't work any more." @("Look it up at $Portal, or write to $Support. PennyPusher was not changed.") }
Select-Update
if ($script:ServerTag -eq $script:NowServer -and $script:WebTag -eq $script:NowWeb) {
    Good "You have the newest version: server $($script:NowServer)$(if ($script:NowWeb) { ", web $($script:NowWeb)" })"
    if (-not $Check) { Update-SetupFiles }
    Remove-Work
    exit 0
}
Title 'Update'
Write-Host ('  {0,-12} {1}  ->  {2}' -f 'Server', $script:NowServer, $script:ServerTag)
if ($script:NowWeb) { Write-Host ('  {0,-12} {1}  ->  {2}' -f 'Web client', $script:NowWeb, $script:WebTag) }
Say "  What's new: $Docs/server/latest/reference/release-notes"
if ($Check) { Remove-Work; exit 0 }
if ((Get-Channel $script:NowServer) -eq 'stable' -and (Get-Channel $script:ServerTag) -eq 'beta') {
    Warn "This is a beta version. You can't go from it to a stable one until that has everything the beta has."
}
if ($script:Interactive) { if (-not (Ask-YesNo 'Update now? PennyPusher is away for a few minutes' $true)) { Fail 'Stopped.' @('Nothing was changed.') } }
elseif (-not $Yes) { Fail 'This needs -Yes when there is nobody to ask.' }

if (-not (Get-ServerState)) {
    Say 'PennyPusher is not running. Starting it, because only then it can make a backup.'
    [void](Invoke-ComposeLogged @('up', '-d'))
    if ((Wait-Ready) -ne 0) { Fail "PennyPusher doesn't start, so it can't make a backup." @("Nothing was changed. See $Docs/manage/troubleshooting") }
}
$needed = if ($env:PP_NEED_MEGABYTES) { [int]$env:PP_NEED_MEGABYTES } else { 2500 }
$free = Get-FreeMegabytes (Get-FullPath (Get-EnvValue 'BACKUPS_LOCATION'))
if ($free -lt $needed) { Fail 'There is not enough free space for an update.' @("It needs about 2.5 GB. Free: $free MB. Nothing was changed.") }

Get-Bundle
if (-not (Get-Images $script:ServerTag $script:WebTag)) { Fail 'The new version could not be downloaded.' @('Nothing was changed. Try again later.') }

# From here nobody can add anything, so the backup has everything.
Title 'Updating'
[void](Invoke-ComposeLogged @('stop', 'proxy'))
[void](Invoke-Compose @('stop', 'worker', 'beat'))
if (-not (New-Backup)) {
    if ((Invoke-ComposeLogged @('up', '-d')) -and (Wait-Ready) -eq 0) { Fail 'The backup did not work, so nothing was updated.' @('PennyPusher runs again as before.') }
    Fail 'The backup did not work, so nothing was updated.' @("PennyPusher is stopped. Start it with: docker compose up -d, in $($script:Dir)")
}
$oldest = @("${ServerImage}:$(Get-Previous 'server')", "${WebImage}:$(Get-Previous 'web')")
$previous = Join-Path $script:Dir 'previous'
if (Test-Path -LiteralPath $previous) { Remove-Item -LiteralPath $previous -Recurse -Force }
Move-Item -LiteralPath (Join-Path $script:Dir 'previous.new') -Destination $previous

Set-Mark 'state' 'updating'
Install-Files (Get-Mark 'database')
Set-EnvValue 'SERVER_IMAGE_TAG' $script:ServerTag
if ($script:NowWeb) { Set-EnvValue 'WEB_IMAGE_TAG' $script:WebTag }
Set-Mark 'installer' $script:FilesVersion
$works = (Invoke-ComposeLogged @('up', '-d', '--remove-orphans')) -and ((Wait-Ready ($script:ServerTag -replace '-beta$', '')) -eq 0)
if (-not $works) { Restore-Everything $script:ServerTag }
Set-Mark 'state' 'installed'

# Backups of earlier updates are not needed any more.
[void](Invoke-Compose @('exec', '-T', 'api', 'find', '/backups/updates', '-name', '*.tar.gz', '!', '-name', "$($script:Stamp).tar.gz", '-delete'))
# The version from before this update stays, so that going back works without internet. The one before that can go.
$inUse = "${ServerImage}:$($script:NowServer)", "${ServerImage}:$($script:ServerTag)", "${WebImage}:$($script:NowWeb)", "${WebImage}:$($script:WebTag)"
$oldest | Where-Object { $_ -notlike '*:' -and $_ -notin $inUse } | ForEach-Object { [void](Remove-Image $_) }
Good "PennyPusher runs server $($script:ServerTag)$(if ($script:NowWeb) { " and web $($script:WebTag)" })"
Note "Something wrong with it? This goes back: $RunScript $(Quote (Join-Path $script:Dir 'update.ps1')) -Rollback"
Remove-Work
exit 0
