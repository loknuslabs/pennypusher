# Shared by install.ps1, update.ps1 and uninstall.ps1. scripts/build.sh puts it into each of them, so that every script
# is one file. Written for Windows PowerShell 5.1, which every Windows has, and also runs in PowerShell 7.

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$InstallerVersion = '@VERSION@'
$AppId = '9959acd2-75d7-46ee-8327-e2f6e1c7a6cf'
$ServerImage = 'ghcr.io/loknuslabs/pennypusher-background-services'
$WebImage = 'ghcr.io/loknuslabs/pennypusher-web-client'
$Portal = 'https://pennypusher.net/account'
$Docs = 'https://pennypusher.net/docs'
$Support = 'support@pennypusher.net'
$Discord = 'https://discord.gg/SEZXe2Dgaq'
# These can be changed to test the scripts, like PP_BUNDLE, PP_SKIP_PULL and the other PP_ names in this part.
$LicenseApi = if ($env:PP_LICENSE_API) { $env:PP_LICENSE_API } else { 'https://api.lokstep.net' }
$Releases = if ($env:PP_RELEASES) { $env:PP_RELEASES } else { 'https://github.com/loknuslabs/pennypusher/releases' }

$OnWindows = $env:OS -eq 'Windows_NT'
$Utf8 = New-Object System.Text.UTF8Encoding($false)
[Console]::OutputEncoding = $Utf8
$OutputEncoding = $Utf8
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

$script:Dir = ''
$script:LogFile = ''
$script:Work = ''
$script:Secrets = New-Object System.Collections.ArrayList
$script:Answers = $null
$script:Interactive = [Environment]::UserInteractive -and -not [Console]::IsInputRedirected
if ($env:PP_TEST_ANSWERS) {
    $script:Answers = New-Object System.Collections.Queue (, [string[]][IO.File]::ReadAllLines($env:PP_TEST_ANSWERS))
    $script:Interactive = $true
}

# --- Talking to the person --------------------------------------------------------------------------------------------

# Nothing secret reaches the log: every known secret is replaced, and so is anything that looks like a license key.
function Hide-Secrets([string]$Text) {
    foreach ($secret in $script:Secrets) { $Text = $Text.Replace($secret, '[hidden]') }
    # The name of the person is often in the name of their folder.
    if ($HOME.Length -gt 3) { $Text = $Text.Replace($HOME, '~') }
    $Text = $Text -replace '[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}', '[hidden]'
    $Text = $Text -replace '(token=)[^ "&]+', '$1[hidden]'
    $Text = $Text -replace '(password|secret|key)=[^ ]+', '$1=[hidden]'
    $Text -replace '\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3}', '[address]'
}

function Add-LogLine([string]$Text) {
    if (-not $script:LogFile) { return }
    try {
        $line = '{0} {1}' -f [DateTime]::UtcNow.ToString('HH:mm:ss'), (Hide-Secrets $Text)
        [IO.File]::AppendAllText($script:LogFile, $line + "`n", $Utf8)
    } catch { }
}

function Add-Secret([string]$Text) { if ($Text) { [void]$script:Secrets.Add($Text) } }
# The names of servers in a list of addresses. They say who someone is, as a number doesn't.
function Add-SecretAddresses([string]$List) {
    foreach ($address in $List -split '[, ]+') {
        $name = $address -replace '^.*://', '' -replace '[/:].*$', ''
        if ($name -and $name -notin 'localhost', 'host.docker.internal', '127.0.0.1') { Add-Secret $name }
    }
}
function Say([string]$Text = '') { Write-Host $Text; Add-LogLine $Text }
function Title([string]$Text) { Write-Host ''; Write-Host $Text -ForegroundColor Cyan; Add-LogLine "== $Text" }
function Good([string]$Text) { Write-Host ([char]0x2713 + ' ') -ForegroundColor Green -NoNewline; Write-Host $Text; Add-LogLine "ok: $Text" }
function Warn([string]$Text) { Write-Host '! ' -ForegroundColor Yellow -NoNewline; Write-Host $Text; Add-LogLine "warning: $Text" }
function Note([string]$Text) { Write-Host $Text -ForegroundColor DarkGray; Add-LogLine $Text }

# Says what went wrong and what to do, and stops. The first line is the problem, the others are the way out.
function Fail([string]$Problem, [string[]]$Help = @()) {
    Write-Host ''
    Write-Host ([char]0x2717 + ' ' + $Problem) -ForegroundColor Red
    Add-LogLine "FAILED: $Problem"
    foreach ($line in $Help) { Write-Host "  $line"; Add-LogLine $line }
    if ($script:LogFile -and (Test-Path -LiteralPath $script:LogFile)) {
        Write-Host ''
        Write-Host "  Need help? Send this file to $Support, or ask on $Discord"
        Write-Host "  $($script:LogFile)"
        Write-Host '  Your license key, passwords and addresses are not in it.'
    }
    Remove-Work
    exit 1
}

