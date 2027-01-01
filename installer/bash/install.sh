#!/usr/bin/env bash
# Installs PennyPusher on Linux, Raspberry Pi and macOS. https://pennypusher.net/docs/install/first-run
#
#   bash install.sh           asks what it needs to know
#   bash install.sh --help    everything that can be set

set -u
#@include common.sh

usage() {
    cat <<'TEXT'
Installs PennyPusher with Docker.

  bash install.sh [options]

Without options it asks. Every option can also be a line in a settings file, or an
environment variable: --database sqlite is the same as PP_DATABASE=sqlite.

License
  --license-file FILE     File with your license key in it. The key itself is never an option, because
                          options can be seen by others. PP_LICENSE_KEY works too.
  --accept-terms          You have read and accept the terms and policies. Needed without prompts.

What to install
  --server-version V      Such as 2.63.0-beta. Without it, the newest your license allows.
  --web-version V         Such as 3.40.0-beta. Without it, the newest that works with the server.
  --server-only           Leave out the web client.

Where
  --dir FOLDER            Where PennyPusher goes.
  --documents-dir FOLDER  Another place for uploaded documents.
  --backups-dir FOLDER    Another place for backups, such as a second disk.
  --port NUMBER           Port on this computer. Without it, the first free one from 8080.
  --address LIST          Extra addresses it is opened at, separated by commas.
  --https-address URL     You have a reverse proxy that serves PennyPusher at this https:// address.
  --this-computer-only    Other devices can't connect.

Database
  --database KIND         sqlite, mariadb or external.
  --db-host, --db-port, --db-name, --db-user
  --db-password-file FILE
  --db-encryption MODE    preferred, required or verify.
  --db-certificate FILE   Certificate file of the database provider.

Documents
  --storage KIND          local or s3 (also for Cloudflare R2 and MinIO).
  --s3-bucket, --s3-endpoint, --s3-region, --s3-key-id
  --s3-secret-file FILE

Administrator
  --admin KIND            link: you make the account in your browser. password: made here, shown once.
  --admin-name NAME       With password. Without it: admin.

Other
  --settings FILE         Read answers from this file.
  --backup-hour HOUR      0 to 23, UTC. Without it: 3.
  --yes                   Don't ask anything. Stops where an answer is missing.
  --install-docker        With --yes on Linux: install Docker when it is missing.
  --keep-script           Use this script, also when there is a newer version of it.
  --help
TEXT
}

# The names that a settings file may have, so that a typing mistake is noticed.
NAMES="LICENSE_KEY LICENSE_FILE ACCEPT_TERMS SERVER_VERSION WEB_VERSION SERVER_ONLY DIR DOCUMENTS_DIR BACKUPS_DIR PORT
ADDRESS HTTPS_ADDRESS THIS_COMPUTER_ONLY DATABASE DB_HOST DB_PORT DB_NAME DB_USER DB_PASSWORD DB_PASSWORD_FILE
DB_ENCRYPTION DB_CERTIFICATE STORAGE S3_BUCKET S3_ENDPOINT S3_REGION S3_KEY_ID S3_SECRET S3_SECRET_FILE ADMIN ADMIN_NAME
BACKUP_HOUR YES INSTALL_DOCKER KEEP_SCRIPT"

# setting NAME: what was given for it, from an option, the environment or the settings file.
setting() { local name="PP_$1"; printf '%s' "${!name:-}"; }
set_if_missing() { [ -n "$(setting "$1")" ] || printf -v "PP_$1" '%s' "$2"; }

read_settings_file() {
    local line name value
    [ -r "$1" ] || fail "The settings file $1 can't be read."
    while IFS= read -r line || [ -n "$line" ]; do
        line="${line%"$CR"}"
        case "$line" in '' | '#'*) continue ;; PP_*=*) ;; *) fail "This line in $1 is not a setting: ${line%%=*}" ;; esac
        name="${line%%=*}"; name="${name#PP_}"
        case " $(printf '%s' "$NAMES" | tr '\n' ' ') " in *" $name "*) ;; *) fail "$1 has an unknown setting: PP_$name" "See --help." ;; esac
        value=$(env_get "PP_$name" "$1")
        set_if_missing "$name" "$value"
    done <"$1"
}

read_options() {
    local name settings=""
    while [ $# -gt 0 ]; do
        case "$1" in
            --help | -h) usage; exit 0 ;;
            --yes | --accept-terms | --server-only | --this-computer-only | --install-docker | \
                --keep-script)
                name=$(printf '%s' "${1#--}" | tr 'a-z-' 'A-Z_')
                printf -v "PP_$name" yes
                ;;
            --license-key | --db-password | --s3-secret)
                fail "$1 would show a secret to other programs on this computer." "Use $1-file, or --license-file." ;;
            --settings) [ $# -ge 2 ] || fail "$1 needs a value."; settings="$2"; shift ;;
            --license-file | --server-version | --web-version | --dir | --documents-dir | --backups-dir | --port | \
                --address | --https-address | --database | --db-host | --db-port | --db-name | --db-user | \
                --db-password-file | --db-encryption | --db-certificate | --storage | --s3-bucket | --s3-endpoint | \
                --s3-region | --s3-key-id | --s3-secret-file | --admin | --admin-name | --backup-hour)
                [ $# -ge 2 ] || fail "$1 needs a value."
                name=$(printf '%s' "${1#--}" | tr 'a-z-' 'A-Z_')
                printf -v "PP_$name" '%s' "$2"
                shift
                ;;
            *) fail "Unknown option: $1" "See --help." ;;
        esac
        shift
    done
    [ -z "$settings" ] || read_settings_file "$settings"
    [ -z "$(setting YES)" ] || INTERACTIVE=no
}

one_of() {
    local name="$1" value
    value=$(setting "$name"); shift
    [ -n "$value" ] || return 0
    case " $* " in *" $value "*) ;; *) fail "PP_$name can't be \"$value\"." "Use one of: $*" ;; esac
}

is_port() { case "$1" in '' | *[!0-9]* | ??????*) return 1 ;; esac; [ "$1" -ge 1 ] && [ "$1" -le 65535 ]; }

