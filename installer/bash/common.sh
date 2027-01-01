# Shared by install.sh, update.sh and uninstall.sh. scripts/build.sh puts it into each of them, so that every script is
# one file. Written for bash 3.2, which is what macOS has.

INSTALLER_VERSION="@VERSION@"
APP_ID="9959acd2-75d7-46ee-8327-e2f6e1c7a6cf"
SERVER_IMAGE="ghcr.io/loknuslabs/pennypusher-background-services"
WEB_IMAGE="ghcr.io/loknuslabs/pennypusher-web-client"
PORTAL="https://pennypusher.net/account"
DOCS="https://pennypusher.net/docs"
SUPPORT="support@pennypusher.net"
DISCORD="https://discord.gg/SEZXe2Dgaq"
# These can be changed to test the scripts, like PP_BUNDLE, PP_SKIP_PULL and the other PP_ names in this part.
LICENSE_API="${PP_LICENSE_API:-https://api.lokstep.net}"
RELEASES="${PP_RELEASES:-https://github.com/loknuslabs/pennypusher/releases}"

LF='
'
CR=$(printf '\r')
DIR=""
LOG=""
WORK=""
SECRETS=()
DOCKER=(docker)

# --- Talking to the person --------------------------------------------------------------------------------------------

if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
    BOLD=$(printf '\033[1m') DIM=$(printf '\033[2m') RED=$(printf '\033[31m') GREEN=$(printf '\033[32m')
    YELLOW=$(printf '\033[33m') PLAIN=$(printf '\033[0m')
else
    BOLD="" DIM="" RED="" GREEN="" YELLOW="" PLAIN=""
fi

# Questions are read from the terminal, also when the script itself comes in through a pipe.
INTERACTIVE=yes
if [ -n "${PP_TEST_ANSWERS:-}" ]; then
    exec 3<"$PP_TEST_ANSWERS"
elif [ -t 0 ]; then
    exec 3<&0
elif { : </dev/tty; } 2>/dev/null; then
    exec 3</dev/tty
else
    INTERACTIVE=no
fi

# Nothing secret reaches the log: every known secret is replaced, and so is anything that looks like a license key.
clean() {
    local text="$1" secret
    for secret in ${SECRETS[@]+"${SECRETS[@]}"}; do
        [ -n "$secret" ] && text="${text//"$secret"/[hidden]}"
    done
    # The name of the person is often in the name of their folder.
    [ -n "${HOME:-}" ] && [ "$HOME" != / ] && text="${text//"$HOME"/~}"
    printf '%s\n' "$text" | sed -E \
        -e 's/[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}/[hidden]/g' \
        -e 's/(token=)[^ "&]+/\1[hidden]/g' \
        -e 's/([Pp][Aa][Ss][Ss][Ww][Oo][Rr][Dd]|[Ss][Ee][Cc][Rr][Ee][Tt]|[Kk][Ee][Yy])=[^ ]+/\1=[hidden]/g' \
        -e 's/[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}/[address]/g'
}

log() {
    [ -n "$LOG" ] || return 0
    printf '%s %s\n' "$(date -u '+%H:%M:%S')" "$(clean "$1")" >>"$LOG" 2>/dev/null
    return 0
}

# hide_addresses LIST: the names of servers in a list of addresses. They say who someone is, as a number doesn't.
hide_addresses() {
    local address
    for address in $(printf '%s' "$1" | tr ',' ' '); do
        address="${address#*://}"; address="${address%%/*}"; address="${address%%:*}"
        case "$address" in '' | localhost | host.docker.internal | 127.0.0.1) ;; *) hide "$address" ;; esac
    done
}