function Remove-Work {
    if ($script:Work -and (Test-Path -LiteralPath $script:Work)) { Remove-Item -LiteralPath $script:Work -Recurse -Force -ErrorAction SilentlyContinue }
}

function Read-Answer([string]$Question) {
    if (-not $script:Interactive) {
        Fail "This needs an answer: $Question" @('There is nobody to ask. Give it as an option or in a settings file. See -Help.')
    }
    if ($null -ne $script:Answers) {
        Write-Host "${Question}: "
        if ($script:Answers.Count -eq 0) { Fail 'Stopped.' }
        return [string]$script:Answers.Dequeue()
    }
    Read-Host $Question
}

function Ask([string]$Question, [string]$Default = '') {
    $reply = Read-Answer $(if ($Default) { "$Question [$Default]" } else { $Question })
    if ($reply) { $reply } else { $Default }
}

# What is typed doesn't show.
function Ask-Hidden([string]$Question) {
    if ($script:Interactive -and $null -eq $script:Answers) {
        $secure = Read-Host $Question -AsSecureString
        $pointer = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
        try { $reply = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($pointer) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($pointer) }
    } else { $reply = Read-Answer $Question }
    Add-Secret $reply
    $reply
}

function Ask-YesNo([string]$Question, [bool]$Default) {
    while ($true) {
        $reply = Ask "$Question $(if ($Default) { '(Y/n)' } else { '(y/N)' })"
        if (-not $reply) { return $Default }
        if ($reply -match '^(y|yes)$') { return $true }
        if ($reply -match '^(n|no)$') { return $false }
        Say 'Please answer yes or no.'
    }
}

# $Options: value, text, value, text ...
function Choose([string]$Question, [string]$Default, [string[]]$Options) {
    Write-Host ''
    Write-Host $Question
    $count = $Options.Count / 2
    $standard = 1
    for ($i = 0; $i -lt $count; $i++) {
        if ($Options[2 * $i] -eq $Default) { $standard = $i + 1 }
        Write-Host ('  {0}) {1}' -f ($i + 1), $Options[2 * $i + 1])
    }
    while ($true) {
        $reply = Ask 'Your choice' "$standard"
        $number = 0
        if ([int]::TryParse($reply, [ref]$number) -and $number -ge 1 -and $number -le $count) {
            Add-LogLine "chose $($Options[2 * ($number - 1)]) for: $Question"
            return $Options[2 * ($number - 1)]
        }
        Say "Type a number from 1 to $count."
    }
}

# --- Small helpers ----------------------------------------------------------------------------------------------------

function Have([string]$Name) { [bool](Get-Command $Name -CommandType Application -ErrorAction SilentlyContinue) }

function New-Work {
    $script:Work = Join-Path ([IO.Path]::GetTempPath()) ('pennypusher-' + [Guid]::NewGuid().ToString('N'))
    [void](New-Item -ItemType Directory -Path $script:Work)
}

# Only the person who installs can read what is in here.
function Protect-Path([string]$Path) {
    if (-not $OnWindows) { & chmod $(if (Test-Path -LiteralPath $Path -PathType Container) { '700' } else { '600' }) $Path; return }
    try {
        $rights = if (Test-Path -LiteralPath $Path -PathType Container) { '(OI)(CI)F' } else { 'F' }
        # Administrators and the system keep their access, by number because their names differ by language.
        & icacls.exe $Path /inheritance:r /grant:r "$([Security.Principal.WindowsIdentity]::GetCurrent().Name):$rights" "*S-1-5-18:$rights" "*S-1-5-32-544:$rights" | Out-Null
    } catch { Warn "The rights on $Path could not be limited to you." }
}

function Start-Log([string]$Name) {
    $folder = Join-Path $script:Dir 'logs'
    try {
        [void](New-Item -ItemType Directory -Force -Path $folder)
        $script:LogFile = Join-Path $folder ('{0}-{1}.log' -f $Name, [DateTime]::UtcNow.ToString('yyyyMMdd-HHmmss'))
        Add-LogLine "$Name script $InstallerVersion on $([Environment]::OSVersion.VersionString), PowerShell $($PSVersionTable.PSVersion)"
    } catch { $script:LogFile = '' }
}

# Windows PowerShell passes quotes and empty values to programs wrongly, so they are written out by hand.
function Join-Arguments([string[]]$Values) {
    ($Values | ForEach-Object {
        if ($_ -ne '' -and $_ -notmatch '[\s"]') { $_ } else { '"' + (($_ -replace '(\\*)"', '$1$1\"') -replace '(\\+)$', '$1$1') + '"' }
    }) -join ' '
}