check_settings() {
    local name
    one_of DATABASE sqlite mariadb external
    one_of STORAGE local s3
    one_of ADMIN link password
    one_of DB_ENCRYPTION preferred required verify
    for name in PORT DB_PORT; do
        [ -z "$(setting $name)" ] || is_port "$(setting $name)" || fail "PP_$name has to be a number from 1 to 65535."
    done
    case "$(setting BACKUP_HOUR)" in '' | [0-9] | 1[0-9] | 2[0-3]) ;; *) fail "The backup hour has to be from 0 to 23." ;; esac
    case "$(setting HTTPS_ADDRESS)" in '' | https://?*) ;; *) fail "The https address has to start with https://" ;; esac
    PP_HTTPS_ADDRESS="${PP_HTTPS_ADDRESS:-}"; PP_HTTPS_ADDRESS="${PP_HTTPS_ADDRESS%/}"
}

# --- 1. The computer --------------------------------------------------------------------------------------------------

check_computer() {
    case "$(uname -s)" in
        Linux | Darwin) ;;
        *) fail "This script is for Linux and macOS." "On Windows, use install.ps1: $DOCS/install/first-run" ;;
    esac
    case "$(uname -m)" in
        x86_64 | amd64 | aarch64 | arm64) ;;
        *) fail "PennyPusher needs a 64-bit system. This one is $(uname -m)." \
            "On a Raspberry Pi 3 or newer, install the 64-bit version of Raspberry Pi OS." ;;
    esac
    # A 64-bit Raspberry Pi can run a 32-bit system. Docker then gets the wrong images.
    if have getconf && [ "$(getconf LONG_BIT 2>/dev/null)" = 32 ]; then
        fail "The processor is 64-bit, but the system on it is 32-bit." "Install the 64-bit version of Raspberry Pi OS."
    fi
    for tool in curl awk sed tar grep; do have "$tool" || fail "The program \"$tool\" is missing." "Install it, then run this again."; done
}

install_docker_linux() {
    local as_root=()
    if [ -z "$(setting YES)" ]; then
        say "Docker is not installed. PennyPusher runs in it."
        say "This can install it now, with Docker's own script from https://get.docker.com. It adds Docker's package"
        say "source to this computer and asks for your password. Docker's terms: https://docs.docker.com/engine/#licensing"
        yes_no "Install Docker?" y || fail "PennyPusher needs Docker." "Install it yourself, then run this again: https://docs.docker.com/engine/install/"
    elif [ -z "$(setting INSTALL_DOCKER)" ]; then
        fail "Docker is not installed." "Add --install-docker, or install it yourself: https://docs.docker.com/engine/install/"
    fi
    if [ "$(id -u)" != 0 ]; then
        have sudo || fail "Installing Docker needs administrator rights." "Run this as root, or install Docker first."
        as_root=(sudo)
    fi
    curl -fsSL --max-time 60 https://get.docker.com -o "$WORK/get-docker.sh" || fail "Docker's script can't be downloaded."
    say "Installing Docker. This takes a few minutes."
    ${as_root[@]+"${as_root[@]}"} sh "$WORK/get-docker.sh" || fail "Docker's script did not finish." \
        "What it says above is from Docker. See https://docs.docker.com/engine/install/"
    if have systemctl; then ${as_root[@]+"${as_root[@]}"} systemctl enable --now docker >/dev/null 2>&1; fi
}

install_docker_mac() {
    say "Docker Desktop is not installed. PennyPusher runs in it."
    say "It is free for personal use. Its terms are Docker's own: https://www.docker.com/legal/docker-subscription-service-agreement"
    if [ "$INTERACTIVE" = yes ] && have brew && yes_no "Install it now with Homebrew?" y; then
        brew install --cask docker-desktop || fail "Homebrew could not install Docker Desktop." "Get it from https://docs.docker.com/desktop/setup/install/mac-install/"
        say "Opening Docker Desktop. Accept its terms there and wait until it says that it is running."
        open -a Docker 2>/dev/null
        wait_for_docker || fail "Docker Desktop isn't running yet." "Finish its setup, then run this again."
        return 0
    fi
    open_link https://docs.docker.com/desktop/setup/install/mac-install/
    fail "Docker Desktop is needed first." "Get it from https://docs.docker.com/desktop/setup/install/mac-install/" \
        "Open it once, accept its terms, then run this again."
}

prepare_docker() {
    if ! have docker; then if is_mac; then install_docker_mac; else install_docker_linux; fi; fi
    need_docker
    need_compose
    good "Docker is ready"
}

# --- 2. License and terms ---------------------------------------------------------------------------------------------

ask_license() {
    local tries=0
    LICENSE_KEY="${PP_LICENSE_KEY:-}"
    if [ -z "$LICENSE_KEY" ] && [ -n "$(setting LICENSE_FILE)" ]; then
        [ -r "$PP_LICENSE_FILE" ] || fail "The file with the license key can't be read: $PP_LICENSE_FILE"
        LICENSE_KEY=$(tr -d ' \r\n\t' <"$PP_LICENSE_FILE")
    fi
    [ -n "$LICENSE_KEY" ] || { [ "$INTERACTIVE" = yes ] && { license_help; say ""; }; }
    while :; do
        if [ -z "$LICENSE_KEY" ]; then
            [ "$INTERACTIVE" = yes ] || fail "There is no license key." "Use --license-file or PP_LICENSE_KEY. Your key is at $PORTAL"
            ask_hidden LICENSE_KEY "Your license key (it doesn't show while you type or paste)"
            LICENSE_KEY=$(printf '%s' "$LICENSE_KEY" | tr -d ' \r\n\t')
            [ -n "$LICENSE_KEY" ] || fail "PennyPusher can't be installed without a license key." "Look for the email with your key, or at $PORTAL"
        fi
        hide "$LICENSE_KEY"
        if check_license; then good "Your license works"; return 0; fi
        warn "This license key doesn't work."
        say "It may be mistyped or expired, or you haven't accepted the terms at $PORTAL yet."
        tries=$((tries + 1))
        [ "$INTERACTIVE" = yes ] && [ $tries -lt 5 ] || fail "PennyPusher can't be installed without a working license key." \
            "Check it at $PORTAL, or write to $SUPPORT"
        LICENSE_KEY=""
    done
}

TERMS="Terms|https://pennypusher.net/terms
Privacy policy|https://pennypusher.net/privacy
License agreement (EULA)|https://pennypusher.net/eula
Acceptable use|https://pennypusher.net/acceptable-use
Disclaimer|https://pennypusher.net/disclaimer
License portal terms|https://lokstep.net/policies/terms
License portal privacy|https://lokstep.net/policies/privacy"