hide() { [ -n "$1" ] && SECRETS[${#SECRETS[@]}]="$1"; return 0; }
say() { printf '%s\n' "$*"; log "$*"; }
title() { printf '\n%s%s%s\n' "$BOLD" "$*" "$PLAIN"; log "== $*"; }
good() { printf '%s✓%s %s\n' "$GREEN" "$PLAIN" "$*"; log "ok: $*"; }
warn() { printf '%s!%s %s\n' "$YELLOW" "$PLAIN" "$*"; log "warning: $*"; }
note() { printf '%s%s%s\n' "$DIM" "$*" "$PLAIN"; log "$*"; }

# Says what went wrong and what to do, and stops. The first line is the problem, the others are the way out.
fail() {
    printf '\n%s✗ %s%s\n' "$RED" "$1" "$PLAIN" >&2
    log "FAILED: $1"
    shift
    local line
    for line in "$@"; do printf '  %s\n' "$line" >&2; log "$line"; done
    if [ -n "$LOG" ] && [ -f "$LOG" ]; then
        printf '\n  %s\n' "Need help? Send this file to $SUPPORT, or ask on $DISCORD" >&2
        printf '  %s\n' "$LOG" "Your license key, passwords and addresses are not in it." >&2
    fi
    exit 1
}

need_answer() {
    [ "$INTERACTIVE" = yes ] || fail "This needs an answer: $1" \
        "There is no terminal to ask in. Give it as an option or in a settings file. See --help."
}

# ask VARIABLE "Question" "default"
# Its own variable has a name that nobody else uses. Otherwise the answer would end up in that one and be lost.
ask() {
    local _typed=""
    need_answer "$2"
    if [ -n "${3:-}" ]; then printf '%s %s[%s]%s: ' "$2" "$DIM" "$3" "$PLAIN"; else printf '%s: ' "$2"; fi
    IFS= read -r _typed <&3 || fail "Stopped."
    _typed="${_typed%"$CR"}"
    [ -n "$_typed" ] || _typed="${3:-}"
    printf -v "$1" '%s' "$_typed"
}

# The same, but what is typed doesn't show.
ask_hidden() {
    local _typed=""
    need_answer "$2"
    printf '%s: ' "$2"
    if [ -t 3 ]; then
        IFS= read -rs _typed <&3 || fail "Stopped."
    else
        IFS= read -r _typed <&3 || fail "Stopped."
    fi
    printf '\n'
    hide "$_typed"
    printf -v "$1" '%s' "$_typed"
}

# yes_no "Question" y|n: the second is what Enter means.
yes_no() {
    local reply
    while :; do
        if [ "$2" = y ]; then ask reply "$1 (Y/n)"; else ask reply "$1 (y/N)"; fi
        case "${reply:-$2}" in
            [Yy] | [Yy][Ee][Ss]) return 0 ;;
            [Nn] | [Nn][Oo]) return 1 ;;
        esac
        say "Please answer yes or no."
    done
}

# choose VARIABLE "Question" default-value value "Text" value "Text" ...
choose() {
    local variable="$1" question="$2" default="$3" reply number=0 standard=1
    shift 3
    local values=()
    printf '\n%s\n' "$question"
    while [ $# -gt 0 ]; do
        number=$((number + 1))
        values[number]="$1"
        [ "$1" = "$default" ] && standard=$number
        printf '  %s) %s\n' "$number" "$2"
        shift 2
    done
    while :; do
        ask reply "Your choice" "$standard"
        case "$reply" in
            *[!0-9]* | "") ;;
            *) if [ "$reply" -ge 1 ] && [ "$reply" -le "$number" ]; then
                printf -v "$variable" '%s' "${values[reply]}"
                log "chose ${values[reply]} for: $question"
                return 0
            fi ;;
        esac
        say "Type a number from 1 to $number."
    done
}

# --- Small helpers ----------------------------------------------------------------------------------------------------

have() { command -v "$1" >/dev/null 2>&1; }
is_mac() { [ "$(uname -s)" = Darwin ]; }

cleanup() { [ -n "$WORK" ] && rm -rf "$WORK"; return 0; }
trap cleanup EXIT
trap 'printf "\n"; fail "Stopped." "Nothing is lost. Run the script again to go on."' INT TERM

make_work_folder() {
    WORK=$(mktemp -d "${TMPDIR:-/tmp}/pennypusher.XXXXXX") || fail "Could not make a temporary folder."
    chmod 700 "$WORK"
}

start_log() {
    mkdir -p "$DIR/logs" 2>/dev/null && LOG="$DIR/logs/$1-$(date -u '+%Y%m%d-%H%M%S').log" && : >"$LOG" 2>/dev/null \
        || { LOG=""; return 0; }
    chmod 600 "$LOG"
    log "$1 script $INSTALLER_VERSION on $(uname -sm)"
}

# Runs a command with its output in the log. Shows it when the command fails.
run() {
    local output status
    log "\$ $*"
    output=$("$@" 2>&1)
    status=$?
    [ -n "$output" ] && log "$output"
    if [ $status -ne 0 ]; then printf '%s\n' "$output" | tail -n 15 >&2; fi
    return $status
}

