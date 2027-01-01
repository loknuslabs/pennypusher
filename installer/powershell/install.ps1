<#
.SYNOPSIS
Installs PennyPusher on Windows. https://pennypusher.net/docs/install/first-run

.DESCRIPTION
Without options it asks what it needs to know. Every option can also be a line in a settings file, or an environment
variable: -Database sqlite is the same as PP_DATABASE=sqlite. The license key and passwords are never options, because
options can be seen by other programs: use a file.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File install.ps1

.EXAMPLE
powershell -ExecutionPolicy Bypass -File install.ps1 -Yes -AcceptTerms -LicenseFile key.txt -Database mariadb
#>
[CmdletBinding()]
param(
    # File with your license key in it. The environment variable PP_LICENSE_KEY works too.
    [string]$LicenseFile,
    # You have read and accept the terms and policies. Needed without prompts.
    [switch]$AcceptTerms,
    # Such as 2.63.0-beta. Without it, the newest your license allows.
    [string]$ServerVersion,
    # Such as 3.40.0-beta. Without it, the newest that works with the server.
    [string]$WebVersion,
    # Leave out the web client.
    [switch]$ServerOnly,
    # Where PennyPusher goes.
    [string]$Dir,
    # Other places for uploaded documents and backups.
    [string]$DocumentsDir,
    [string]$BackupsDir,
    # Port on this computer. Without it, the first free one from 8080.
    [string]$Port,
    # Extra addresses it is opened at, separated by commas.
    [string]$Address,
    # You have a reverse proxy that serves PennyPusher at this https:// address.
    [string]$HttpsAddress,
    # Other devices can't connect.
    [switch]$ThisComputerOnly,
    # sqlite, mariadb or external.
    [string]$Database,
    [string]$DbHost,
    [string]$DbPort,
    [string]$DbName,
    [string]$DbUser,
    [string]$DbPasswordFile,
    # preferred, required or verify.
    [string]$DbEncryption,
    # Certificate file of the database provider.
    [string]$DbCertificate,
    # local, or s3 for S3, Cloudflare R2 and MinIO.
    [string]$Storage,
    [string]$S3Bucket,
    [string]$S3Endpoint,
    [string]$S3Region,
    [string]$S3KeyId,
    [string]$S3SecretFile,
    # link: you make the account in your browser. password: made here, shown once.
    [string]$Admin,
    [string]$AdminName,
    # Hour of the daily backup, 0 to 23, UTC.
    [string]$BackupHour,
    # Read answers from this file.
    [string]$Settings,
    # Don't ask anything. Stops where an answer is missing.
    [switch]$Yes,
    # Use this script, also when there is a newer version of it.
    [switch]$KeepScript,
    [switch]$Help
)

#@include common.ps1

$Names = 'LICENSE_KEY LICENSE_FILE ACCEPT_TERMS SERVER_VERSION WEB_VERSION SERVER_ONLY DIR DOCUMENTS_DIR BACKUPS_DIR PORT ADDRESS HTTPS_ADDRESS THIS_COMPUTER_ONLY DATABASE DB_HOST DB_PORT DB_NAME DB_USER DB_PASSWORD DB_PASSWORD_FILE DB_ENCRYPTION DB_CERTIFICATE STORAGE S3_BUCKET S3_ENDPOINT S3_REGION S3_KEY_ID S3_SECRET S3_SECRET_FILE ADMIN ADMIN_NAME BACKUP_HOUR YES INSTALL_DOCKER KEEP_SCRIPT' -split ' '

# What was given, from an option, the environment or the settings file, in that order.
$Given = @{}
function Read-Settings([hashtable]$Options) {
    foreach ($name in $Names) { $value = [Environment]::GetEnvironmentVariable("PP_$name"); if ($value) { $Given[$name] = $value } }
    foreach ($option in $Options.GetEnumerator()) {
        $name = ($option.Key -creplace '([a-z0-9])([A-Z])', '$1_$2').ToUpperInvariant()
        if ($name -in $Names -and "$($option.Value)") { $Given[$name] = if ($option.Value -is [switch]) { 'yes' } else { [string]$option.Value } }
    }
    if ($Settings) {
        if (-not (Test-Path -LiteralPath $Settings)) { Fail "The settings file $Settings can't be read." }
        foreach ($line in Read-Lines $Settings) {
            if (-not $line -or $line.StartsWith('#')) { continue }
            if ($line -notmatch '^PP_([A-Z0-9_]+)=') { Fail "This line in $Settings is not a setting: $(($line -split '=')[0])" }
            $name = $Matches[1]
            if ($name -notin $Names) { Fail "$Settings has an unknown setting: PP_$name" @('See -Help.') }
            if (-not $Given[$name]) { $Given[$name] = Get-EnvValue "PP_$name" $Settings }
        }
    }
    if ($Given.YES) { $script:Interactive = $false }
}

function Test-Port([string]$Value) { $Value -match '^\d{1,5}$' -and [int]$Value -ge 1 -and [int]$Value -le 65535 }