accept_terms() {
    local reply
    if [ -n "$(setting ACCEPT_TERMS)" ]; then TERMS_ACCEPTED=$(date -u '+%Y-%m-%dT%H:%M:%SZ'); return 0; fi
    [ "$INTERACTIVE" = yes ] || fail "The terms have to be accepted first." "Read them at https://pennypusher.net/terms, then add --accept-terms."
    title "Terms and policies"
    printf '%s\n' "$TERMS" | while IFS='|' read -r name link; do printf '  %-26s %s\n' "$name" "$link"; done
    say ""
    say "PennyPusher is beta software. It can have mistakes, so keep backups. It gives no financial advice."
    ask reply "Do you accept these terms and policies? Type yes to go on"
    case "$reply" in [Yy][Ee][Ss]) ;; *) fail "PennyPusher can't be installed without accepting the terms." "Nothing was installed." ;; esac
    TERMS_ACCEPTED=$(date -u '+%Y-%m-%dT%H:%M:%SZ')
    good "Accepted"
}

# --- 3. Choices -------------------------------------------------------------------------------------------------------

port_in_use() { (exec 9<>"/dev/tcp/127.0.0.1/$1") 2>/dev/null; }

free_port() {
    local port="$1"
    while port_in_use "$port"; do port=$((port + 1)); [ "$port" -lt 65535 ] || return 1; done
    printf '%s' "$port"
}

choose_port() {
    local port suggestion busy="" number
    port=$(setting PORT)
    if [ -n "$port" ]; then
        if ! port_in_use "$port"; then return 0; fi
        suggestion=$(free_port "$port")
        [ "$INTERACTIVE" = yes ] || fail "Port $port is already used by another program." "Port $suggestion is free."
        warn "Port $port is already used by another program."
    else
        for number in 80 443 8000 8080 8081; do if port_in_use "$number"; then busy="$busy $number"; fi; done
        [ -z "$busy" ] || note "Already in use on this computer:$busy"
        suggestion=$(free_port 8080)
    fi
    if [ "$INTERACTIVE" != yes ] || [ "$MODE" = quick ] && [ -z "$port" ]; then PP_PORT="$suggestion"; return 0; fi
    while :; do
        ask port "Port for PennyPusher on this computer" "$suggestion"
        if ! is_port "$port"; then say "Type a number from 1 to 65535."; continue; fi
        if port_in_use "$port"; then say "Port $port is already used. $(free_port "$port") is free."; continue; fi
        PP_PORT="$port"
        return 0
    done
}

home_address() {
    local device
    if is_mac; then
        device=$(route -n get default 2>/dev/null | awk '/interface:/ { print $2 }')
        [ -n "$device" ] && ipconfig getifaddr "$device" 2>/dev/null
    elif have ip; then
        ip -4 route get 1.1.1.1 2>/dev/null | awk '{ for (i = 1; i < NF; i++) if ($i == "src") { print $(i + 1); exit } }'
    fi
}

# Folders where databases get damaged or that belong to the system.
folder_problem() {
    case "$1" in
        / | /bin* | /boot* | /dev* | /etc* | /lib* | /proc* | /sbin* | /sys* | /usr | /usr/* | /System* | /Library* | /var | /private/etc*)
            printf 'It belongs to the system.' ;;
        "$HOME" | "$HOME/") printf 'Your home folder itself would get mixed up with it. Use a new folder inside it.' ;;
        *"/Mobile Documents/"* | */iCloud* | */CloudStorage/* | */Dropbox* | */OneDrive* | *"/Google Drive"* | *"/My Drive"*)
            printf 'Files in it are synced to the internet, which damages a database and shares your data.' ;;
    esac
}

choose_folder() {
    local folder problem parent
    folder=$(setting DIR)
    [ -n "$folder" ] || folder=$(default_folder)
    while :; do
        [ "$MODE" = custom ] && [ -z "$(setting DIR)" ] && ask folder "Folder for PennyPusher" "$folder"
        folder=$(full_path "$folder")
        problem=$(folder_problem "$folder")
        [ -n "$problem" ] || [ ! -d "$folder" ] || [ -f "$folder/.pennypusher" ] || [ -z "$(ls -A "$folder" 2>/dev/null)" ] \
            || problem="There are other files in it."
        [ -n "$problem" ] || break
        [ "$MODE" = custom ] && [ -z "$(setting DIR)" ] || fail "PennyPusher can't go in $folder." "$problem" "Choose another one with --dir."
        warn "PennyPusher can't go in $folder. $problem"
        folder=$(default_folder)
    done
    DIR="$folder"
    parent="$DIR"
    while [ ! -d "$parent" ]; do parent=$(dirname "$parent"); done
    if [ "$(free_megabytes "$parent")" -lt "${PP_NEED_MEGABYTES:-4000}" ]; then
        fail "There is not enough free space for $DIR." "PennyPusher needs about 4 GB to start with. Free: $(free_megabytes "$parent") MB."
    fi
}

make_folder() {
    if [ ! -d "$DIR" ] && ! mkdir -p "$DIR" 2>/dev/null; then
        have sudo || fail "You can't make the folder $DIR." "Choose another one with --dir."
        note "Making $DIR needs administrator rights, so your password may be asked for."
        sudo mkdir -p "$DIR" && sudo chown "$(id -u):$(id -g)" "$DIR" || fail "The folder $DIR could not be made."
    fi
    [ -w "$DIR" ] || fail "You can't write in $DIR."
    chmod 700 "$DIR"
}

suggest_database() {
    local memory
    memory=$("${DOCKER[@]}" info --format '{{.MemTotal}}' 2>/dev/null)
    case "$memory" in '' | *[!0-9]*) memory=0 ;; esac
    # A computer that is sold with 4 GB has a little less for programs.
    if [ "$memory" -ge 3650000000 ]; then printf mariadb; else printf sqlite; fi
}