# full_path PATH: without ~ and relative parts, also when it doesn't exist yet. Links are followed.
full_path() {
    local path="$1" rest="" resolved
    case "$path" in "~") path="$HOME" ;; "~/"*) path="$HOME/${path#"~/"}" ;; esac
    case "$path" in /*) ;; *) path="$PWD/$path" ;; esac
    while [ ! -d "$path" ]; do rest="/$(basename "$path")$rest"; path=$(dirname "$path"); done
    # The data folders belong to another user on Linux, and then can't be entered. Their own folder can.
    if resolved=$(cd "$path" 2>/dev/null && pwd -P); then path="$resolved"
    elif resolved=$(cd "$(dirname "$path")" 2>/dev/null && pwd -P); then path="${resolved%/}/$(basename "$path")"; fi
    path="${path%/}$rest"
    printf '%s' "${path:-/}"
}

# is_inside PATH FOLDER: the folder itself counts too.
is_inside() { case "$1/" in "${2%/}"/*) return 0 ;; esac; return 1; }

# newer VERSION OTHER: by number. The stable version is newer than a beta with the same number.
newer() {
    awk -v a="$1" -v b="$2" 'BEGIN {
        x = a; y = b; sub(/-beta$/, "", x); sub(/-beta$/, "", y)
        split(x, p, "."); split(y, q, ".")
        for (i = 1; i <= 3; i++) if (p[i] + 0 != q[i] + 0) exit !(p[i] + 0 > q[i] + 0)
        exit !(a !~ /-beta$/ && b ~ /-beta$/)
    }'
}

random_text() { LC_ALL=C tr -dc 'A-HJ-NP-Za-km-z2-9' </dev/urandom 2>/dev/null | head -c "$1"; }

sha256() { if have sha256sum; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -d' ' -f1; }

free_megabytes() { df -Pk "$1" 2>/dev/null | awk 'NR == 2 { print int($4 / 1024) }'; }

open_link() {
    [ "$INTERACTIVE" = yes ] && [ -z "${PP_TEST_ANSWERS:-}" ] || return 1
    if is_mac; then open "$1" 2>/dev/null; elif [ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]; then
        (xdg-open "$1" >/dev/null 2>&1 &)
    else return 1; fi
}

# Turns JSON into lines such as server.0.version=2.63.0, without needing jq.
json_lines() {
    LC_ALL=C awk '
        function skip() { while (pos <= len && index(" \t\r\n", substr(text, pos, 1))) pos++ }
        function string(   out, c) {
            out = ""; pos++
            while (pos <= len) {
                c = substr(text, pos, 1)
                if (c == "\"") { pos++; return out }
                if (c == "\\") {
                    pos++; c = substr(text, pos, 1)
                    if (c == "n") c = " "; else if (c == "t") c = " "; else if (c == "r") c = ""
                    else if (c == "u") { pos += 4; c = "?" }
                }
                out = out c; pos++
            }
            return out
        }
        function value(path,   c, key, n, start) {
            skip(); c = substr(text, pos, 1)
            if (c == "{") {
                pos++; skip()
                if (substr(text, pos, 1) == "}") { pos++; return }
                while (pos <= len) {
                    skip(); key = string(); skip(); pos++
                    value(path == "" ? key : path "." key); skip()
                    c = substr(text, pos, 1); pos++
                    if (c != ",") return
                }
            } else if (c == "[") {
                pos++; skip(); n = 0
                if (substr(text, pos, 1) == "]") { pos++; return }
                while (pos <= len) {
                    value(path "." n); n++; skip()
                    c = substr(text, pos, 1); pos++
                    if (c != ",") return
                }
            } else if (c == "\"") {
                print path "=" string()
            } else {
                start = pos
                while (pos <= len && !index(",]} \t\r\n", substr(text, pos, 1))) pos++
                print path "=" substr(text, start, pos - start)
            }
        }
        { text = text $0 "\n" }
        END { pos = 1; len = length(text); if (len) value("") }'
}

json_text() { printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' | tr -d '\000-\037'; }

# --- The settings file ------------------------------------------------------------------------------------------------

# How a value is written so that Docker Compose reads exactly the same back.
env_quote() {
    case "$1" in
        *[!A-Za-z0-9_./:,@%+=-]*) ;;
        *) printf '%s' "$1"; return ;;
    esac
    case "$1" in
        *\'*) printf '"%s"' "$(printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' -e 's/\$/\\$/g')" ;;
        *) printf "'%s'" "$1" ;;
    esac
}

# env_get NAME [file]
env_get() {
    local line value
    line=$(grep -E "^$1=" "${2:-$DIR/.env}" 2>/dev/null | tail -n 1)
    [ -n "$line" ] || return 0
    value="${line#*=}"
    value="${value%"$CR"}"
    case "$value" in
        \'*\') value="${value#\'}"; value="${value%\'}" ;;
        \"*\")
            value="${value#\"}"
            value=$(printf '%s' "${value%\"}" | sed -e 's/\\\([\\"$]\)/\1/g')
            ;;
    esac
    printf '%s' "$value"
}

# env_set NAME value [file]: changes the line, or the commented one, or adds it.
env_set() {
    local file="${3:-$DIR/.env}" line temporary
    line="$1=$(env_quote "$2")"
    temporary=$(mktemp "$file.XXXXXX") || return 1
    chmod 600 "$temporary"
    NAME="$1" LINE="$line" awk '
        BEGIN { name = ENVIRON["NAME"]; line = ENVIRON["LINE"] }
        !done && (index($0, name "=") == 1 || index($0, "# " name "=") == 1) { print line; done = 1; next }
        index($0, name "=") == 1 { next }
        { print }
        END { if (!done) print line }' "$file" >"$temporary" && mv "$temporary" "$file"
}

# .pennypusher marks a folder as ours, and remembers what the scripts need to know.
mark_get() { sed -n "s/^$1=//p" "$DIR/.pennypusher" 2>/dev/null | tail -n 1; }
mark_set() {
    local file="$DIR/.pennypusher"
    { [ -f "$file" ] && grep -v "^$1=" "$file"; printf '%s=%s\n' "$1" "$2"; } >"$file.new" && mv "$file.new" "$file"
}

# What the last update left to go back to.
previous_get() { sed -n "s/^$1=//p" "$DIR/previous/about" 2>/dev/null; }

# --- Docker -----------------------------------------------------------------------------------------------------------

# Sets DOCKER to a command that works. Returns 1 when Docker is missing, 2 when it doesn't run.
find_docker() {
    have docker || return 1
    DOCKER=(docker)
    "${DOCKER[@]}" info >/dev/null 2>&1 && return 0
    # On Linux, only root and the group "docker" may use it.
    if ! is_mac && [ "$(id -u)" != 0 ] && have sudo; then
        if docker info 2>&1 | grep -qi 'permission denied'; then
            note "Docker needs administrator rights here, so your password may be asked for."
            if sudo docker info >/dev/null 2>&1; then DOCKER=(sudo docker); return 0; fi
        fi
    fi
    return 2
}

wait_for_docker() {
    local tries=0
    printf 'Waiting for Docker'
    while [ $tries -lt 90 ]; do
        find_docker >/dev/null && { printf '\n'; return 0; }
        printf '.'; sleep 2; tries=$((tries + 1))
    done
    printf '\n'
    return 1
}

need_docker() {
    find_docker
    case $? in
        0) ;;
        1) fail "Docker is not installed on this computer." "See $DOCS/install/requirements" ;;
        *)
            if is_mac && [ -d /Applications/Docker.app ]; then
                say "Docker is not running. Starting it."
                open -a Docker 2>/dev/null
                wait_for_docker && return 0
            fi
            fail "Docker is installed but doesn't answer." "Start Docker, wait until it is ready, and run this again."
            ;;
    esac
}

need_compose() {
    "${DOCKER[@]}" compose version >/dev/null 2>&1 || fail "Docker Compose is missing." \
        "It comes with Docker Desktop. On Linux, install the package docker-compose-plugin." \
        "See https://docs.docker.com/compose/install/"
}

dc() { "${DOCKER[@]}" compose --project-directory "$DIR" -f "$DIR/compose.yml" "$@" </dev/null; }
# The same for a command that reads what is piped into it.
dc_input() { "${DOCKER[@]}" compose --project-directory "$DIR" -f "$DIR/compose.yml" "$@"; }

manage() { dc exec -T api python manage.py "$@"; }
# For when the server isn't running.
manage_alone() { dc run --rm --no-deps -T --entrypoint python api manage.py "$@"; }

local_address() { printf 'http://localhost:%s' "$(env_get PORT)"; }

# Whether any part of PennyPusher runs or tries to. It can take minutes to answer, and somebody may have stopped it.
is_running() { [ -n "$(dc ps --quiet --status running --status restarting 2>/dev/null)" ]; }

# The proxy only reads its file when it starts. Somebody with a proxy of their own may have taken it out.
restart_with_files() {
    run dc up -d --remove-orphans || return 1
    if dc config --services 2>/dev/null | grep -qx proxy; then run dc restart proxy || return 1; fi
    wait_until_ready "${1:-}"
}

# The answer of the server about itself, as name=value lines. Empty while it doesn't answer.
server_state() {
    curl -fsS --max-time 10 --noproxy '*' "$(local_address)/api/health/ready" 2>/dev/null | json_lines
}

# Waits until the server is ready. With a version, it has to be that one.
wait_until_ready() {
    local expected="${1:-}" limit="${PP_WAIT_SECONDS:-600}" started state status
    started=$(date +%s)
    printf 'Starting PennyPusher. The first time takes a few minutes'
    while :; do
        state=$(server_state)
        case "$LF$state$LF" in
            *"${LF}status=ready$LF"*)
                if [ -z "$expected" ] || [ "$(printf '%s\n' "$state" | sed -n 's/^api_version=//p')" = "$expected" ]; then
                    printf '\n'
                    return 0
                fi
                ;;
        esac
        # A server that was refused stops with a code that says why. There is no use in waiting then.
        status=$(refusal_code)
        if [ -n "$status" ]; then printf '\n'; return "$status"; fi
        if [ $(($(date +%s) - started)) -ge "$limit" ]; then printf '\n'; return 1; fi
        printf '.'
        sleep "${PP_POLL_SECONDS:-3}"
    done
}

# 2, 3, 4 or 5 when the server refused to start: see "The server doesn't start" in the troubleshooting guide.
refusal_code() {
    local id code
    # One by one: with SQLite there is no init, and Compose then names neither.
    for id in $(dc ps -aq init 2>/dev/null) $(dc ps -aq api 2>/dev/null); do
        code=$("${DOCKER[@]}" inspect --format '{{if not .State.Running}}{{.State.ExitCode}}{{else if .State.Restarting}}{{.State.ExitCode}}{{end}}' "$id" 2>/dev/null)
        case "$code" in 2 | 3 | 4 | 5) printf '%s' "$code"; return ;; esac
    done
}

# After a failed start. Docker starts a refused server again and again, and while it runs there is no code to see.
why_not_started() {
    local tries=0 code=""
    while [ -z "$code" ] && [ $tries -lt 15 ]; do
        code=$(refusal_code)
        [ -n "$code" ] || sleep 1
        tries=$((tries + 1))
    done
    printf '%s' "${code:-1}"
}

# The server's own word for why it refused the license, such as ACTIVATION_LIMIT_REACHED.
refusal_reason() {
    dc logs --no-color --tail 60 2>/dev/null | sed -n 's/.*lokstep-runtime refused to start: \([A-Z_]*\).*/\1/p' | tail -n 1
}