function Test-Settings {
    $allowed = @{ DATABASE = 'sqlite', 'mariadb', 'external'; STORAGE = 'local', 's3'; ADMIN = 'link', 'password'; DB_ENCRYPTION = 'preferred', 'required', 'verify' }
    foreach ($name in $allowed.Keys) {
        if ($Given[$name] -and $Given[$name] -cnotin $allowed[$name]) { Fail "PP_$name can't be `"$($Given[$name])`"." @("Use one of: $($allowed[$name] -join ' ')") }
    }
    foreach ($name in 'PORT', 'DB_PORT') { if ($Given[$name] -and -not (Test-Port $Given[$name])) { Fail "PP_$name has to be a number from 1 to 65535." } }
    if ($Given.BACKUP_HOUR -and $Given.BACKUP_HOUR -notmatch '^(\d|1\d|2[0-3])$') { Fail 'The backup hour has to be from 0 to 23.' }
    if ($Given.HTTPS_ADDRESS) {
        if ($Given.HTTPS_ADDRESS -notmatch '^https://.') { Fail 'The https address has to start with https://' }
        $Given.HTTPS_ADDRESS = $Given.HTTPS_ADDRESS.TrimEnd('/')
    }
}

# --- 1. The computer --------------------------------------------------------------------------------------------------

function Test-Computer {
    if (-not $OnWindows -and -not $env:PP_BUNDLE) { Fail 'This script is for Windows.' @("On Linux and macOS, use install.sh: $Docs/install/first-run") }
    if (-not [Environment]::Is64BitOperatingSystem) { Fail 'PennyPusher needs a 64-bit version of Windows.' }
    if ($OnWindows -and [Environment]::OSVersion.Version.Build -lt 19045) {
        Fail 'This version of Windows is too old for Docker.' @('Install the latest updates of Windows 10 or 11, then run this again.')
    }
}

function Install-Docker {
    $page = 'https://docs.docker.com/desktop/setup/install/windows-install/'
    if (-not $OnWindows) { Fail 'Docker is not installed on this computer.' }
    Say 'Docker Desktop is not installed. PennyPusher runs in it.'
    Say "It is free for personal use. Its terms are Docker's own: https://www.docker.com/legal/docker-subscription-service-agreement"
    if (-not $script:Interactive) { Fail 'Docker Desktop is needed first.' @("Get it from $page") }
    # Docker Desktop runs in WSL 2, a part of Windows that is off by default.
    if ((Invoke-Program 'wsl.exe' @('--status')).Code -ne 0) {
        Say ''
        Say 'First a part of Windows has to be turned on: WSL 2, the Windows Subsystem for Linux.'
        if (-not (Ask-YesNo 'Turn it on now? Windows asks for permission, and you may have to restart' $true)) { Fail 'Docker Desktop needs WSL 2.' @('See https://learn.microsoft.com/windows/wsl/install') }
        try { Start-Process wsl.exe -ArgumentList '--install', '--no-distribution' -Verb RunAs -Wait } catch { Fail 'WSL 2 was not turned on.' @('See https://learn.microsoft.com/windows/wsl/install') }
        if ((Invoke-Program 'wsl.exe' @('--status')).Code -ne 0) { Fail 'Windows has to restart now.' @('Restart this computer, then run this again. It goes on from here.') }
    }
    if ((Have 'winget') -and (Ask-YesNo 'Install Docker Desktop now with winget, from Microsoft?' $true)) {
        & winget install --exact --id Docker.DockerDesktop --source winget --accept-source-agreements | Out-Host
        if ($LASTEXITCODE -ne 0) { Fail 'winget could not install Docker Desktop.' @("Get it from $page") }
        Start-Process (Join-Path $env:ProgramFiles 'Docker\Docker\Docker Desktop.exe') -ErrorAction SilentlyContinue
        Fail 'Docker Desktop is installed. One more step.' @('Accept its terms in the window that opens, and wait until it says that it is running.', 'If it asks you to sign out or restart, do that.', 'Then open a new PowerShell window and run this again.')
    }
    Open-Link $page
    Fail 'Docker Desktop is needed first.' @("Get it from $page", 'Open it once, accept its terms, then open a new PowerShell window and run this again.')
}

# --- 2. License and terms ---------------------------------------------------------------------------------------------

function Read-License {
    $key = [string]$Given.LICENSE_KEY
    if (-not $key -and $Given.LICENSE_FILE) {
        if (-not (Test-Path -LiteralPath $Given.LICENSE_FILE)) { Fail "The file with the license key can't be read: $($Given.LICENSE_FILE)" }
        $key = [IO.File]::ReadAllText((Resolve-Path -LiteralPath $Given.LICENSE_FILE).ProviderPath) -replace '\s', ''
    }
    if (-not $key -and $script:Interactive) { Show-LicenseHelp }
    for ($tries = 1; ; $tries++) {
        if (-not $key) {
            if (-not $script:Interactive) { Fail 'There is no license key.' @("Use -LicenseFile or PP_LICENSE_KEY. Your key is at $Portal") }
            $key = (Ask-Hidden "Your license key (it doesn't show while you type or paste)") -replace '\s', ''
            if (-not $key) { Fail "PennyPusher can't be installed without a license key." @("Look for the email with your key, or at $Portal") }
        }
        Add-Secret $key
        if (Test-License $key) { Good 'Your license works'; $script:LicenseKey = $key; return }
        Warn "This license key doesn't work."
        Say "It may be mistyped or expired, or you haven't accepted the terms at $Portal yet."
        if (-not $script:Interactive -or $tries -ge 5) { Fail "PennyPusher can't be installed without a working license key." @("Check it at $Portal, or write to $Support") }
        $key = ''
    }
}

$Terms = [ordered]@{
    'Terms' = 'https://pennypusher.net/terms'
    'Privacy policy' = 'https://pennypusher.net/privacy'
    'License agreement (EULA)' = 'https://pennypusher.net/eula'
    'Acceptable use' = 'https://pennypusher.net/acceptable-use'
    'Disclaimer' = 'https://pennypusher.net/disclaimer'
    'License portal terms' = 'https://lokstep.net/policies/terms'
    'License portal privacy' = 'https://lokstep.net/policies/privacy'
}

function Confirm-Terms {
    if (-not $Given.ACCEPT_TERMS) {
        if (-not $script:Interactive) { Fail 'The terms have to be accepted first.' @('Read them at https://pennypusher.net/terms, then add -AcceptTerms.') }
        Title 'Terms and policies'
        foreach ($item in $Terms.GetEnumerator()) { Write-Host ('  {0,-26} {1}' -f $item.Key, $item.Value) }
        Say ''
        Say 'PennyPusher is beta software. It can have mistakes, so keep backups. It gives no financial advice.'
        if ((Ask 'Do you accept these terms and policies? Type yes to go on') -ne 'yes') { Fail "PennyPusher can't be installed without accepting the terms." @('Nothing was installed.') }
        Good 'Accepted'
    }
    $script:TermsAccepted = [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ')
}

# --- 3. Choices -------------------------------------------------------------------------------------------------------

function Test-PortInUse([int]$Number) {
    $client = New-Object Net.Sockets.TcpClient
    try { $client.ConnectAsync('127.0.0.1', $Number).Wait(500) -and $client.Connected } catch { $false } finally { $client.Close() }
}

# Windows keeps ranges of ports for itself. Docker can't use those either, though nothing answers there.
function Test-PortReserved([int]$Number) {
    if (-not $OnWindows) { return $false }
    foreach ($line in (Invoke-Program 'netsh' @('interface', 'ipv4', 'show', 'excludedportrange', 'protocol=tcp')).Out -split "`n") {
        if ($line -match '^\s*(\d+)\s+(\d+)' -and $Number -ge [int]$Matches[1] -and $Number -le [int]$Matches[2]) { return $true }
    }
    $false
}
function Test-PortTaken([int]$Number) { (Test-PortInUse $Number) -or (Test-PortReserved $Number) }
function Get-FreePort([int]$Number) { while (Test-PortTaken $Number) { $Number++ }; $Number }

function Select-Port {
    $wanted = $Given.PORT
    if ($wanted) {
        if (-not (Test-PortTaken $wanted)) { return }
        $suggestion = Get-FreePort $wanted
        if (-not $script:Interactive) { Fail "Port $wanted is already used by another program." @("Port $suggestion is free.") }
        Warn "Port $wanted is already used by another program."
    } else {
        $busy = 80, 443, 8000, 8080, 8081 | Where-Object { Test-PortTaken $_ }
        if ($busy) { Note "Already in use on this computer: $($busy -join ' ')" }
        $suggestion = Get-FreePort 8080
    }
    if (-not $script:Interactive -or ($script:Mode -eq 'quick' -and -not $wanted)) { $Given.PORT = "$suggestion"; return }
    while ($true) {
        $reply = Ask 'Port for PennyPusher on this computer' "$suggestion"
        if (-not (Test-Port $reply)) { Say 'Type a number from 1 to 65535.' }
        elseif (Test-PortTaken $reply) { Say "Port $reply is already used. $(Get-FreePort $reply) is free." }
        else { $Given.PORT = $reply; return }
    }
}

function Get-HomeAddress {
    if (-not $OnWindows) { return '' }
    try { [string](Get-NetIPConfiguration | Where-Object { $_.IPv4DefaultGateway -and $_.NetAdapter.Status -eq 'Up' } | Select-Object -First 1).IPv4Address.IPAddress } catch { '' }
}

# Folders where databases get damaged or that belong to the system.
function Get-FolderProblem([string]$Path) {
    $full = [IO.Path]::GetFullPath($Path)
    if ($full -eq [IO.Path]::GetPathRoot($full)) { return 'It is a whole disk. Use a folder on it.' }
    $full = $full.TrimEnd('\', '/')
    foreach ($folder in $env:SystemRoot, $env:ProgramFiles, ${env:ProgramFiles(x86)}) {
        if ($folder -and ($full -eq $folder -or $full.StartsWith("$folder\", 'OrdinalIgnoreCase'))) { return 'It belongs to the system.' }
    }
    if ($full -eq "$HOME".TrimEnd('\', '/')) { return 'Your own folder itself would get mixed up with it. Use a new folder inside it.' }
    if ($full -match '[\\/](OneDrive|Dropbox|iCloud|Google Drive|My Drive)') { return 'Files in it are synced to the internet, which damages a database and shares your data.' }
    if ($OnWindows -and $full.StartsWith('\\')) { return "Docker can't use a folder on the network." }
    if ((Test-Path -LiteralPath $full) -and -not (Test-Path -LiteralPath (Join-Path $full '.pennypusher')) -and (Get-ChildItem -LiteralPath $full -Force | Select-Object -First 1)) { return 'There are other files in it.' }
    ''
}

function Select-Folder {
    $folder = if ($Given.DIR) { $Given.DIR } else { Get-DefaultFolder }
    $asks = $script:Mode -eq 'custom' -and -not $Given.DIR
    while ($true) {
        if ($asks) { $folder = Ask 'Folder for PennyPusher' $folder }
        $folder = Get-AbsolutePath $folder
        $problem = Get-FolderProblem $folder
        if (-not $problem) { break }
        if (-not $asks) { Fail "PennyPusher can't go in $folder." @($problem, 'Choose another one with -Dir.') }
        Warn "PennyPusher can't go in $folder. $problem"
        $folder = Get-DefaultFolder
    }
    $script:Dir = $folder
    $needed = if ($env:PP_NEED_MEGABYTES) { [int]$env:PP_NEED_MEGABYTES } else { 4000 }
    $free = Get-FreeMegabytes $folder
    if ($free -lt $needed) { Fail "There is not enough free space for $folder." @("PennyPusher needs about 4 GB to start with. Free: $free MB.") }
}

function Select-Versions {
    $servers = Get-Tags 'server'
    if (-not $servers) { Fail 'Your license works, but there is no version for it yet.' @("Ask us: $Support") }
    $script:ServerTag = $servers | Where-Object { Get-WebTagsFor $_ } | Select-Object -First 1
    if (-not $script:ServerTag) { $script:ServerTag = $servers[0]; Warn 'No server and web version are recorded as working together yet.' }
    if ($Given.SERVER_VERSION) { $script:ServerTag = $Given.SERVER_VERSION }
    elseif ($script:Mode -eq 'custom') {
        $options = @($servers | Select-Object -First 8 | ForEach-Object { $_; if ($_ -like '*-beta') { "$_ (beta, for testing)" } else { $_ } })
        $script:ServerTag = Choose 'Which version of the server?' $script:ServerTag $options
    }
    if ($script:ServerTag -cnotin $servers) { Fail "Your license doesn't allow server version $($script:ServerTag), or it doesn't exist." @("You can use: $(($servers | Select-Object -First 8) -join ' ')") }
    $script:WebTag = ''
    if ($Given.SERVER_ONLY) { return }
    $works = @(Get-WebTagsFor $script:ServerTag)
    $clients = Get-Tags 'client'
    if ($Given.WEB_VERSION) { $script:WebTag = $Given.WEB_VERSION }
    elseif ($script:Mode -eq 'custom') {
        $list = @(if ($works) { $works } else { $clients }) | Select-Object -First 8
        $script:WebTag = Choose 'Which version of the web client?' "$(@($list)[0])" (@($list | ForEach-Object { $_; $_ }) + 'none', 'None: only the server')
        if ($script:WebTag -eq 'none') { $script:WebTag = ''; $Given.SERVER_ONLY = 'yes'; return }
    } elseif ($works) { $script:WebTag = $works[0] }
    if (-not $script:WebTag -or $script:WebTag -cnotin $clients) {
        $what = if ($script:WebTag) { $script:WebTag } else { "that works with server $($script:ServerTag)" }
        Fail "There is no web version $what." @("You can use: $(($clients | Select-Object -First 8) -join ' ')", 'Or install only the server with -ServerOnly.')
    }
    if ($script:WebTag -notin $works) {
        Warn "Web $($script:WebTag) and server $($script:ServerTag) are not recorded as working together."
        if ($script:Interactive) { if (-not (Ask-YesNo 'Use them anyway?' $false)) { Fail 'Stopped.' @('Nothing was installed.') } }
        elseif (-not $Given.SERVER_VERSION -or -not $Given.WEB_VERSION) { Fail 'Give both versions to use them together anyway.' @('-ServerVersion and -WebVersion') }
    }
}

function Select-Database {
    if (-not $Given.DATABASE) {
        $memory = 0L
        [void][long]::TryParse((Invoke-Program 'docker' @('info', '--format', '{{.MemTotal}}')).Out.Trim(), [ref]$memory)
        # A computer that is sold with 4 GB has a little less for programs.
        $suggestion = if ($memory -ge 3650000000) { 'mariadb' } else { 'sqlite' }
        $Given.DATABASE = if ($script:Mode -eq 'custom') {
            Choose 'Which database?' $suggestion @(
                'sqlite', 'SQLite: one file. Best for little memory',
                'mariadb', 'MariaDB, next to PennyPusher. Best for a normal computer or home server',
                'external', 'A MariaDB or MySQL database you already have, at home or with a provider')
        } else { $suggestion }
    }
    if ($Given.DATABASE -eq 'external') { Select-ExternalDatabase }
}

function Select-ExternalDatabase {
    if ($script:Interactive -and -not $Given.DB_HOST) {
        Say ''
        Say "How to make this database and find its details, at home or with a provider: $Docs/install/database"
        Say 'It has to be empty and only for PennyPusher.'
    }
    if (-not $Given.DB_HOST) { $Given.DB_HOST = Ask 'Address of the database server' }
    if (-not $Given.DB_HOST) { Fail 'The address of the database server is needed.' }
    if ($Given.DB_HOST -in 'localhost', '127.0.0.1') { $Given.DB_HOST = 'host.docker.internal'; Note 'From inside Docker, this computer is called host.docker.internal.' }
    foreach ($item in @('DB_PORT', 'Port', '3306'), @('DB_NAME', 'Name of the database', 'pennypusher'), @('DB_USER', 'User', 'pennypusher')) {
        if (-not $Given[$item[0]]) { $Given[$item[0]] = if ($script:Interactive) { Ask $item[1] $item[2] } else { $item[2] } }
    }
    if (-not (Test-Port $Given.DB_PORT)) { Fail 'The port of the database has to be a number from 1 to 65535.' }
    if (-not $Given.DB_PASSWORD -and $Given.DB_PASSWORD_FILE) {
        if (-not (Test-Path -LiteralPath $Given.DB_PASSWORD_FILE)) { Fail "The file with the database password can't be read." }
        $Given.DB_PASSWORD = [IO.File]::ReadAllText((Resolve-Path -LiteralPath $Given.DB_PASSWORD_FILE).ProviderPath).TrimEnd("`r", "`n")
    }
    if (-not $Given.DB_PASSWORD) { $Given.DB_PASSWORD = Ask-Hidden 'Password' }
    Add-Secret $Given.DB_PASSWORD
    if (-not $Given.DB_ENCRYPTION) {
        $Given.DB_ENCRYPTION = if ($Given.DB_CERTIFICATE -or -not $script:Interactive) { 'verify' } else {
            Choose 'Encrypt the connection to the database?' 'verify' @(
                'verify', 'Always, and check that it is the right server. For a provider or anything over the internet',
                'required', 'Always, without checking. For your own server with a certificate it made itself',
                'preferred', 'Only when the server offers it. For your own network')
        }
    }
    if ($Given.DB_ENCRYPTION -eq 'verify' -and -not $Given.DB_CERTIFICATE -and $script:Interactive) {
        $Given.DB_CERTIFICATE = (Ask 'Certificate file from the provider (Enter if there is none)').Trim('"')
    }
    if ($Given.DB_CERTIFICATE -and -not (Test-Path -LiteralPath $Given.DB_CERTIFICATE)) { Fail "The certificate file can't be read: $($Given.DB_CERTIFICATE)" }
}

function Select-Storage {
    if (-not $Given.STORAGE) {
        $Given.STORAGE = if ($script:Mode -eq 'custom') {
            Choose 'Where do uploaded documents, such as receipts, go?' 'local' @('local', 'On this computer', 's3', 'In S3, Cloudflare R2 or MinIO')
        } else { 'local' }
    }
    if ($Given.STORAGE -ne 's3') { return }
    if (-not $Given.S3_BUCKET) { $Given.S3_BUCKET = Ask 'Name of the bucket' }
    if (-not $Given.S3_ENDPOINT -and $script:Interactive) { $Given.S3_ENDPOINT = Ask 'Address of the service (Enter for Amazon S3)' }
    if (-not $Given.S3_REGION) { $Given.S3_REGION = if ($script:Interactive) { Ask 'Region' 'auto' } else { 'auto' } }
    if (-not $Given.S3_KEY_ID) { $Given.S3_KEY_ID = Ask 'Access key ID' }
    if (-not $Given.S3_SECRET -and $Given.S3_SECRET_FILE) { $Given.S3_SECRET = [IO.File]::ReadAllText((Resolve-Path -LiteralPath $Given.S3_SECRET_FILE).ProviderPath).Trim() }
    if (-not $Given.S3_SECRET) { $Given.S3_SECRET = Ask-Hidden 'Secret access key' }
    Add-Secret $Given.S3_SECRET
    if (-not $Given.S3_BUCKET -or -not $Given.S3_KEY_ID -or -not $Given.S3_SECRET) { Fail 'S3 needs a bucket, a key ID and a secret key.' }
}

function Select-Addresses {
    if ($script:Mode -eq 'custom' -and -not $Given.HTTPS_ADDRESS -and -not $Given.THIS_COMPUTER_ONLY) {
        $network = Choose 'Who will use PennyPusher, and how?' 'home' @(
            'home', 'Devices in my home network, at an http:// address',
            'proxy', 'I have a reverse proxy that gives it an https:// address',
            'computer', 'Only this computer')
        if ($network -eq 'computer') { $Given.THIS_COMPUTER_ONLY = 'yes' }
        while ($network -eq 'proxy' -and $Given.HTTPS_ADDRESS -notmatch '^https://.') {
            $Given.HTTPS_ADDRESS = (Ask 'The https:// address').TrimEnd('/')
            if ($Given.HTTPS_ADDRESS -notmatch '^https://.') { Say 'It has to start with https://' }
        }
    }
    $script:HomeAddress = ''
    # Behind https, browsers only send the sign-in over https. An http:// address would not work.
    $list = @(if ($Given.HTTPS_ADDRESS) { $Given.HTTPS_ADDRESS } else { "http://localhost:$($Given.PORT)" })
    if (-not $Given.HTTPS_ADDRESS -and -not $Given.THIS_COMPUTER_ONLY) {
        $address = Get-HomeAddress
        if ($address) { $script:HomeAddress = "http://${address}:$($Given.PORT)"; $list += $script:HomeAddress }
        $name = [Environment]::MachineName.ToLowerInvariant()
        if ($name -match '^[a-z0-9-]+$' -and $name -ne 'localhost') { $list += "http://${name}:$($Given.PORT)"; $list += "http://$name.local:$($Given.PORT)" }
    }
    if ($Given.ADDRESS) { $list += ($Given.ADDRESS -replace '\s', '') -split ',' }
    $script:Addresses = $list -join ','
}

# Makes a chosen folder one that only PennyPusher uses, because uninstalling can empty it. A folder with other files in
# it, such as a whole disk, gets a new folder called $Name.
function Set-OwnFolder([string]$Setting, [string]$Name) {
    if (-not $Given[$Setting]) { return }
    $path = Get-AbsolutePath $Given[$Setting]
    if ((Test-Path -LiteralPath $path) -and (Get-ChildItem -LiteralPath $path -Force | Select-Object -First 1)) {
        $path = Join-Path $path $Name
        if ((Test-Path -LiteralPath $path) -and (Get-ChildItem -LiteralPath $path -Force | Select-Object -First 1)) { Fail "There are already files in $path." @("Choose an empty folder, or one that doesn't exist yet.") }
        Note "There are other files in that folder, so PennyPusher uses $path."
    }
    $problem = Get-FolderProblem $path
    if ($problem) { Fail "PennyPusher can't use $path." @($problem) }
    $Given[$Setting] = $path
}

function Select-Places {
    if ($script:Mode -eq 'custom') {
        if (-not $Given.DOCUMENTS_DIR -and $Given.STORAGE -ne 's3') { $Given.DOCUMENTS_DIR = Ask 'Folder for documents' (Join-Path $script:Dir 'data\documents') }
        if (-not $Given.BACKUPS_DIR) { $Given.BACKUPS_DIR = Ask 'Folder for backups' (Join-Path $script:Dir 'data\backups') }
    }
    Set-OwnFolder 'DOCUMENTS_DIR' 'pennypusher-documents'
    Set-OwnFolder 'BACKUPS_DIR' 'pennypusher-backups'
    if ($Given.DOCUMENTS_DIR -and $Given.BACKUPS_DIR -and ((Test-Inside $Given.DOCUMENTS_DIR $Given.BACKUPS_DIR) -or (Test-Inside $Given.BACKUPS_DIR $Given.DOCUMENTS_DIR))) {
        Fail 'Documents and backups need a folder each.' @("One can't be in the other.")
    }
    if ($script:Mode -ne 'custom') { return }
    while (-not $Given.BACKUP_HOUR) {
        $reply = Ask 'Hour of the daily backup (0 to 23, UTC)' '3'
        if ($reply -match '^(\d|1\d|2[0-3])$') { $Given.BACKUP_HOUR = $reply } else { Say 'Type a number from 0 to 23.' }
    }
}

function Select-Admin {
    if (-not $Given.ADMIN) {
        $Given.ADMIN = if ($script:Interactive) {
            Choose 'How do you want to make the administrator, the first account?' 'link' @(
                'link', 'In my browser: I choose the name and password there (recommended)',
                'password', 'Here: make a random password and show it once')
        } else { 'link' }
    }
    if ($Given.ADMIN -eq 'password' -and -not $Given.ADMIN_NAME) { $Given.ADMIN_NAME = if ($script:Mode -eq 'custom') { Ask 'Name of the administrator' 'admin' } else { 'admin' } }
    if ($Given.ADMIN_NAME -and $Given.ADMIN_NAME -notmatch '^[A-Za-z0-9@.+_-]+$') { Fail 'The name of the administrator can only have letters, digits and @ . + - _' }
}

function Read-Choices {
    Title 'Choices'
    if ($script:Mode -eq 'custom') { Note 'Press Enter for the answer between brackets.' }
    Select-Versions
    Select-Database
    Select-Port
    Select-Addresses
    Select-Storage
    Select-Places
    Select-Admin
}

function Show-Choices {
    $kind = switch ($Given.DATABASE) { 'sqlite' { 'SQLite' } 'mariadb' { 'MariaDB, on this computer' } default { "$($Given.DB_NAME) on $($Given.DB_HOST):$($Given.DB_PORT) ($($Given.DB_ENCRYPTION) encryption)" } }
    Title 'This will be installed'
    $rows = [ordered]@{
        'Server' = $script:ServerTag
        'Web client' = $(if ($script:WebTag) { $script:WebTag } else { 'none' })
        'Folder' = $script:Dir
        'Database' = $kind
        'Address' = $script:Addresses -replace ',', ', '
        'Documents' = $(if ($Given.STORAGE -eq 's3') { "bucket $($Given.S3_BUCKET)" } elseif ($Given.DOCUMENTS_DIR) { $Given.DOCUMENTS_DIR } else { Join-Path $script:Dir 'data\documents' })
        'Daily backup' = "at $(if ($Given.BACKUP_HOUR) { $Given.BACKUP_HOUR } else { 3 }):00 UTC in $(if ($Given.BACKUPS_DIR) { $Given.BACKUPS_DIR } else { Join-Path $script:Dir 'data\backups' })"
        'Administrator' = $(if ($Given.ADMIN -eq 'link') { 'made in the browser' } else { "$($Given.ADMIN_NAME), with a random password" })
    }
    foreach ($row in $rows.GetEnumerator()) { Write-Host ('  {0,-16} {1}' -f $row.Key, $row.Value) }
}

# --- 4. Writing it down -----------------------------------------------------------------------------------------------

function Write-Settings {
    $file = Join-Path $script:Dir '.env'
    Copy-Item -LiteralPath (Join-Path $script:Dir '.env.example') -Destination $file -Force
    Protect-Path $file
    Set-EnvValue 'LOKSTEP_LICENSE_KEY' $script:LicenseKey
    Set-EnvValue 'SERVER_IMAGE_TAG' $script:ServerTag
    Set-EnvValue 'WEB_IMAGE_TAG' $script:WebTag
    Set-EnvValue 'PORT' $Given.PORT
    # Docker keeps installations apart by this name. Without it, a second one would replace the first.
    if ($script:Dir -ne (Get-DefaultFolder)) {
        $hash = [BitConverter]::ToUInt32([Security.Cryptography.SHA256]::Create().ComputeHash($Utf8.GetBytes($script:Dir.ToLowerInvariant())), 0)
        Set-EnvValue 'COMPOSE_PROJECT_NAME' "pennypusher-$hash"
    }
    Set-EnvValue 'SERVER_URL' $script:Addresses
    Set-EnvValue 'FRONTEND_URLS' $script:Addresses
    Set-EnvValue 'BACKUP_HOUR' $(if ($Given.BACKUP_HOUR) { $Given.BACKUP_HOUR } else { '3' })
    if ($Given.THIS_COMPUTER_ONLY) { Set-EnvValue 'LISTEN_ADDRESS' '127.0.0.1' }
    if (-not $script:WebTag) { Set-EnvValue 'COMPOSE_PROFILES' ''; Set-EnvValue 'WEB_UPSTREAM' 'api:8000' }
    Set-EnvValue 'DOCUMENTS_LOCATION' $(if ($Given.DOCUMENTS_DIR) { $Given.DOCUMENTS_DIR } else { './data/documents' })
    Set-EnvValue 'BACKUPS_LOCATION' $(if ($Given.BACKUPS_DIR) { $Given.BACKUPS_DIR } else { './data/backups' })
    if ($Given.DATABASE -eq 'mariadb') {
        $password = New-RandomText 32
        Add-Secret $password
        Set-EnvValue 'DB_PASSWORD' $password
    }
    if ($Given.DATABASE -eq 'external') {
        foreach ($name in 'DB_HOST', 'DB_PORT', 'DB_NAME', 'DB_USER', 'DB_PASSWORD') { Set-EnvValue $name $Given[$name] }
        Set-EnvValue 'DB_SSL_MODE' $Given.DB_ENCRYPTION
        $certificates = Join-Path $script:Dir 'certificates'
        [void](New-Item -ItemType Directory -Force -Path $certificates)
        if (-not $OnWindows) { & chmod 755 $certificates }
        if ($Given.DB_CERTIFICATE) {
            Copy-Item -LiteralPath $Given.DB_CERTIFICATE -Destination (Join-Path $certificates 'database-ca.pem') -Force
            if (-not $OnWindows) { & chmod 644 (Join-Path $certificates 'database-ca.pem') }
            Set-EnvValue 'DB_SSL_CA' '/certificates/database-ca.pem'
        }
    }
    if ($Given.STORAGE -eq 's3') {
        Set-EnvValue 'DOCUMENT_STORAGE_BACKEND' 's3'
        Set-EnvValue 'DOCUMENT_S3_BUCKET' $Given.S3_BUCKET
        if ($Given.S3_ENDPOINT) { Set-EnvValue 'DOCUMENT_S3_ENDPOINT_URL' $Given.S3_ENDPOINT }
        Set-EnvValue 'DOCUMENT_S3_REGION' $Given.S3_REGION
        Set-EnvValue 'DOCUMENT_S3_ACCESS_KEY_ID' $Given.S3_KEY_ID
        Set-EnvValue 'DOCUMENT_S3_SECRET_ACCESS_KEY' $Given.S3_SECRET
    }
}

function New-DataFolders {
    foreach ($name in 'DOCUMENTS_LOCATION', 'BACKUPS_LOCATION') {
        $folder = Get-FullPath (Get-EnvValue $name)
        [void](New-Item -ItemType Directory -Force -Path $folder)
        if (-not $OnWindows) { [void](Invoke-Logged @('run', '--rm', '--user', '0', '--entrypoint', 'chown', '-v', "${folder}:/folder", "${ServerImage}:$($script:ServerTag)", '1000:1000', '/folder')) }
    }
}

# Runs inside the server image, with the settings that the server will use.
$DatabaseCheck = @'
#@python database_check
'@

function Test-ExternalDatabase {
    Title 'Checking the database'
    $done = Invoke-Compose @('run', '--rm', '--no-deps', '-T', '--entrypoint', 'python', 'api', '-') $DatabaseCheck
    $answer = $done.Out + $done.Error
    Add-LogLine $answer
    $name = Get-EnvValue 'DB_NAME'
    $server = "$(Get-EnvValue 'DB_HOST'):$(Get-EnvValue 'DB_PORT')"
    if ($answer -match '(?m)^PROBLEM (.*?)\r?$') {
        $problem = $Matches[1]
        switch ($problem) {
            'certificate' { Fail "The certificate of the database is not valid for $(Get-EnvValue 'DB_HOST')." @('Give the certificate file of your provider, and use the exact address they gave you.') }
            'password' { Fail 'The database refused the user or password.' }
            'rights' { Fail "The user $(Get-EnvValue 'DB_USER') may not do enough in the database $name." @("It needs all rights on that one database. See $Docs/install/database") }
            'missing' { Fail "There is no database called $name." @("Make it first. See $Docs/install/database") }
            'unreachable' { Fail "There is no answer from $server." @('Check the address and port, and that the firewall lets this computer in.') }
            'encryption' { Fail "The database doesn't offer an encrypted connection." @('Turn it on there. In your own network you can also choose "preferred".') }
            default { Fail "The database can't be used." @($problem) }
        }
    }
    if ($answer -notmatch '(?m)^FINE') { Fail 'The database could not be checked.' @(($answer.Trim() -split "`n") | Select-Object -Last 3) }
    # Only a database that was empty once can have our own tables in it now.
    if (-not (Get-Mark 'database_checked') -and $answer -notmatch '(?m)^TABLES 0\r?$') {
        Fail "The database $name is not empty." @('PennyPusher needs an empty database of its own, so an update can be undone without touching anything else.')
    }
    Set-Mark 'database_checked' 'yes'
    if ($answer -match '(?m)^VERSION (.*?)\r?$') { Good "The database answers: $($Matches[1])" }
    if ($answer -notmatch '(?m)^ENCRYPTED yes') { Warn 'The connection to the database is not encrypted.' }
}

# --- 5. The end -------------------------------------------------------------------------------------------------------

function New-Administrator {
    $first = ((Get-EnvValue 'SERVER_URL') -split ',')[0]
    $script:SetupLink = ''
    $script:Password = ''
    if ($Given.ADMIN -eq 'password') {
        $password = New-RandomText 20
        Add-Secret $password
        $done = Invoke-Manage @('create_admin', $Given.ADMIN_NAME) "$password`n$password`n"
        Add-LogLine ($done.Out + $done.Error)
        if ($done.Out -match 'Created administrator') { $script:Password = $password; return }
        if (($done.Out + $done.Error) -match 'already exists') { Warn "There is already an account called $($Given.ADMIN_NAME), so it was not changed."; return }
        Warn 'The administrator could not be made here. Make it in your browser instead.'
    }
    $token = (Invoke-Compose @('exec', '-T', 'api', 'cat', '/data/setup-token')).Out.Trim()
    if (-not $token) { return }
    Add-Secret $token
    $script:SetupLink = if ($script:WebTag) { "$first/setup#token=$token" } else { "$first/admin/claim/?token=$token" }
}

# Docker Desktop doesn't start with the computer unless someone turns that on, and PennyPusher can't start without it.
function Show-HowItStarts {
    if ($OnWindows) {
        Write-Host '  After you restart this computer' -ForegroundColor White
        Write-Host '  PennyPusher starts when Docker Desktop does. Let that happen by itself when you sign in:'
        Write-Host '  Docker Desktop > Settings > General > Start Docker Desktop when you sign in to your computer.'
        Write-Host ''
    }
    if ($script:WebTag) {
        $where = if ($OnWindows) { 'Later, you find PennyPusher in the Start menu.' } else { 'Bookmark the address above, so you find PennyPusher again.' }
        Note "  $where More: $Docs/manage/start"
    }
}

function Show-End {
    Title 'PennyPusher is running'
    Write-Host ''
    if ($script:Password) {
        Write-Host '  Sign in to finish the setup, then change this password in Settings.'
        Write-Host ''
        Write-Host "    Name:      $($Given.ADMIN_NAME)"
        Write-Host "    Password:  $($script:Password)" -ForegroundColor Green
        Write-Host ''
        Write-Host '  This password is shown only now and is not saved anywhere.'
    } elseif ($script:SetupLink) {
        Write-Host '  Open this link to make your administrator account and finish the setup. It works once.'
        Write-Host ''
        Write-Host "    $($script:SetupLink)" -ForegroundColor Green
    } else { Write-Host '  There is an administrator already. Sign in.' }
    Write-Host ''
    $port = Get-EnvValue 'PORT'
    $rows = [ordered]@{}
    if ($Given.HTTPS_ADDRESS) { $rows['Address'] = $Given.HTTPS_ADDRESS; $rows['Your proxy sends it to'] = "port $port of this computer" }
    else { $rows['On this computer'] = "http://localhost:$port" }
    if ($script:HomeAddress) { $rows['On other devices at home'] = $script:HomeAddress }
    $rows['Folder'] = $script:Dir
    $rows['Update'] = "$RunScript $(Quote (Join-Path $script:Dir 'update.ps1'))"
    $rows['Uninstall'] = "$RunScript $(Quote (Join-Path $script:Dir 'uninstall.ps1'))"
    foreach ($row in $rows.GetEnumerator()) { Write-Host ('  {0,-26} {1}' -f $row.Key, $row.Value) }
    Write-Host ''
    Show-HowItStarts
    if ($script:HomeAddress) { Note '  If other devices can''t connect, let Docker Desktop through the Windows firewall for private networks.' }
    if (-not $Given.HTTPS_ADDRESS) { Note "  An http:// address is for your home network only. Never open its port to the internet: $Docs/install/https" }
    Note "  Backups are in $(Get-FullPath (Get-EnvValue 'BACKUPS_LOCATION')). Copy them to another machine now and then."
    if ($OnWindows -and -not $env:PP_BUNDLE) {
        # So that it can be found in the Start menu.
        $link = if ($Given.HTTPS_ADDRESS) { $Given.HTTPS_ADDRESS } else { "http://localhost:$port" }
        try { [IO.File]::WriteAllText((Join-Path ([Environment]::GetFolderPath('Programs')) 'PennyPusher.url'), "[InternetShortcut]`r`nURL=$link`r`n") } catch { }
    }
    if ($script:SetupLink) { Open-Link $script:SetupLink }
}

# A folder that is ours already: working, half finished, or data that an uninstall left.
# An installation that never worked has no data to keep safe, and its version may be the reason. So it goes on with the
# newest one. Needs ServerTag and WebTag as they are in .env.
function Use-NewestVersion {
    $servers = Get-Tags 'server'
    $newest = $servers | Where-Object { Get-WebTagsFor $_ } | Select-Object -First 1
    if (-not $newest) { $newest = $servers | Select-Object -First 1 }
    if ($Given.SERVER_VERSION) { $newest = $Given.SERVER_VERSION }
    if (-not $newest -or -not (Test-Newer $newest $script:ServerTag)) { return }
    Say "It goes on with version $newest instead of $($script:ServerTag)."
    $script:ServerTag = $newest
    Set-EnvValue 'SERVER_IMAGE_TAG' $newest
    $works = @(Get-WebTagsFor $newest)
    if ($script:WebTag -and $works) {
        $script:WebTag = $works[0]
        Set-EnvValue 'WEB_IMAGE_TAG' $script:WebTag
    }
}

function Resume-Installation {
    if (-not (Test-Path -LiteralPath (Join-Path $script:Dir '.pennypusher'))) { return }
    $state = Get-Mark 'state'
    if ($state -in 'updating', 'going-back') { Fail "An update in $($script:Dir) was stopped halfway." @("Finish it first: $RunScript $(Quote (Join-Path $script:Dir 'update.ps1'))") }
    if ($state -eq 'installed') {
        Fail "PennyPusher is already installed in $($script:Dir)." @("To update it: $RunScript $(Quote (Join-Path $script:Dir 'update.ps1'))", 'To install another one, choose another folder with -Dir and another port.')
    }
    if (-not (Test-Path -LiteralPath (Join-Path $script:Dir '.env'))) { return }
    if ($state -eq 'kept') { Say "There is data of an earlier installation in $($script:Dir)." } else { Say "An earlier installation in $($script:Dir) did not finish." }
    if ($script:Interactive -and -not (Ask-YesNo 'Go on with its settings and data?' $true)) { Fail 'Stopped.' @('Move or delete that folder yourself, or choose another one with -Dir.') }
    $script:KeptData = $true
    $Given.DATABASE = Get-Mark 'database'
    $script:ServerTag = Get-EnvValue 'SERVER_IMAGE_TAG'
    $script:WebTag = if (Get-EnvValue 'WEB_UPSTREAM') { '' } else { Get-EnvValue 'WEB_IMAGE_TAG' }
    $Given.PORT = Get-EnvValue 'PORT'
    if (Test-PortTaken $Given.PORT) { Fail "Port $($Given.PORT) is used by another program." @("Change PORT, SERVER_URL and FRONTEND_URLS in $(Join-Path $script:Dir '.env'), then run this again.") }
    Add-Secret (Get-EnvValue 'DB_PASSWORD')
    Add-SettingsAddresses
    $address = Get-HomeAddress
    $script:HomeAddress = if ($address) { "http://${address}:$($Given.PORT)" } else { '' }
    Set-EnvValue 'LOKSTEP_LICENSE_KEY' $script:LicenseKey
    if ($state -ne 'kept') { Use-NewestVersion }
    if ($script:ServerTag -cnotin (Get-Tags 'server')) { Fail "Your license doesn't allow server version $($script:ServerTag), which made this data." @("Ask us: $Support") }
    if (-not $Given.ADMIN) { $Given.ADMIN = 'link' }
    if (-not $Given.ADMIN_NAME) { $Given.ADMIN_NAME = 'admin' }
}

if ($Help) { Get-Help $PSCommandPath -Detailed; exit 0 }
$script:Mode = 'quick'
$script:KeptData = $false
Read-Settings $PSBoundParameters
Test-Settings
Write-Host ''
Write-Host "PennyPusher installer $InstallerVersion" -ForegroundColor Cyan
Say 'This checks your license, asks a few questions, and installs PennyPusher with Docker.'
Say 'PennyPusher is only downloaded once your license works and you accept the terms. Stop at any time with Ctrl-C.'
New-Work
Test-Computer
if (-not $Given.KEEP_SCRIPT) { Use-NewestScript 'install.ps1' $PSBoundParameters (-not ($script:Interactive -or $Given.YES)) }

Title 'License'
Read-License
Confirm-Terms

Title 'Docker'
if (-not (Have 'docker')) { Install-Docker }
Confirm-Docker
Good 'Docker is ready'

if ($script:Interactive -and -not $Given.DIR -and -not $Given.DATABASE) {
    $script:Mode = Choose 'How do you want to install?' 'quick' @(
        'quick', 'Quick: good choices for this computer, only the questions that matter',
        'custom', 'Custom: choose everything yourself')
}
Select-Folder
Resume-Installation
if (-not $script:KeptData) {
    Read-Choices
    Show-Choices
    if ($script:Interactive -and -not (Ask-YesNo 'Install this?' $true)) {
        if ($script:Mode -ne 'quick') { Fail 'Stopped.' @('Nothing was installed. Run this again to choose something else.') }
        $script:Mode = 'custom'
        foreach ($name in 'DATABASE', 'PORT', 'ADMIN', 'STORAGE') { $Given.Remove($name) }
        Select-Folder
        # It may be another folder now, with something in it.
        Resume-Installation
        if (-not $script:KeptData) {
            Read-Choices
            Show-Choices
            if (-not (Ask-YesNo 'Install this?' $true)) { Fail 'Stopped.' @('Nothing was installed.') }
        }
    }
}
Add-SecretAddresses "$($script:Addresses),$($Given.DB_HOST),$($Given.S3_ENDPOINT)"

Title 'Installing'
[void](New-Item -ItemType Directory -Force -Path $script:Dir)
Protect-Path $script:Dir
Start-Log 'install'
if (-not (Get-Mark 'state')) { Set-Mark 'state' 'unfinished' }
Set-Mark 'database' $Given.DATABASE
Set-Mark 'terms_accepted' $script:TermsAccepted
Get-Bundle
Install-Files $Given.DATABASE
Set-Mark 'installer' $script:FilesVersion
if (-not $script:KeptData) { Write-Settings }
if (-not (Get-Images $script:ServerTag $script:WebTag)) { Fail 'PennyPusher could not be downloaded.' @('Check your internet connection and free disk space, then run this again.') }
New-DataFolders
if ($Given.DATABASE -eq 'external') { Test-ExternalDatabase }

Title 'Starting'
# Docker still restarts a server that was refused before, and its old answer would be taken for the new one.
if ($script:KeptData) { [void](Invoke-ComposeLogged @('down', '--remove-orphans')) }
if (-not (Invoke-ComposeLogged @('up', '-d', '--remove-orphans'))) { Fail-Start (Get-StartProblem) }
$code = Wait-Ready ($script:ServerTag -replace '-beta$', '')
if ($code) { Fail-Start $code }
New-Administrator
Set-Mark 'state' 'installed'
Show-End
Remove-Work
exit 0