choose_database() {
    local suggestion
    if [ -z "$(setting DATABASE)" ]; then
        suggestion=$(suggest_database)
        if [ "$INTERACTIVE" != yes ] || [ "$MODE" = quick ]; then
            PP_DATABASE="$suggestion"
        else
            choose PP_DATABASE "Which database?" "$suggestion" \
                sqlite "SQLite: one file. Best for a Raspberry Pi or little memory" \
                mariadb "MariaDB, next to PennyPusher. Best for a normal computer or home server" \
                external "A MariaDB or MySQL database you already have, at home or with a provider"
        fi
    fi
    [ "$PP_DATABASE" = external ] && ask_external_database
    return 0
}

ask_external_database() {
    [ "$INTERACTIVE" = yes ] && [ -z "$(setting DB_HOST)" ] && say "" \
        && say "How to make this database and find its details, at home or with a provider: $DOCS/install/database" \
        && say "It has to be empty and only for PennyPusher."
    [ -n "$(setting DB_HOST)" ] || ask PP_DB_HOST "Address of the database server"
    case "$PP_DB_HOST" in
        '') fail "The address of the database server is needed." ;;
        localhost | 127.0.0.1)
            if is_mac; then PP_DB_HOST=host.docker.internal; note "From inside Docker, this computer is called host.docker.internal."
            else warn "Inside Docker, $PP_DB_HOST is not this computer. Use its address in your network instead."; [ "$INTERACTIVE" = yes ] && ask PP_DB_HOST "Address of the database server" "$(home_address)"; fi ;;
    esac
    [ -n "$(setting DB_PORT)" ] || { if [ "$INTERACTIVE" = yes ]; then ask PP_DB_PORT "Port" 3306; else PP_DB_PORT=3306; fi; }
    is_port "$PP_DB_PORT" || fail "The port of the database has to be a number from 1 to 65535."
    [ -n "$(setting DB_NAME)" ] || { if [ "$INTERACTIVE" = yes ]; then ask PP_DB_NAME "Name of the database" pennypusher; else PP_DB_NAME=pennypusher; fi; }
    [ -n "$(setting DB_USER)" ] || { if [ "$INTERACTIVE" = yes ]; then ask PP_DB_USER "User" pennypusher; else PP_DB_USER=pennypusher; fi; }
    if [ -z "$(setting DB_PASSWORD)" ] && [ -n "$(setting DB_PASSWORD_FILE)" ]; then
        [ -r "$PP_DB_PASSWORD_FILE" ] || fail "The file with the database password can't be read."
        PP_DB_PASSWORD=$(cat "$PP_DB_PASSWORD_FILE")
    fi
    [ -n "$(setting DB_PASSWORD)" ] || ask_hidden PP_DB_PASSWORD "Password"
    hide "$PP_DB_PASSWORD"
    if [ -z "$(setting DB_ENCRYPTION)" ]; then
        if [ -n "$(setting DB_CERTIFICATE)" ]; then PP_DB_ENCRYPTION=verify
        elif [ "$INTERACTIVE" = yes ]; then
            choose PP_DB_ENCRYPTION "Encrypt the connection to the database?" verify \
                verify "Always, and check that it is the right server. For a provider or anything over the internet" \
                required "Always, without checking. For your own server with a certificate it made itself" \
                preferred "Only when the server offers it. For your own network"
        else PP_DB_ENCRYPTION=verify; fi
    fi
    if [ "$PP_DB_ENCRYPTION" = verify ] && [ -z "$(setting DB_CERTIFICATE)" ] && [ "$INTERACTIVE" = yes ]; then
        ask PP_DB_CERTIFICATE "Certificate file from the provider (Enter if there is none)"
    fi
    case "$(setting DB_CERTIFICATE)" in "~/"*) PP_DB_CERTIFICATE="$HOME/${PP_DB_CERTIFICATE#"~/"}" ;; esac
    [ -z "$(setting DB_CERTIFICATE)" ] || [ -r "$PP_DB_CERTIFICATE" ] || fail "The certificate file can't be read: $PP_DB_CERTIFICATE"
}

choose_storage() {
    if [ -z "$(setting STORAGE)" ]; then
        if [ "$MODE" = custom ]; then
            choose PP_STORAGE "Where do uploaded documents, such as receipts, go?" local \
                local "On this computer" s3 "In S3, Cloudflare R2 or MinIO"
        else PP_STORAGE=local; fi
    fi
    [ "$PP_STORAGE" = s3 ] || return 0
    [ -n "$(setting S3_BUCKET)" ] || ask PP_S3_BUCKET "Name of the bucket"
    [ -n "$(setting S3_ENDPOINT)" ] || [ "$INTERACTIVE" != yes ] || ask PP_S3_ENDPOINT "Address of the service (Enter for Amazon S3)"
    [ -n "$(setting S3_REGION)" ] || { if [ "$INTERACTIVE" = yes ]; then ask PP_S3_REGION "Region" auto; else PP_S3_REGION=auto; fi; }
    [ -n "$(setting S3_KEY_ID)" ] || ask PP_S3_KEY_ID "Access key ID"
    if [ -z "$(setting S3_SECRET)" ] && [ -n "$(setting S3_SECRET_FILE)" ]; then PP_S3_SECRET=$(tr -d '\r\n' <"$PP_S3_SECRET_FILE"); fi
    [ -n "$(setting S3_SECRET)" ] || ask_hidden PP_S3_SECRET "Secret access key"
    hide "$PP_S3_SECRET"
    [ -n "$PP_S3_BUCKET" ] && [ -n "$PP_S3_KEY_ID" ] && [ -n "$PP_S3_SECRET" ] || fail "S3 needs a bucket, a key ID and a secret key."
}