explain_refusal() {
    local reason again="Then run this script again. It goes on where it stopped."
    reason=$(refusal_reason)
    log "Reason: ${reason:-unknown}"
    case "$reason" in
        ACTIVATION_LIMIT_REACHED) fail "Your license is already in use on another machine." \
            "Every new installation counts as one, also an earlier try on this computer." \
            "Write to $SUPPORT to free the other one. $again" ;;
        LICENSE_INVALID | LICENSE_EXPIRED | LICENSE_REQUIRED) fail "Your license has expired, was switched off, or doesn't cover this version." \
            "Look it up at $PORTAL, or write to $SUPPORT." ;;
        LICENSE_REVOKED) fail "This installation was removed from your license." "Write to $SUPPORT if you want to use it again." ;;
        BUILD_REVOKED) fail "This version of PennyPusher was withdrawn." "Install a newer one. See $DOCS/manage/update" ;;
        LICENSE_API_UNAVAILABLE | LICENSE_GRACE_EXPIRED) fail "The server can't reach the license portal." \
            "Check your internet connection, and whether a firewall blocks api.lokstep.net for Docker. $again" ;;
        LICENSE_RESPONSE_INVALID) fail "The server can't trust the answer of the license portal." \
            "Check the date and time of this computer, and whether a virus scanner or proxy changes secure connections. $again" ;;
        INSTALLATION_ID_UNAVAILABLE) fail "The server can't use its database." "Please send us the file below." ;;
        *) fail "The server refused your license.${reason:+ It says: $reason.}" "Look it up at $PORTAL, or write to $SUPPORT and send the file below." ;;
    esac
}