# Runs a program. The result has Code, Out and Error. $InputText goes in through a pipe.
function Invoke-Program([string]$Program, [string[]]$Arguments, [string]$InputText = '') {
    $start = New-Object System.Diagnostics.ProcessStartInfo
    $start.FileName = $Program
    $start.Arguments = Join-Arguments $Arguments
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardInput = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $start.StandardOutputEncoding = $Utf8
    $start.StandardErrorEncoding = $Utf8
    try { $process = [Diagnostics.Process]::Start($start) } catch { return [pscustomobject]@{ Code = 127; Out = ''; Error = "$_" } }
    # Both at once, or a program that fills one of them would wait forever.
    $out = $process.StandardOutput.ReadToEndAsync()
    $problem = $process.StandardError.ReadToEndAsync()
    if ($InputText) {
        $bytes = $Utf8.GetBytes($InputText)
        try { $process.StandardInput.BaseStream.Write($bytes, 0, $bytes.Length) } catch { }
    }
    $process.StandardInput.Close()
    $process.WaitForExit()
    [pscustomobject]@{ Code = $process.ExitCode; Out = $out.Result; Error = $problem.Result }
}

# Runs docker with its output in the log. Shows it when the command fails. True when it worked.
function Invoke-Logged([string[]]$Arguments) {
    Add-LogLine "> docker $($Arguments -join ' ')"
    $done = Invoke-Program 'docker' $Arguments
    $output = ($done.Out + $done.Error).Trim()
    if ($output) { Add-LogLine $output }
    if ($done.Code -ne 0) { ($output -split "`n" | Select-Object -Last 15) | ForEach-Object { Write-Host $_ } }
    $done.Code -eq 0
}

function New-RandomText([int]$Length) {
    $letters = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789'
    $random = [Security.Cryptography.RandomNumberGenerator]::Create()
    $bytes = New-Object byte[] 1
    $text = New-Object System.Text.StringBuilder
    while ($text.Length -lt $Length) {
        $random.GetBytes($bytes)
        # Above the last full round some letters would come up more often than others.
        if ($bytes[0] -lt 256 - (256 % $letters.Length)) { [void]$text.Append($letters[$bytes[0] % $letters.Length]) }
    }
    $text.ToString()
}