choose_versions() {
    local list tag wanted_server wanted_web
    wanted_server=$(setting SERVER_VERSION); wanted_web=$(setting WEB_VERSION)
    [ -n "$(versions_of server)" ] || fail "Your license works, but there is no version for it yet." "Ask us: $SUPPORT"
    if ! newest_pair; then
        SERVER_TAG=$(versions_of server | cut -f1 | head -n 1)
        WEB_TAG=$(versions_of client | cut -f1 | head -n 1)
        warn "No server and web version are recorded as working together yet."
    fi
    if [ -n "$wanted_server" ]; then
        SERVER_TAG="$wanted_server"
        WEB_TAG=$(web_versions_for "$SERVER_TAG" | head -n 1)
    elif [ "$MODE" = custom ]; then
        list=$(versions_of server | cut -f1 | head -n 8)
        set --
        for tag in $list; do
            case "$tag" in *-beta) set -- "$@" "$tag" "$tag (beta, for testing)" ;; *) set -- "$@" "$tag" "$tag" ;; esac
        done
        choose SERVER_TAG "Which version of the server?" "$SERVER_TAG" "$@"
        WEB_TAG=$(web_versions_for "$SERVER_TAG" | head -n 1)
    fi
    versions_of server | cut -f1 | grep -qxF -- "$SERVER_TAG" || fail "Your license doesn't allow server version $SERVER_TAG, or it doesn't exist." \
        "You can use: $(versions_of server | cut -f1 | head -n 8 | tr '\n' ' ')"
    if [ -n "$(setting SERVER_ONLY)" ]; then WEB_TAG=""; return 0; fi
    [ -z "$wanted_web" ] || WEB_TAG="$wanted_web"
    if [ -z "$wanted_web" ] && [ "$MODE" = custom ]; then
        list=$(web_versions_for "$SERVER_TAG" | head -n 8)
        [ -n "$list" ] || list=$(versions_of client | cut -f1 | head -n 8)
        set --
        for tag in $list; do set -- "$@" "$tag" "$tag"; done
        choose WEB_TAG "Which version of the web client?" "${WEB_TAG:-$(printf '%s' "$list" | head -n 1)}" "$@" none "None: only the server"
        if [ "$WEB_TAG" = none ]; then WEB_TAG=""; PP_SERVER_ONLY=yes; return 0; fi
    fi
    [ -n "$WEB_TAG" ] && versions_of client | cut -f1 | grep -qxF -- "$WEB_TAG" || fail "There is no web version ${WEB_TAG:-that works with server $SERVER_TAG}." \
        "You can use: $(versions_of client | cut -f1 | head -n 8 | tr '\n' ' ')" "Or install only the server with --server-only."
    if ! web_versions_for "$SERVER_TAG" | grep -qxF -- "$WEB_TAG"; then
        warn "Web $WEB_TAG and server $SERVER_TAG are not recorded as working together."
        if [ "$INTERACTIVE" = yes ]; then yes_no "Use them anyway?" n || fail "Stopped." "Nothing was installed."
        elif [ -z "$wanted_web" ] || [ -z "$wanted_server" ]; then fail "Give both versions to use them together anyway." "--server-version and --web-version"; fi
    fi
}

choose_addresses() {
    local home extra list="" address
    if [ "$MODE" = custom ] && [ -z "$(setting HTTPS_ADDRESS)$(setting THIS_COMPUTER_ONLY)" ]; then
        choose NETWORK "Who will use PennyPusher, and how?" home \
            home "Devices in my home network, at an http:// address" \
            proxy "I have a reverse proxy that gives it an https:// address" \
            computer "Only this computer"
        case "$NETWORK" in
            proxy)
                while :; do
                    ask PP_HTTPS_ADDRESS "The https:// address"
                    PP_HTTPS_ADDRESS="${PP_HTTPS_ADDRESS%/}"
                    case "$PP_HTTPS_ADDRESS" in https://?*) break ;; *) say "It has to start with https://" ;; esac
                done ;;
            computer) PP_THIS_COMPUTER_ONLY=yes ;;
        esac
    fi
    HOME_ADDRESS=""
    if [ -n "$(setting HTTPS_ADDRESS)" ]; then
        # Behind https, browsers only send the sign-in over https. An http:// address would not work.
        list="$PP_HTTPS_ADDRESS"
    else
        list="http://localhost:$PP_PORT"
    fi
    if [ -z "$(setting THIS_COMPUTER_ONLY)$(setting HTTPS_ADDRESS)" ]; then
        home=$(home_address)
        HOME_ADDRESS="${home:+http://$home:$PP_PORT}"
        [ -z "$HOME_ADDRESS" ] || list="$list,$HOME_ADDRESS"
        address=$(hostname -s 2>/dev/null | tr 'A-Z' 'a-z')
        case "$address" in '' | localhost | *[!a-z0-9-]*) ;; *) list="$list,http://$address.local:$PP_PORT" ;; esac
    fi
    extra=$(setting ADDRESS | tr -d ' ')
    list="$list${extra:+,$extra}"
    ADDRESSES="$list"
}

choose_admin() {
    if [ -z "$(setting ADMIN)" ]; then
        if [ "$INTERACTIVE" = yes ]; then
            choose PP_ADMIN "How do you want to make the administrator, the first account?" link \
                link "In my browser: I choose the name and password there (recommended)" \
                password "Here: make a random password and show it once"
        else PP_ADMIN=link; fi
    fi
    if [ "$PP_ADMIN" = password ] && [ -z "$(setting ADMIN_NAME)" ]; then
        if [ "$MODE" = custom ]; then ask PP_ADMIN_NAME "Name of the administrator" admin; else PP_ADMIN_NAME=admin; fi
    fi
    case "$(setting ADMIN_NAME)" in *[!A-Za-z0-9@.+_-]*) fail "The name of the administrator can only have letters, digits and @ . + - _" ;; esac
}

# own_folder VARIABLE NAME: makes a chosen folder one that only PennyPusher uses, because uninstalling can empty it. A
# folder with other files in it, such as a whole disk, gets a new folder called NAME.
own_folder() {
    local path problem
    path=$(setting "$1")
    [ -n "$path" ] || return 0
    path=$(full_path "$path")
    if [ -d "$path" ] && [ -n "$(ls -A "$path" 2>/dev/null)" ]; then
        path="${path%/}/$2"
        [ ! -d "$path" ] || [ -z "$(ls -A "$path" 2>/dev/null)" ] || fail "There are already files in $path." "Choose an empty folder, or one that doesn't exist yet."
        note "There are other files in that folder, so PennyPusher uses $path."
    fi
    problem=$(folder_problem "$path")
    [ -z "$problem" ] || fail "PennyPusher can't use $path." "$problem"
    printf -v "PP_$1" '%s' "$path"
}