explain_start_failure() {
    log "$(dc ps -a 2>&1)"
    log "$(dc logs --no-color --tail 60 2>&1)"
    case "$1" in
        3) explain_refusal ;;
        2) fail "The server says that its files were changed, and stopped." \
            "Download it again with: docker compose pull. If that doesn't help, ask us." ;;
        4 | 5) fail "The server could not check itself and stopped." "This is on our side. Please send us the file below." ;;
        *) fail "PennyPusher didn't start." "What it said last:" "$(dc logs --no-color --no-log-prefix --tail 4 api 2>&1 | tail -n 4)" \
            "See $DOCS/manage/troubleshooting" ;;
    esac
}

# --- License ----------------------------------------------------------------------------------------------------------

# post PATH BODY: sends BODY to the license portal. The answer is in $WORK/answer, the status in HTTP_STATUS.
# The key goes in through a pipe, because options can be seen by every program on the computer.
post() {
    HTTP_STATUS=$(printf '%s' "$2" | curl -sS --max-time 30 -o "$WORK/answer" -w '%{http_code}' -H 'Content-Type: application/json' \
        -A "pennypusher-installer/$INSTALLER_VERSION" --data-binary @- "$LICENSE_API$1" 2>"$WORK/curl")
    local status=$?
    log "POST $1: HTTP $HTTP_STATUS, curl $status $(cat "$WORK/curl" 2>/dev/null)"
    case $status in
        0) ;;
        6 | 7 | 28) fail "The license portal can't be reached." "Check your internet connection, then run this again." ;;
        35 | 51 | 58 | 60) fail "The connection to the license portal is not secure, so it was stopped." \
            "Check the date and time of this computer. A company network or virus scanner can cause this too." ;;
        *) fail "The license portal can't be reached (curl error $status)." "$(cat "$WORK/curl")" ;;
    esac
}