# Without relative parts, also when it doesn't exist yet.
function Get-AbsolutePath([string]$Path) {
    $full = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
    if ($full -eq [IO.Path]::GetPathRoot($full)) { $full } else { $full.TrimEnd('\', '/') }
}

# The folder itself counts too.
function Test-Inside([string]$Path, [string]$Folder) {
    $separator = [IO.Path]::DirectorySeparatorChar
    ([IO.Path]::GetFullPath($Path).TrimEnd('\', '/') + $separator).StartsWith([IO.Path]::GetFullPath($Folder).TrimEnd('\', '/') + $separator, 'OrdinalIgnoreCase')
}

# By number. The stable version is newer than a beta with the same number.
function Test-Newer([string]$Version, [string]$Other) {
    $a = [version]($Version -replace '-beta$', '')
    $b = [version]($Other -replace '-beta$', '')
    if ($a -ne $b) { return $a -gt $b }
    $Version -notlike '*-beta' -and $Other -like '*-beta'
}

function Get-FreeMegabytes([string]$Path) {
    while (-not (Test-Path -LiteralPath $Path)) { $Path = Split-Path $Path -Parent }
    try { [long]((New-Object IO.DriveInfo ([IO.Path]::GetFullPath($Path))).AvailableFreeSpace / 1MB) } catch { [long]::MaxValue }
}

function Open-Link([string]$Link) {
    if ($script:Interactive -and $null -eq $script:Answers) { try { Start-Process $Link } catch { } }
}

function Quote([string]$Path) { "`"$Path`"" }

# --- The settings file ------------------------------------------------------------------------------------------------

function Read-Lines([string]$Path) { if (Test-Path -LiteralPath $Path) { [IO.File]::ReadAllLines($Path, $Utf8) } }
function Write-Lines([string]$Path, [string[]]$Lines) { [IO.File]::WriteAllText($Path, (($Lines -join "`n") + "`n"), $Utf8) }

# How a value is written so that Docker Compose reads exactly the same back.
function ConvertTo-EnvValue([string]$Value) {
    if ($Value -match '^[A-Za-z0-9_./:,@%+=-]*$') { return $Value }
    if ($Value.Contains("'")) { return '"' + $Value.Replace('\', '\\').Replace('"', '\"').Replace('$', '\$') + '"' }
    "'$Value'"
}

function Get-EnvValue([string]$Name, [string]$Path = (Join-Path $script:Dir '.env')) {
    $line = Read-Lines $Path | Where-Object { $_.StartsWith("$Name=") } | Select-Object -Last 1
    if (-not $line) { return '' }
    $value = $line.Substring($Name.Length + 1)
    if ($value -match "^'(.*)'$") { return $Matches[1] }
    if ($value -match '^"(.*)"$') { return [regex]::Replace($Matches[1], '\\([\\"$])', '$1') }
    $value
}

# Changes the line, or the commented one, or adds it.
function Set-EnvValue([string]$Name, [string]$Value, [string]$Path = (Join-Path $script:Dir '.env')) {
    $line = "$Name=$(ConvertTo-EnvValue $Value)"
    $done = $false
    $lines = @(foreach ($old in Read-Lines $Path) {
        if (-not $done -and ($old.StartsWith("$Name=") -or $old.StartsWith("# $Name="))) { $line; $done = $true }
        elseif (-not $old.StartsWith("$Name=")) { $old }
    })
    if (-not $done) { $lines += $line }
    Write-Lines $Path $lines
}

# .pennypusher marks a folder as ours, and remembers what the scripts need to know.
function Get-Mark([string]$Name) { Get-EnvValue $Name (Join-Path $script:Dir '.pennypusher') }
function Set-Mark([string]$Name, [string]$Value) { Set-EnvValue $Name $Value (Join-Path $script:Dir '.pennypusher') }
function Get-Previous([string]$Name) { Get-EnvValue $Name (Join-Path $script:Dir 'previous/about') }

# --- Docker -----------------------------------------------------------------------------------------------------------

function Test-Docker { (Invoke-Program 'docker' @('info')).Code -eq 0 }

function Wait-Docker {
    Write-Host 'Waiting for Docker' -NoNewline
    for ($i = 0; $i -lt 90; $i++) {
        if (Test-Docker) { Write-Host ''; return $true }
        Write-Host '.' -NoNewline
        Start-Sleep 2
    }
    Write-Host ''
    $false
}

function Confirm-Docker {
    if (-not (Have 'docker')) { Fail 'Docker is not installed on this computer.' @("See $Docs/install/requirements") }
    if (-not (Test-Docker)) {
        $desktop = if ($env:ProgramFiles) { Join-Path $env:ProgramFiles 'Docker\Docker\Docker Desktop.exe' }
        if ($desktop -and (Test-Path -LiteralPath $desktop)) {
            Say 'Docker is not running. Starting it.'
            Start-Process $desktop
            if (Wait-Docker) { return }
        }
        Fail "Docker is installed but doesn't answer." @('Start Docker Desktop, wait until it says that it is running, and run this again.')
    }
    if ((Invoke-Program 'docker' @('compose', 'version')).Code -ne 0) {
        Fail 'Docker Compose is missing.' @('It comes with Docker Desktop. See https://docs.docker.com/compose/install/')
    }
    if ((Invoke-Program 'docker' @('info', '--format', '{{.OSType}}')).Out.Trim() -eq 'windows') {
        Fail 'Docker is set to Windows containers.' @('Right-click the Docker icon next to the clock and choose "Switch to Linux containers".', 'Then run this again.')
    }
}

function Compose-Arguments([string[]]$Arguments) { @('compose', '--project-directory', $script:Dir, '-f', (Join-Path $script:Dir 'compose.yml')) + $Arguments }
function Invoke-Compose([string[]]$Arguments, [string]$InputText = '') { Invoke-Program 'docker' (Compose-Arguments $Arguments) $InputText }
function Invoke-ComposeLogged([string[]]$Arguments) { Invoke-Logged (Compose-Arguments $Arguments) }
function Invoke-Manage([string[]]$Arguments, [string]$InputText = '') { Invoke-Compose (@('exec', '-T', 'api', 'python', 'manage.py') + $Arguments) $InputText }
# For when the server isn't running.
function Invoke-ManageAlone([string[]]$Arguments) { Invoke-Compose (@('run', '--rm', '--no-deps', '-T', '--entrypoint', 'python', 'api', 'manage.py') + $Arguments) }

# Whether any part of PennyPusher runs or tries to. It can take minutes to answer, and somebody may have stopped it.
function Test-Running { [bool](Invoke-Compose @('ps', '--quiet', '--status', 'running', '--status', 'restarting')).Out.Trim() }

# The proxy only reads its file when it starts. Somebody with a proxy of their own may have taken it out.
function Restart-WithFiles([string]$Version = '') {
    if (-not (Invoke-ComposeLogged @('up', '-d', '--remove-orphans'))) { return $false }
    $services = (Invoke-Compose @('config', '--services')).Out -split '\r?\n'
    if ('proxy' -cin $services -and -not (Invoke-ComposeLogged @('restart', 'proxy'))) { return $false }
    (Wait-Ready $Version) -eq 0
}

# The answer of the server about itself. Nothing while it doesn't answer.
function Get-ServerState {
    try {
        $request = [Net.WebRequest]::Create("http://localhost:$(Get-EnvValue 'PORT')/api/health/ready")
        $request.Proxy = $null
        $request.Timeout = 10000
        $response = $request.GetResponse()
        try { (New-Object IO.StreamReader($response.GetResponseStream())).ReadToEnd() | ConvertFrom-Json } finally { $response.Close() }
    } catch { $null }
}

# 2, 3, 4 or 5 when the server refused to start: see "The server doesn't start" in the troubleshooting guide. Else 0.
function Get-RefusalCode {
    foreach ($service in 'init', 'api') {
        # With SQLite there is no init, and Compose then only says so.
        foreach ($id in (Invoke-Compose @('ps', '-aq', $service)).Out -split "`n" | Where-Object { $_.Trim() }) {
            $format = '{{if not .State.Running}}{{.State.ExitCode}}{{else if .State.Restarting}}{{.State.ExitCode}}{{end}}'
            $code = (Invoke-Program 'docker' @('inspect', '--format', $format, $id.Trim())).Out.Trim()
            if ($code -in '2', '3', '4', '5') { return [int]$code }
        }
    }
    0
}

# After a failed start. Docker starts a refused server again and again, and while it runs there is no code to see.
function Get-StartProblem {
    for ($tries = 0; $tries -lt 15; $tries++) {
        $code = Get-RefusalCode
        if ($code) { return $code }
        Start-Sleep 1
    }
    1
}

# Waits until the server is ready. With a version, it has to be that one. 0 when it is, else the refusal code or 1.
function Wait-Ready([string]$Expected = '') {
    $limit = if ($env:PP_WAIT_SECONDS) { [int]$env:PP_WAIT_SECONDS } else { 600 }
    $pause = if ($env:PP_POLL_SECONDS) { [int]$env:PP_POLL_SECONDS } else { 3 }
    $end = [DateTime]::UtcNow.AddSeconds($limit)
    Write-Host 'Starting PennyPusher. The first time takes a few minutes' -NoNewline
    while ($true) {
        $state = Get-ServerState
        if ($state -and $state.status -eq 'ready' -and (-not $Expected -or $state.api_version -eq $Expected)) { Write-Host ''; return 0 }
        # A server that was refused stops with a code that says why. There is no use in waiting then.
        $code = Get-RefusalCode
        if ($code) { Write-Host ''; return $code }
        if ([DateTime]::UtcNow -ge $end) { Write-Host ''; return 1 }
        Write-Host '.' -NoNewline
        Start-Sleep $pause
    }
}

function Write-ContainerLogs {
    Add-LogLine (Invoke-Compose @('ps', '-a')).Out
    $logs = Invoke-Compose @('logs', '--no-color', '--tail', '80')
    Add-LogLine ($logs.Out + $logs.Error)
}

# The server's own word for why it refused the license, such as ACTIVATION_LIMIT_REACHED.
function Get-RefusalReason {
    $logs = Invoke-Compose @('logs', '--no-color', '--tail', '80')
    $found = [regex]::Matches($logs.Out + $logs.Error, 'lokstep-runtime refused to start: ([A-Z_]+)')
    if ($found.Count) { $found[$found.Count - 1].Groups[1].Value } else { '' }
}

function Fail-Refused {
    $again = 'Then run this script again. It goes on where it stopped.'
    $reason = Get-RefusalReason
    Add-LogLine "Reason: $(if ($reason) { $reason } else { 'unknown' })"
    switch ($reason) {
        'ACTIVATION_LIMIT_REACHED' { Fail 'Your license is already in use on another machine.' @('Every new installation counts as one, also an earlier try on this computer.', "Write to $Support to free the other one. $again") }
        { $_ -in 'LICENSE_INVALID', 'LICENSE_EXPIRED', 'LICENSE_REQUIRED' } { Fail "Your license has expired, was switched off, or doesn't cover this version." @("Look it up at $Portal, or write to $Support.") }
        'LICENSE_REVOKED' { Fail 'This installation was removed from your license.' @("Write to $Support if you want to use it again.") }
        'BUILD_REVOKED' { Fail 'This version of PennyPusher was withdrawn.' @("Install a newer one. See $Docs/manage/update") }
        { $_ -in 'LICENSE_API_UNAVAILABLE', 'LICENSE_GRACE_EXPIRED' } { Fail "The server can't reach the license portal." @("Check your internet connection, and whether a firewall blocks api.lokstep.net for Docker. $again") }
        'LICENSE_RESPONSE_INVALID' { Fail "The server can't trust the answer of the license portal." @("Check the date and time of this computer, and whether a virus scanner or proxy changes secure connections. $again") }
        'INSTALLATION_ID_UNAVAILABLE' { Fail "The server can't use its database." @('Please send us the file below.') }
        default { Fail "The server refused your license.$(if ($reason) { " It says: $reason." })" @("Look it up at $Portal, or write to $Support and send the file below.") }
    }
}

function Fail-Start([int]$Code) {
    Write-ContainerLogs
    switch ($Code) {
        3 { Fail-Refused }
        2 { Fail 'The server says that its files were changed, and stopped.' @("Download it again with: docker compose pull. If that doesn't help, ask us.") }
        { $_ -in 4, 5 } { Fail 'The server could not check itself and stopped.' @('This is on our side. Please send us the file below.') }
        default {
            $last = (Invoke-Compose @('logs', '--no-color', '--no-log-prefix', '--tail', '4', 'api')).Out.Trim()
            Fail "PennyPusher didn't start." @('What it said last:', $last, "See $Docs/manage/troubleshooting")
        }
    }
}

# --- License ----------------------------------------------------------------------------------------------------------

# Sends $Body to the license portal. The result has Status and Text.
function Send-Portal([string]$Path, [hashtable]$Body) {
    $request = [Net.WebRequest]::Create($LicenseApi + $Path)
    $request.Method = 'POST'
    $request.ContentType = 'application/json'
    $request.UserAgent = "pennypusher-installer/$InstallerVersion"
    $request.Timeout = 30000
    $bytes = $Utf8.GetBytes(($Body | ConvertTo-Json -Compress))
    try {
        $stream = $request.GetRequestStream()
        $stream.Write($bytes, 0, $bytes.Length)
        $stream.Close()
        $response = $request.GetResponse()
    } catch {
        $problem = $_.Exception
        while ($problem -and $problem -isnot [Net.WebException]) { $problem = $problem.InnerException }
        if (-not $problem) { throw }
        $response = $problem.Response
        if (-not $response) {
            Add-LogLine "POST ${Path}: $($problem.Status) $($problem.Message)"
            if ($problem.Status -in 'TrustFailure', 'SecureChannelFailure' -or "$($problem.InnerException)" -match 'certificate|SSL') {
                Fail 'The connection to the license portal is not secure, so it was stopped.' @('Check the date and time of this computer. A company network or virus scanner can cause this too.')
            }
            Fail "The license portal can't be reached." @('Check your internet connection, then run this again.')
        }
    }
    $text = (New-Object IO.StreamReader($response.GetResponseStream())).ReadToEnd()
    $status = [int]$response.StatusCode
    $response.Close()
    Add-LogLine "POST ${Path}: HTTP $status"
    [pscustomobject]@{ Status = $status; Text = $text }
}

# Checks the key and remembers its versions. False when the key doesn't work.
function Test-License([string]$Key) {
    $answer = Send-Portal '/api/v1/runtime/license/versions/' @{ license_key = $Key; app = $AppId; images = @($ServerImage, $WebImage) }
    switch ($answer.Status) {
        200 { $script:Versions = $answer.Text | ConvertFrom-Json; return $true }
        400 { return $false }
        429 { Fail 'Too many tries with a license key from this network.' @('Wait an hour, then run this again.') }
        default { Fail "The license portal has a problem right now (HTTP $($answer.Status))." @('Try again in a few minutes.') }
    }
}

function Show-LicenseHelp {
    Say 'A license key looks like 1a2b3c4d-1a2b-1a2b-1a2b-1a2b3c4d5e6f. It is in the email that came after you accepted'
    Say "your invitation, and at $Portal"
    Say ''
    Say '  - No email? Look in your spam folder. The key is only sent once you have accepted the terms at'
    Say "    $Portal"
    Say "  - No invitation yet? The beta is for invited people. Ask for one: $Support"
    Say ''
}

# Versions as they are called in the registry, such as 2.63.0-beta, newest first.
function Get-Tag($Entry) { if ($Entry.channel -eq 'beta') { "$($Entry.version)-beta" } else { $Entry.version } }
function Get-Tags([string]$Part) { @($script:Versions.$Part | Where-Object { $_ -and $_.channel -ne 'dev' } | ForEach-Object { Get-Tag $_ }) }
function Get-Digest([string]$Part, [string]$Tag) { [string]($script:Versions.$Part | Where-Object { $_ -and (Get-Tag $_) -eq $Tag } | Select-Object -First 1).image_digest }

# The web versions that were recorded as working with a server version, newest first.
function Get-WebTagsFor([string]$ServerTag) {
    $version = $ServerTag -replace '-beta$', ''
    $works = @($script:Versions.pairs | Where-Object { $_ -and $_.server -eq $version } | ForEach-Object { $_.client })
    @(Get-Tags 'client' | Where-Object { ($_ -replace '-beta$', '') -in $works })
}

# --- Files of a release -----------------------------------------------------------------------------------------------

# A build that was never published has no files on GitHub.
function Test-Release([string]$Version) { $Version -match '^\d+\.\d+\.\d+$' }

# Saves a file of a release and compares it with the checksum that was published. Gives 'ok', 'no answer' or 'wrong'.
function Save-ReleaseFile([string]$Version, [string]$Name, [string]$Path) {
    $from = "$Releases/download/v$Version"
    $checksums = Join-Path $script:Work 'checksums'
    Add-LogLine "GET $from/$Name"
    try {
        Invoke-WebRequest -Uri "$from/$Name" -OutFile $Path -UseBasicParsing -TimeoutSec 120
        Invoke-WebRequest -Uri "$from/SHA256SUMS" -OutFile $checksums -UseBasicParsing -TimeoutSec 60
    } catch { Add-LogLine "$_"; return 'no answer' }
    $expected = Read-Lines $checksums | Where-Object { $_ -match '^(\S+) [ *](.+)$' -and $Matches[2] -eq $Name } | ForEach-Object { ($_ -split ' ')[0] }
    if ($expected -and $expected -eq (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash) { 'ok' } else { 'wrong' }
}

# Goes on with the newest version of this script, if there is one and the person wants it, and ends with it. Without
# internet or with a broken download, this script goes on. $Options are the ones it was started with.
function Use-NewestScript([string]$Name, [hashtable]$Options, [bool]$OnlyLook = $false) {
    if ($env:PP_KEEP_SCRIPT -or $Options['KeepScript'] -or -not (Test-Release $InstallerVersion)) { return }
    $file = Join-Path $script:Work 'newest'
    $newest = ''
    try {
        Invoke-WebRequest -Uri "$Releases/latest/download/VERSION" -OutFile $file -UseBasicParsing -TimeoutSec 5
        $newest = "$(Read-Lines $file | Select-Object -First 1)".Trim()
    } catch { Add-LogLine "$_" }
    if (-not (Test-Release $newest)) {
        Note "GitHub didn't say whether there is a newer version of this script. Going on with this one, $InstallerVersion."
        return
    }
    if (-not (Test-Newer $newest $InstallerVersion)) { return }
    Say "There is a newer version of this script: $newest. This is $InstallerVersion."
    # Only looking must not change anything, and neither must a scheduled run that nobody gave -Yes.
    if ($OnlyLook) { return }
    if ($script:Interactive -and -not (Ask-YesNo 'Use the new one?' $true)) { return }
    $path = Join-Path $script:Work $Name
    if ((Save-ReleaseFile $newest $Name $path) -ne 'ok') {
        Warn 'The new one could not be downloaded, or is not what was published. Going on with this one.'
        return
    }
    Say "Going on with version $newest"
    $before = $env:PP_KEEP_SCRIPT, $env:PP_TEST_ANSWERS
    $code = 1
    try {
        # It doesn't look for a newer one again. And a test gives it what it has not answered yet.
        $env:PP_KEEP_SCRIPT = 'yes'
        if ($null -ne $script:Answers) {
            $env:PP_TEST_ANSWERS = Join-Path $script:Work 'answers'
            Write-Lines $env:PP_TEST_ANSWERS @($script:Answers.ToArray())
        }
        $global:LASTEXITCODE = 0
        & $path @Options
        $code = $global:LASTEXITCODE
    } finally {
        # These would stay for everything else in the same window.
        $env:PP_KEEP_SCRIPT, $env:PP_TEST_ANSWERS = $before
        Remove-Work
    }
    exit $code
}

# Downloads the bundle with the Compose files and scripts and checks it. It is then in the folder "bundle". It is the one
# of the same release as this script, because they are made for each other.
# Only when newer files are there already, for example because this is an old copy of the script, it is the one of those.
function Get-Bundle {
    $target = Join-Path $script:Work 'bundle'
    $known = if ($script:Dir) { Get-Mark 'installer' }
    $script:FilesVersion = $InstallerVersion
    if ((Test-Release $InstallerVersion) -and (Test-Release $known) -and (Test-Newer $known $InstallerVersion)) { $script:FilesVersion = $known }
    if ($env:PP_BUNDLE) { Copy-Item -LiteralPath $env:PP_BUNDLE -Destination $target -Recurse -Force; return }
    $archive = Join-Path $script:Work 'pennypusher.zip'
    switch (Save-ReleaseFile $script:FilesVersion 'pennypusher.zip' $archive) {
        'no answer' { Fail 'The files of PennyPusher could not be downloaded from GitHub.' @('Check your internet connection and try again.') }
        'wrong' { Fail 'The downloaded files are not what was published, so they were not used.' @("Try again later. If it happens again, tell us: $Support") }
    }
    Expand-Archive -LiteralPath $archive -DestinationPath $target
}

# Whether this file is as we put it there, and not changed by the person. It is also when it is the new one already,
# because then only writing down the mark was interrupted.
function Test-Ours([string]$Name, [string]$Mark, [string]$New) {
    $path = Join-Path $script:Dir $Name
    if (-not (Test-Path -LiteralPath $path)) { return $true }
    $now = (Get-FileHash -LiteralPath $path).Hash
    if ($now -eq (Get-FileHash -LiteralPath $New).Hash) { return $true }
    $known = @(Get-Mark $Mark | Where-Object { $_ })
    # Versions up to 1.0.2 didn't write down which nginx.conf.template they put there. These are the ones they had.
    if (-not $known -and $Mark -eq 'nginx_sum') {
        $known = '9e5c4e0debcc7f8c1cdf4b4ab1087f9093dda8f26814168d87e63df876e46369', '44cc47548c1e40d8ce23a29e984d08007ebe2317af19de1ef9d8447f6cf661d3'
    }
    -not $known -or $now -in $known
}

# Puts the Compose file and scripts of the bundle in the folder. A setup file that the person changed is left alone.
function Install-Files([string]$Database) {
    $bundle = Join-Path $script:Work 'bundle'
    $source = Join-Path $bundle "compose.$Database.yml"
    $target = Join-Path $script:Dir 'compose.yml'
    if (-not (Test-Path -LiteralPath $source)) { Fail "The download has no setup for the database `"$Database`"." }
    if (-not (Test-Ours 'compose.yml' 'compose_sum' $source)) {
        Copy-Item -LiteralPath $source -Destination (Join-Path $script:Dir 'compose.new.yml') -Force
        Warn 'You changed compose.yml, so it was left as it is. The new one is compose.new.yml: copy what you need from it.'
    } else {
        Copy-Item -LiteralPath $source -Destination $target -Force
        Set-Mark 'compose_sum' (Get-FileHash -LiteralPath $source).Hash
    }
    $source = Join-Path $bundle 'nginx.conf.template'
    if (Test-Ours 'nginx.conf.template' 'nginx_sum' $source) {
        Copy-Item -LiteralPath $source -Destination (Join-Path $script:Dir 'nginx.conf.template') -Force
        Set-Mark 'nginx_sum' (Get-FileHash -LiteralPath $source).Hash
    } else {
        Copy-Item -LiteralPath $source -Destination (Join-Path $script:Dir 'nginx.conf.new.template') -Force
        Warn 'You changed nginx.conf.template, so it was left as it is. The new one is nginx.conf.new.template: copy what you need from it.'
    }
    foreach ($name in '.env.example', 'update.ps1', 'uninstall.ps1') {
        Copy-Item -LiteralPath (Join-Path $bundle $name) -Destination (Join-Path $script:Dir $name) -Force
    }
}

function Test-Image([string]$Image) { (Invoke-Program 'docker' @('image', 'inspect', $Image)).Code -eq 0 }
# With PP_SKIP_PULL, images are made by a test, which also needs them afterwards.
function Remove-Image([string]$Image) { if ($env:PP_SKIP_PULL) { return $true }; (Invoke-Program 'docker' @('image', 'rm', $Image)).Code -eq 0 }

# Downloads an image and makes sure it is the one that was published.
function Get-Image([string]$Image, [string]$Tag, [string]$Digest) {
    if ($env:PP_SKIP_PULL) { return $true }
    Say "Downloading ${Image}:$Tag"
    if (-not $Digest) { return Invoke-Logged @('pull', '--quiet', "${Image}:$Tag") }
    (Invoke-Logged @('pull', '--quiet', "$Image@$Digest")) -and (Invoke-Logged @('tag', "$Image@$Digest", "${Image}:$Tag"))
}

function Get-Images([string]$ServerTag, [string]$WebTag) {
    if (-not (Get-Image $ServerImage $ServerTag (Get-Digest 'server' $ServerTag))) { return $false }
    if ($WebTag -and -not (Get-Image $WebImage $WebTag (Get-Digest 'client' $WebTag))) { return $false }
    if ($env:PP_SKIP_PULL) { return $true }
    Invoke-ComposeLogged @('pull', '--quiet', '--ignore-pull-failures')
}

function Get-DefaultFolder {
    if ($OnWindows) { Join-Path $env:LOCALAPPDATA 'PennyPusher' } else { Join-Path $HOME 'pennypusher' }
}

# Finds the folder of an existing installation: -Dir, the folder of this script, or the usual one.
function Find-Installation([string]$Wanted) {
    $script:Dir = if ($Wanted) { $Wanted } elseif (Test-Path -LiteralPath (Join-Path $PSScriptRoot '.pennypusher')) { $PSScriptRoot } else { Get-DefaultFolder }
    if (-not (Test-Path -LiteralPath (Join-Path $script:Dir '.pennypusher'))) { Fail "There is no PennyPusher in $($script:Dir)." @('Give its folder with -Dir.') }
    $script:Dir = (Resolve-Path -LiteralPath $script:Dir).ProviderPath
    $script:LicenseKey = Get-EnvValue 'LOKSTEP_LICENSE_KEY'
    foreach ($name in 'LOKSTEP_LICENSE_KEY', 'DB_PASSWORD', 'DOCUMENT_S3_SECRET_ACCESS_KEY') { Add-Secret (Get-EnvValue $name) }
    Add-SettingsAddresses
}

# Before the first line of a log is written.
function Add-SettingsAddresses {
    foreach ($name in 'SERVER_URL', 'FRONTEND_URLS', 'DB_HOST', 'DOCUMENT_S3_ENDPOINT_URL') { Add-SecretAddresses (Get-EnvValue $name) }
}

function Get-FullPath([string]$Path) { if ($Path.StartsWith('./')) { Join-Path $script:Dir $Path.Substring(2) } else { $Path } }

$RunScript = 'powershell -ExecutionPolicy Bypass -File'