choose_places() {
    if [ "$MODE" = custom ]; then
        [ -n "$(setting DOCUMENTS_DIR)" ] || [ "$PP_STORAGE" = s3 ] || ask PP_DOCUMENTS_DIR "Folder for documents" "$DIR/data/documents"
        [ -n "$(setting BACKUPS_DIR)" ] || ask PP_BACKUPS_DIR "Folder for backups" "$DIR/data/backups"
    fi
    own_folder DOCUMENTS_DIR pennypusher-documents
    own_folder BACKUPS_DIR pennypusher-backups
    if [ -n "$(setting DOCUMENTS_DIR)" ] && [ -n "$(setting BACKUPS_DIR)" ]; then
        if is_inside "$PP_DOCUMENTS_DIR" "$PP_BACKUPS_DIR" || is_inside "$PP_BACKUPS_DIR" "$PP_DOCUMENTS_DIR"; then
            fail "Documents and backups need a folder each." "One can't be in the other."
        fi
    fi
    [ "$MODE" = custom ] || return 0
    [ -n "$(setting BACKUP_HOUR)" ] || while :; do
        ask PP_BACKUP_HOUR "Hour of the daily backup (0 to 23, UTC)" 3
        case "$PP_BACKUP_HOUR" in [0-9] | 1[0-9] | 2[0-3]) break ;; esac
        say "Type a number from 0 to 23."
    done
}

make_choices() {
    title "Choices"
    [ "$INTERACTIVE" = yes ] && [ "$MODE" = custom ] && note "Press Enter for the answer between brackets."
    choose_versions
    choose_database
    choose_port
    choose_addresses
    choose_storage
    choose_places
    choose_admin
}

show_choices() {
    local kind
    case "$PP_DATABASE" in sqlite) kind="SQLite" ;; mariadb) kind="MariaDB, on this computer" ;; *) kind="$PP_DB_NAME on $PP_DB_HOST:$PP_DB_PORT ($PP_DB_ENCRYPTION encryption)" ;; esac
    title "This will be installed"
    printf '  %-16s %s\n' \
        "Server" "$SERVER_TAG" \
        "Web client" "${WEB_TAG:-none}" \
        "Folder" "$DIR" \
        "Database" "$kind" \
        "Address" "$(printf '%s' "$ADDRESSES" | sed 's/,/, /g')" \
        "Documents" "$([ "$PP_STORAGE" = s3 ] && printf 'bucket %s' "$PP_S3_BUCKET" || printf '%s' "${PP_DOCUMENTS_DIR:-$DIR/data/documents}")" \
        "Daily backup" "at ${PP_BACKUP_HOUR:-3}:00 UTC in ${PP_BACKUPS_DIR:-$DIR/data/backups}" \
        "Administrator" "$([ "$PP_ADMIN" = link ] && printf 'made in the browser' || printf '%s, with a random password' "$PP_ADMIN_NAME")"
}

# --- 4. Writing it down -----------------------------------------------------------------------------------------------

write_settings() {
    local file="$DIR/.env" name
    umask 077
    cp "$DIR/.env.example" "$file" && chmod 600 "$file" || fail "The settings could not be written in $DIR."
    env_set LOKSTEP_LICENSE_KEY "$LICENSE_KEY"
    env_set SERVER_IMAGE_TAG "$SERVER_TAG"
    env_set WEB_IMAGE_TAG "$WEB_TAG"
    env_set PORT "$PP_PORT"
    # Docker keeps installations apart by this name. Without it, a second one would replace the first.
    [ "$DIR" = "$(default_folder)" ] || env_set COMPOSE_PROJECT_NAME "pennypusher-$(printf '%s' "$DIR" | cksum | cut -d' ' -f1)"
    env_set SERVER_URL "$ADDRESSES"
    env_set FRONTEND_URLS "$ADDRESSES"
    env_set BACKUP_HOUR "${PP_BACKUP_HOUR:-3}"
    [ -z "$(setting THIS_COMPUTER_ONLY)" ] || env_set LISTEN_ADDRESS 127.0.0.1
    if [ -z "$WEB_TAG" ]; then env_set COMPOSE_PROFILES ""; env_set WEB_UPSTREAM api:8000; fi

    env_set DOCUMENTS_LOCATION "${PP_DOCUMENTS_DIR:-./data/documents}"
    env_set BACKUPS_LOCATION "${PP_BACKUPS_DIR:-./data/backups}"
    if ! is_mac; then
        env_set STATE_LOCATION ./data/state
        [ "$PP_DATABASE" = mariadb ] && env_set DATABASE_LOCATION ./data/database
        [ "$PP_DATABASE" = sqlite ] || env_set REDIS_LOCATION ./data/redis
    fi

    case "$PP_DATABASE" in
        mariadb)
            name=$(random_text 32)
            hide "$name"
            env_set DB_PASSWORD "$name" ;;
        external)
            env_set DB_HOST "$PP_DB_HOST"
            env_set DB_PORT "$PP_DB_PORT"
            env_set DB_NAME "$PP_DB_NAME"
            env_set DB_USER "$PP_DB_USER"
            env_set DB_PASSWORD "$PP_DB_PASSWORD"
            env_set DB_SSL_MODE "$PP_DB_ENCRYPTION"
            mkdir -p "$DIR/certificates"
            chmod 755 "$DIR/certificates"
            if [ -n "$(setting DB_CERTIFICATE)" ]; then
                cp "$PP_DB_CERTIFICATE" "$DIR/certificates/database-ca.pem" && chmod 644 "$DIR/certificates/database-ca.pem"
                env_set DB_SSL_CA /certificates/database-ca.pem
            fi ;;
    esac
    if [ "$PP_STORAGE" = s3 ]; then
        env_set DOCUMENT_STORAGE_BACKEND s3
        env_set DOCUMENT_S3_BUCKET "$PP_S3_BUCKET"
        [ -z "$(setting S3_ENDPOINT)" ] || env_set DOCUMENT_S3_ENDPOINT_URL "$PP_S3_ENDPOINT"
        env_set DOCUMENT_S3_REGION "$PP_S3_REGION"
        env_set DOCUMENT_S3_ACCESS_KEY_ID "$PP_S3_KEY_ID"
        env_set DOCUMENT_S3_SECRET_ACCESS_KEY "$PP_S3_SECRET"
    fi
    [ -n "$(env_get LOKSTEP_LICENSE_KEY)" ] || fail "The settings could not be written in $DIR."
}