# Checks LICENSE_KEY. Fills $WORK/versions and returns 1 when the key doesn't work.
check_license() {
    post /api/v1/runtime/license/versions/ "$(printf '{"license_key":"%s","app":"%s","images":["%s","%s"]}' \
        "$(json_text "$LICENSE_KEY")" "$APP_ID" "$SERVER_IMAGE" "$WEB_IMAGE")"
    case "$HTTP_STATUS" in
        200) json_lines <"$WORK/answer" >"$WORK/versions" ;;
        400) return 1 ;;
        429) fail "Too many tries with a license key from this network." "Wait an hour, then run this again." ;;
        *) fail "The license portal has a problem right now (HTTP $HTTP_STATUS)." "Try again in a few minutes." ;;
    esac
}

license_help() {
    say "A license key looks like 1a2b3c4d-1a2b-1a2b-1a2b-1a2b3c4d5e6f. It is in the email that came after you accepted"
    say "your invitation, and at $PORTAL"
    say ""
    say "  - No email? Look in your spam folder. The key is only sent once you have accepted the terms at"
    say "    $PORTAL"
    say "  - No invitation yet? The beta is for invited people. Ask for one: $SUPPORT"
}

# versions_of server|client: "2.63.0-beta<TAB>digest" lines, newest first. The first part is also the tag of the image.
versions_of() {
    awk -F= -v part="$1" '
        { split($1, path, "."); value = substr($0, index($0, "=") + 1) }
        path[1] == part { data[path[2], path[3]] = value; if (path[2] + 1 > count) count = path[2] + 1 }
        END {
            for (i = 0; i < count; i++) {
                if (data[i, "channel"] == "dev") continue
                print data[i, "version"] (data[i, "channel"] == "beta" ? "-beta" : "") "\t" data[i, "image_digest"]
            }
        }' "$WORK/versions"
}

digest_of() { versions_of "$1" | awk -F'\t' -v tag="$2" '$1 == tag { print $2; exit }'; }

# The web versions that were recorded as working with a server version, newest first.
web_versions_for() {
    local pairs
    pairs=$(awk -F= -v server="${1%-beta}" '
        { split($1, path, "."); value = substr($0, index($0, "=") + 1) }
        path[1] == "pairs" { pair[path[2], path[3]] = value; if (path[2] + 1 > count) count = path[2] + 1 }
        END { for (i = 0; i < count; i++) if (pair[i, "server"] == server) print pair[i, "client"] }' "$WORK/versions")
    versions_of client | awk -F'\t' -v pairs="$pairs" '
        BEGIN { n = split(pairs, list, "\n"); for (i = 1; i <= n; i++) works[list[i]] = 1 }
        { version = $1; sub(/-beta$/, "", version); if (version in works) print $1 }'
}

# newest_pair: SERVER_TAG and WEB_TAG of the newest server version that has a web version to go with it.
newest_pair() {
    local tag web
    SERVER_TAG="" WEB_TAG=""
    for tag in $(versions_of server | cut -f1); do
        web=$(web_versions_for "$tag" | head -n 1)
        if [ -n "$web" ]; then SERVER_TAG="$tag" WEB_TAG="$web"; return 0; fi
    done
    return 1
}

# --- Files of a release -----------------------------------------------------------------------------------------------

# A build that was never published has no files on GitHub.
is_release() { case "$1" in '' | *[!0-9.]*) return 1 ;; *.*.*) return 0 ;; *) return 1 ;; esac; }

# save_release_file VERSION NAME FILE: with the checksum that was published. 1 when it can't be downloaded, 2 when it is
# not what was published.
save_release_file() {
    local from="$RELEASES/download/v$1" expected
    run curl -fsSL --retry 2 --max-time 120 -o "$3" "$from/$2" \
        && run curl -fsSL --retry 2 --max-time 60 -o "$WORK/checksums" "$from/SHA256SUMS" || return 1
    expected=$(awk -v name="$2" '$2 == name || $2 == "*" name { print $1 }' "$WORK/checksums")
    [ -n "$expected" ] && [ "$expected" = "$(sha256 "$3")" ] || return 2
}

# Somebody is there to ask, or said yes to everything.
may_change() { [ "$INTERACTIVE" = yes ] || [ -n "${YES:-}${PP_YES:-}" ]; }

# use_newest_script NAME OPTIONS...: goes on with the newest version of this script, if there is one and the person
# wants it. Without internet or with a broken download, it goes on with this one.
use_newest_script() {
    local name="$1" newest status
    shift
    [ -z "${PP_KEEP_SCRIPT:-}" ] && is_release "$INSTALLER_VERSION" || return 0
    newest=$(curl -fsSL --max-time 5 "$RELEASES/latest/download/VERSION" 2>/dev/null | tr -d '\r\n')
    if ! is_release "$newest"; then
        note "GitHub didn't say whether there is a newer version of this script. Going on with this one, $INSTALLER_VERSION."
        return 0
    fi
    newer "$newest" "$INSTALLER_VERSION" || return 0
    say "There is a newer version of this script: $newest. This is $INSTALLER_VERSION."
    # Only looking must not change anything, and neither must a scheduled run that nobody gave --yes.
    [ -z "${CHECK:-}" ] && may_change || return 0
    if [ "$INTERACTIVE" = yes ]; then yes_no "Use the new one?" y || return 0; fi
    if ! save_release_file "$newest" "$name" "$WORK/$name"; then
        warn "The new one could not be downloaded, or is not what was published. Going on with this one."
        return 0
    fi
    say "Going on with version $newest"
    # What a test has not answered yet.
    if [ -n "${PP_TEST_ANSWERS:-}" ]; then cat <&3 >"$WORK/answers"; export PP_TEST_ANSWERS="$WORK/answers"; fi
    # Ctrl-C reaches the new script too, which then says what it has to. It doesn't look for a newer one again.
    trap : INT TERM
    PP_KEEP_SCRIPT=yes bash "$WORK/$name" "$@"
    status=$?
    LOG=""
    exit $status
}

# Downloads the bundle with the Compose files and scripts and checks it. It is then in $WORK/bundle. It is the one of the
# same release as this script, because they are made for each other. Only when newer files are there already, for example
# because this is an old copy of the script, it is the one of those.
get_bundle() {
    local known
    known=$([ -z "$DIR" ] || mark_get installer)
    FILES_VERSION="$INSTALLER_VERSION"
    if is_release "$INSTALLER_VERSION" && is_release "$known" && newer "$known" "$INSTALLER_VERSION"; then FILES_VERSION="$known"; fi
    mkdir -p "$WORK/bundle"
    if [ -n "${PP_BUNDLE:-}" ]; then
        cp -R "$PP_BUNDLE/." "$WORK/bundle/" || fail "There is no bundle at $PP_BUNDLE."
        return 0
    fi
    save_release_file "$FILES_VERSION" pennypusher.tar.gz "$WORK/bundle.tar.gz"
    case $? in
        0) ;;
        1) fail "The files of PennyPusher could not be downloaded from GitHub." "Check your internet connection and try again." ;;
        *) fail "The downloaded files are not what was published, so they were not used." "Try again later. If it happens again, tell us: $SUPPORT" ;;
    esac
    tar -xzf "$WORK/bundle.tar.gz" -C "$WORK/bundle" || fail "The downloaded files can't be opened."
}