# Makes the data folders. On Linux they have to belong to the user inside the containers, which Docker can arrange.
make_data_folders() {
    local name folder
    for name in STATE_LOCATION DOCUMENTS_LOCATION BACKUPS_LOCATION; do
        folder=$(env_get $name)
        case "$folder" in '') continue ;; ./*) folder="$DIR/${folder#./}" ;; esac
        mkdir -p "$folder" || fail "The folder $folder could not be made."
        is_mac && continue
        run "${DOCKER[@]}" run --rm --user 0 --entrypoint chown -v "$folder:/folder" "$SERVER_IMAGE:$SERVER_TAG" 1000:1000 /folder \
            || fail "The folder $folder could not be handed to PennyPusher."
    done
}

# Runs inside the server image, with the settings that the server will use.
check_external_database() {
    title "Checking the database"
    local answer
    answer=$(dc_input run --rm --no-deps -T --entrypoint python api - 2>&1 <<'PYTHON'
#@python database_check
PYTHON
    )
    log "$answer"
    case "$answer" in
        *"PROBLEM certificate"*) fail "The certificate of the database is not valid for $PP_DB_HOST." "Give the certificate file of your provider, and use the exact address they gave you." ;;
        *"PROBLEM password"*) fail "The database refused the user or password." ;;
        *"PROBLEM rights"*) fail "The user $PP_DB_USER may not do enough in the database $PP_DB_NAME." "It needs all rights on that one database. See $DOCS/install/database" ;;
        *"PROBLEM missing"*) fail "There is no database called $PP_DB_NAME." "Make it first. See $DOCS/install/database" ;;
        *"PROBLEM unreachable"*) fail "There is no answer from $PP_DB_HOST:$PP_DB_PORT." "Check the address and port, and that the firewall lets this computer in." ;;
        *"PROBLEM encryption"*) fail "The database doesn't offer an encrypted connection." "Turn it on there. In your own network you can also choose \"preferred\"." ;;
        *PROBLEM*) fail "The database can't be used." "$(printf '%s\n' "$answer" | sed -n 's/^PROBLEM //p')" ;;
        *FINE*) ;;
        *) fail "The database could not be checked." "$(printf '%s\n' "$answer" | tail -n 3)" ;;
    esac
    # Only a database that was empty once can have our own tables in it now.
    if [ -z "$(mark_get database_checked)" ] && ! printf '%s\n' "$answer" | grep -qx 'TABLES 0'; then
        fail "The database $PP_DB_NAME is not empty." "PennyPusher needs an empty database of its own, so an update can be undone without touching anything else."
    fi
    mark_set database_checked yes
    good "The database answers: $(printf '%s\n' "$answer" | sed -n 's/^VERSION //p')"
    printf '%s\n' "$answer" | grep -qx 'ENCRYPTED yes' || warn "The connection to the database is not encrypted."
}

# --- 5. The end -------------------------------------------------------------------------------------------------------

make_administrator() {
    local first token password answer
    first=$(env_get SERVER_URL); first="${first%%,*}"
    if [ "$PP_ADMIN" = password ]; then
        password=$(random_text 20)
        hide "$password"
        answer=$(printf '%s\n%s\n' "$password" "$password" | dc_input exec -T api python manage.py create_admin "$PP_ADMIN_NAME" 2>&1)
        log "$answer"
        case "$answer" in
            *"Created administrator"*) ;;
            *"already exists"*) warn "There is already an account called $PP_ADMIN_NAME, so it was not changed."; ADMIN_TEXT="Sign in as $PP_ADMIN_NAME to finish the setup."; return 0 ;;
            *) warn "The administrator could not be made here. Make it in your browser instead."; PP_ADMIN=link; make_administrator; return ;;
        esac
        ADMIN_TEXT="Sign in to finish the setup, then change this password in Settings.

    Name:      $PP_ADMIN_NAME
    Password:  $BOLD$password$PLAIN

  This password is shown only now and is not saved anywhere."
        return 0
    fi
    token=$(dc exec -T api cat /data/setup-token 2>/dev/null | tr -d '\r\n')
    if [ -z "$token" ]; then ADMIN_TEXT="There is an administrator already. Sign in."; return 0; fi
    hide "$token"
    if [ -n "$WEB_TAG" ]; then SETUP_LINK="$first/setup#token=$token"; else SETUP_LINK="$first/admin/claim/?token=$token"; fi
    ADMIN_TEXT="Open this link to make your administrator account and finish the setup. It works once.

    $BOLD$SETUP_LINK$PLAIN"
}

# Docker Desktop doesn't start with the computer unless someone turns that on, and PennyPusher can't start without it.
# On Linux, Docker is a service that starts by itself.
how_it_starts() {
    if is_mac; then
        printf '  %sAfter you restart this Mac%s\n' "$BOLD" "$PLAIN"
        printf '  %s\n' \
            "PennyPusher starts when Docker Desktop does. Let that happen by itself when you sign in:" \
            "Docker Desktop > Settings > General > Start Docker Desktop when you sign in to your computer."
        printf '\n'
    fi
    [ -z "$WEB_TAG" ] || note "  Bookmark the address above, so you find PennyPusher again. More: $DOCS/manage/start"
}

finish() {
    local quoted
    quoted=$(printf '%q' "$DIR")
    title "PennyPusher is running"
    printf '\n  %s\n\n' "$ADMIN_TEXT"
    log "$ADMIN_TEXT"
    if [ -n "$(setting HTTPS_ADDRESS)" ]; then
        printf '  %-26s %s\n' "Address" "$PP_HTTPS_ADDRESS" "Your proxy sends it to" "port $PP_PORT of this computer"
    else
        printf '  %-26s %s\n' "On this computer" "http://localhost:$PP_PORT"
    fi
    [ -z "${HOME_ADDRESS:-}" ] || printf '  %-26s %s\n' "On other devices at home" "$HOME_ADDRESS"
    printf '  %-26s %s\n' "Folder" "$DIR" "Update" "bash $quoted/update.sh" "Uninstall" "bash $quoted/uninstall.sh"
    printf '\n'
    how_it_starts
    if [ -z "$(setting HTTPS_ADDRESS)" ]; then
        note "  An http:// address is for your home network only. Never open its port to the internet: $DOCS/install/https"
    fi
    note "  Backups are in $(env_get BACKUPS_LOCATION | sed "s#^\./#$DIR/#"). Copy them to another machine now and then."
    [ -z "${SETUP_LINK:-}" ] || open_link "$SETUP_LINK"
    return 0
}

start_and_finish() {
    title "Starting"
    local status
    # Docker still restarts a server that was refused before, and its old answer would be taken for the new one.
    [ -z "${KEPT_DATA:-}" ] || run dc down --remove-orphans
    run dc up -d --remove-orphans || explain_start_failure "$(why_not_started)"
    wait_until_ready "${SERVER_TAG%-beta}"
    status=$?
    [ $status -eq 0 ] || explain_start_failure $status
    make_administrator
    mark_set state installed
    finish
}

# A folder that is ours already: working, half finished, or data that an uninstall left.
# An installation that never worked has no data to keep safe, and its version may be the reason. So it goes on with the
# newest one. Needs SERVER_TAG and WEB_TAG as they are in .env.
use_newest_version() {
    local old_server="$SERVER_TAG" old_web="$WEB_TAG" new_web
    newest_pair || SERVER_TAG=$(versions_of server | cut -f1 | head -n 1)
    [ -z "$(setting SERVER_VERSION)" ] || SERVER_TAG=$(setting SERVER_VERSION)
    if [ -z "$SERVER_TAG" ] || ! newer "$SERVER_TAG" "$old_server"; then SERVER_TAG="$old_server" WEB_TAG="$old_web"; return 0; fi
    new_web=$(web_versions_for "$SERVER_TAG" | head -n 1)
    # Without a web client there is none to change.
    WEB_TAG="${old_web:+${new_web:-$old_web}}"
    env_set SERVER_IMAGE_TAG "$SERVER_TAG"
    [ -z "$WEB_TAG" ] || env_set WEB_IMAGE_TAG "$WEB_TAG"
    say "It goes on with version $SERVER_TAG instead of $old_server."
}

handle_existing() {
    local state
    [ -f "$DIR/.pennypusher" ] || return 0
    state=$(mark_get state)
    case "$state" in
        updating | going-back) fail "An update in $DIR was stopped halfway." "Finish it first: bash $(printf '%q' "$DIR")/update.sh" ;;
    esac
    [ "$state" != installed ] || fail "PennyPusher is already installed in $DIR." \
        "To update it: bash $(printf '%q' "$DIR")/update.sh" "To install another one, choose another folder with --dir and another port."
    [ -r "$DIR/.env" ] || { mark_set state new; return 0; }
    if [ "$state" = kept ]; then say "There is data of an earlier installation in $DIR."; else say "An earlier installation in $DIR did not finish."; fi
    if [ "$INTERACTIVE" = yes ] && ! yes_no "Go on with its settings and data?" y; then
        fail "Stopped." "Move or delete that folder yourself, or choose another one with --dir."
    fi
    KEPT_DATA=yes
    PP_DATABASE=$(mark_get database)
    SERVER_TAG=$(env_get SERVER_IMAGE_TAG) WEB_TAG=$(env_get WEB_IMAGE_TAG)
    PP_PORT=$(env_get PORT)
    if port_in_use "$PP_PORT"; then
        fail "Port $PP_PORT is used by another program." "Change PORT, SERVER_URL and FRONTEND_URLS in $DIR/.env, then run this again."
    fi
    PP_DB_HOST=$(env_get DB_HOST) PP_DB_PORT=$(env_get DB_PORT) PP_DB_NAME=$(env_get DB_NAME) PP_DB_USER=$(env_get DB_USER)
    hide "$(env_get DB_PASSWORD)"
    hide_settings
    HOME_ADDRESS=$(home_address); HOME_ADDRESS="${HOME_ADDRESS:+http://$HOME_ADDRESS:$PP_PORT}"
    env_set LOKSTEP_LICENSE_KEY "$LICENSE_KEY"
    [ "$state" = kept ] || use_newest_version
    versions_of server | cut -f1 | grep -qxF -- "$SERVER_TAG" || fail "Your license doesn't allow server version $SERVER_TAG, which made this data." "Ask us: $SUPPORT"
    PP_ADMIN="${PP_ADMIN:-link}" PP_ADMIN_NAME="${PP_ADMIN_NAME:-admin}"
}

main() {
    MODE=quick TERMS_ACCEPTED="" ADMIN_TEXT="" SERVER_TAG="" WEB_TAG=""
    read_options "$@"
    check_settings
    printf '\n%sPennyPusher%s installer %s\n' "$BOLD" "$PLAIN" "$INSTALLER_VERSION"
    say "This checks your license, asks a few questions, and installs PennyPusher with Docker."
    say "PennyPusher is only downloaded once your license works and you accept the terms. Stop at any time with Ctrl-C."
    make_work_folder
    check_computer
    use_newest_script install.sh "$@"

    title "License"
    ask_license
    accept_terms

    title "Docker"
    prepare_docker

    if [ "$INTERACTIVE" = yes ] && [ -z "$(setting DIR)$(setting DATABASE)" ]; then
        choose MODE "How do you want to install?" quick \
            quick "Quick: good choices for this computer, only the questions that matter" \
            custom "Custom: choose everything yourself"
    fi
    choose_folder
    handle_existing
    if [ -z "${KEPT_DATA:-}" ]; then
        make_choices
        show_choices
        if [ "$INTERACTIVE" = yes ] && ! yes_no "Install this?" y; then
            [ "$MODE" = quick ] || fail "Stopped." "Nothing was installed. Run this again to choose something else."
            MODE=custom
            unset PP_DATABASE PP_PORT PP_ADMIN PP_STORAGE
            choose_folder
            # It may be another folder now, with something in it.
            handle_existing
            if [ -z "${KEPT_DATA:-}" ]; then
                make_choices
                show_choices
                yes_no "Install this?" y || fail "Stopped." "Nothing was installed."
            fi
        fi
    fi
    hide_addresses "${ADDRESSES:-},${PP_DB_HOST:-},${PP_S3_ENDPOINT:-}"

    title "Installing"
    make_folder
    start_log install
    [ -n "$(mark_get state)" ] || mark_set state unfinished
    mark_set database "$PP_DATABASE"
    mark_set terms_accepted "$TERMS_ACCEPTED"
    get_bundle
    place_files "$PP_DATABASE"
    mark_set installer "$FILES_VERSION"
    [ -n "${KEPT_DATA:-}" ] || write_settings
    get_images "$SERVER_TAG" "$WEB_TAG" || fail "PennyPusher could not be downloaded." "Check your internet connection and free disk space, then run this again."
    make_data_folders
    [ "$PP_DATABASE" != external ] || check_external_database
    start_and_finish
}

main "$@"