# is_ours NAME MARK NEW: whether this file is as we put it there, and not changed by the person. It is also when it is the
# new one already, because then only writing down the mark was interrupted.
is_ours() {
    local now known
    [ -f "$DIR/$1" ] || return 0
    now=$(sha256 "$DIR/$1") known=$(mark_get "$2")
    [ "$now" != "$(sha256 "$3")" ] || return 0
    # Versions up to 1.0.2 didn't write down which nginx.conf.template they put there. These are the ones they had.
    [ -n "$known" ] || [ "$2" != nginx_sum ] || known="9e5c4e0debcc7f8c1cdf4b4ab1087f9093dda8f26814168d87e63df876e46369 44cc47548c1e40d8ce23a29e984d08007ebe2317af19de1ef9d8447f6cf661d3"
    [ -n "$known" ] || return 0
    case " $known " in *" $now "*) return 0 ;; esac
    return 1
}

# Puts the Compose file and scripts of the bundle in the folder. A Compose file that the person changed is left alone.
place_files() {
    local source="$WORK/bundle/compose.$1.yml" name
    [ -f "$source" ] || fail "The download has no setup for the database \"$1\"."
    if ! is_ours compose.yml compose_sum "$source"; then
        cp "$source" "$DIR/compose.new.yml"
        warn "You changed compose.yml, so it was left as it is. The new one is compose.new.yml: copy what you need from it."
    else
        cp "$source" "$DIR/compose.yml"
        mark_set compose_sum "$(sha256 "$source")"
    fi
    source="$WORK/bundle/nginx.conf.template"
    if is_ours nginx.conf.template nginx_sum "$source"; then
        cp "$source" "$DIR/nginx.conf.template"
        mark_set nginx_sum "$(sha256 "$source")"
    else
        cp "$source" "$DIR/nginx.conf.new.template"
        warn "You changed nginx.conf.template, so it was left as it is. The new one is nginx.conf.new.template: copy what you need from it."
    fi
    cp "$WORK/bundle/.env.example" "$DIR/"
    for name in update.sh uninstall.sh; do
        # Replaced in one step, because one of them may be the script that runs now.
        cp "$WORK/bundle/$name" "$DIR/$name.new" && chmod 755 "$DIR/$name.new" && mv "$DIR/$name.new" "$DIR/$name"
    done
}

# Downloads an image and makes sure it is the one that was published.
get_image() {
    local image="$1" tag="$2" digest="$3"
    [ -n "${PP_SKIP_PULL:-}" ] && return 0
    say "Downloading $image:$tag"
    if [ -n "$digest" ]; then
        run "${DOCKER[@]}" pull --quiet "$image@$digest" && run "${DOCKER[@]}" tag "$image@$digest" "$image:$tag" \
            || return 1
    else
        run "${DOCKER[@]}" pull --quiet "$image:$tag" || return 1
    fi
}

# With PP_SKIP_PULL, images are made by a test, which also needs them afterwards.
remove_image() { [ -n "${PP_SKIP_PULL:-}" ] || "${DOCKER[@]}" image rm "$1" >/dev/null 2>&1; }
have_image() { "${DOCKER[@]}" image inspect "$1" >/dev/null 2>&1; }

get_images() {
    get_image "$SERVER_IMAGE" "$1" "$(digest_of server "$1")" || return 1
    if [ -n "$2" ]; then get_image "$WEB_IMAGE" "$2" "$(digest_of client "$2")" || return 1; fi
    [ -n "${PP_SKIP_PULL:-}" ] || run dc pull --quiet --ignore-pull-failures || return 1
}

# Finds the folder of an existing installation: --dir, the folder of this script, or the usual one.
find_installation() {
    local here
    if [ -z "$DIR" ]; then
        here=$(cd "$(dirname "${BASH_SOURCE[0]:-.}")" 2>/dev/null && pwd)
        if [ -f "$here/.pennypusher" ]; then DIR="$here"; else DIR=$(default_folder); fi
    fi
    [ -f "$DIR/.pennypusher" ] || fail "There is no PennyPusher in $DIR." "Give its folder with --dir."
    DIR=$(cd "$DIR" && pwd)
    [ -r "$DIR/.env" ] || fail "You can't read the settings in $DIR." "Run this as the person who installed PennyPusher."
    LICENSE_KEY=$(env_get LOKSTEP_LICENSE_KEY)
    hide "$LICENSE_KEY"
    hide "$(env_get DB_PASSWORD)"
    hide "$(env_get DOCUMENT_S3_SECRET_ACCESS_KEY)"
    hide_settings
}

# The addresses in the settings. Before the first line of a log is written.
hide_settings() {
    hide_addresses "$(env_get SERVER_URL),$(env_get FRONTEND_URLS),$(env_get DB_HOST),$(env_get DOCUMENT_S3_ENDPOINT_URL)"
}

default_folder() {
    if is_mac; then printf '%s/Library/Application Support/PennyPusher' "$HOME"; else printf '/opt/pennypusher'; fi
}
