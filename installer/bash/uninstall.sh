#!/usr/bin/env bash
# Removes PennyPusher. Your data stays unless you say otherwise. https://pennypusher.net/docs/manage/uninstall

set -u
#@include common.sh

usage() {
    cat <<'TEXT'
Removes PennyPusher. Your data stays, unless you ask to delete it.

  bash uninstall.sh [options]

  --delete-data         Delete the data too. It asks for a typed confirmation.
  --backup-to FILE      Where the last backup goes before data is deleted.
  --no-backup           Don't make a last backup.
  --dir FOLDER          Where PennyPusher is. Without it: the folder of this script.
  --yes                 Don't ask anything. With --delete-data, also give --confirm "delete my data".
  --confirm TEXT
  --help

It never removes Docker, an external database, or files in S3 or R2.
TEXT
}

DELETE="" BACKUP_TO="" NO_BACKUP="" YES="${PP_YES:-}" CONFIRM=""
LEFT=()

read_options() {
    while [ $# -gt 0 ]; do
        case "$1" in
            --help | -h) usage; exit 0 ;;
            --delete-data) DELETE=yes ;;
            --no-backup) NO_BACKUP=yes ;;
            --yes) YES=yes ;;
            --backup-to | --confirm | --dir)
                [ $# -ge 2 ] || fail "$1 needs a value."
                case "$1" in --backup-to) BACKUP_TO="$2" ;; --confirm) CONFIRM="$2" ;; *) DIR="$2" ;; esac
                shift ;;
            *) fail "Unknown option: $1" "See --help." ;;
        esac
        shift
    done
    [ -z "$YES" ] || INTERACTIVE=no
}

data_places() {
    local name place
    for name in STATE_LOCATION DATABASE_LOCATION REDIS_LOCATION DOCUMENTS_LOCATION BACKUPS_LOCATION; do
        place=$(env_get $name)
        case "$place" in '') continue ;; ./*) place="$DIR/${place#./}" ;; esac
        printf '%s\n' "$(full_path "$place")"
    done
}

confirm_deleting() {
    local reply
    title "Delete all data"
    say "This deletes everything in PennyPusher, for everyone who uses it: accounts, budgets, expenses, documents,"
    say "settings and backups. It can't be undone. Everything in these folders goes:"
    data_places | sed 's/^/  /'
    if [ "$(mark_get database)" = external ]; then
        say "Your external database is not touched. Delete \"$(env_get DB_NAME)\" on $(env_get DB_HOST) there yourself."
    fi
    if [ "$(env_get DOCUMENT_STORAGE_BACKEND)" = s3 ]; then
        say "Your documents in the bucket \"$(env_get DOCUMENT_S3_BUCKET)\" are not touched. Delete them there yourself."
    fi
    if [ "$INTERACTIVE" = yes ]; then ask reply "Type \"delete my data\" to go on"; else reply="$CONFIRM"; fi
    [ "$reply" = "delete my data" ] || fail "Stopped." "Nothing was removed."
}

last_backup() {
    local target="$BACKUP_TO" answer archive place
    [ -z "$NO_BACKUP" ] || return 0
    if [ -z "$target" ] && [ "$INTERACTIVE" = yes ]; then
        yes_no "Make a last backup first, outside this folder?" y || return 0
        ask target "File for the backup" "$HOME/pennypusher-backup-$(date '+%Y-%m-%d').tar.gz"
    fi
    [ -n "$target" ] || fail "Say what to do with a last backup." "Use --backup-to FILE, or --no-backup."
    target=$(full_path "$target")
    [ -d "$(dirname "$target")" ] || fail "There is no folder $(dirname "$target")." "Nothing was removed."
    { data_places; full_path "$DIR"; printf '\n'; } >"$WORK/places"
    while IFS= read -r place; do
        if is_inside "$target" "$place"; then fail "The backup would be in $place, which is about to be deleted." "Choose another place. Nothing was removed."; fi
    done <"$WORK/places"
    [ ! -e "$target" ] || fail "There is already a file $target." "Nothing was removed."
    [ -n "$(server_state)" ] || { say "Starting PennyPusher for the backup"; run dc up -d; wait_until_ready || fail "PennyPusher doesn't start, so it can't make a backup." "Nothing was removed. Use --no-backup to go on without one."; }
    answer=$(manage backup --label last 2>&1); log "$answer"
    archive=$(printf '%s\n' "$answer" | sed -n 's/^Backup written to //p' | tail -n 1 | tr -d '\r')
    # Listing it reads it to the end, so a copy that was cut off is noticed.
    ( umask 077; dc exec -T api cat "$archive" >"$target" ) && [ -n "$archive" ] \
        && tar -tzf "$target" >"$WORK/list" 2>/dev/null && grep -qx data.json "$WORK/list" \
        || { rm -f "$target"; fail "The backup did not work." "Nothing was removed."; }
    cp "$DIR/.env" "$target.env" && chmod 600 "$target.env"
    good "Backup: $target"
    say "  Its settings, with your license key: $target.env. Keep both files safe: they hold everything."
}

# The license counts this computer as one of its machines. With the data gone, a new installation would be another one.
only_machine_id() { tr -d '\r' | grep -Ex '[0-9A-Za-z-]{8,64}' | tail -n 1; } # the server also prints log lines

free_machine() {
    local machine
    machine=$(manage machine_id 2>/dev/null | only_machine_id)
    if [ -z "$machine" ]; then
        [ "$(mark_get database)" != mariadb ] || dc up -d --wait database >/dev/null 2>&1
        machine=$(manage_alone machine_id 2>/dev/null | only_machine_id)
    fi
    MACHINE="$machine"
}

tell_portal() {
    if [ -n "$MACHINE" ]; then
        # In a subshell, because having no internet must not stop the uninstall.
        if ( post /api/v1/runtime/license/release/ "$(printf '{"license_key":"%s","app":"%s","installation_id":"%s"}' \
            "$(json_text "$LICENSE_KEY")" "$APP_ID" "$MACHINE")" && [ "$HTTP_STATUS" = 200 ] ) >/dev/null 2>&1; then
            good "Your license can be used on another computer"
            return 0
        fi
    fi
    LEFT[${#LEFT[@]}]="Your license may still count this computer. Before you install PennyPusher somewhere else, write to $SUPPORT."
}

delete_folder_contents() {
    local place parent
    data_places >"$WORK/places"
    while IFS= read -r place; do
        [ -d "$place" ] || continue
        # Files made in the containers belong to other users on Linux, so a container deletes them.
        "${DOCKER[@]}" run --rm --user 0 --entrypoint find -v "$place:/folder" "$SERVER_IMAGE:$SERVER_TAG" /folder -mindepth 1 -delete </dev/null >/dev/null 2>&1 \
            || find "$place" -mindepth 1 -delete 2>/dev/null
        rmdir "$place" 2>/dev/null || LEFT[${#LEFT[@]}]="Could not delete $place"
    done <"$WORK/places"
    rmdir "$DIR/data" 2>/dev/null
}

# Only files that the scripts made. Anything else in the folder is the person's own.
delete_own_files() {
    rm -f "$DIR/.env" "$DIR/.env.example" "$DIR/compose.yml" "$DIR/compose.new.yml" "$DIR/nginx.conf.template" "$DIR/nginx.conf.new.template" \
        "$DIR/compose.changed.yml" "$DIR/nginx.conf.changed.template" \
        "$DIR/.pennypusher" "$DIR/update.sh" "$DIR/certificates/database-ca.pem"
    rmdir "$DIR/certificates" 2>/dev/null
    rm -rf "$DIR/previous" "$DIR/setup-before" "$DIR/logs"
    LOG=""
    rm -f "$DIR/uninstall.sh"
    rmdir "$DIR" 2>/dev/null || {
        if [ -n "$(ls -A "$DIR" 2>/dev/null)" ]; then LEFT[${#LEFT[@]}]="There are other files in $DIR, so it was not deleted."
        elif [ "$DIR" = /opt/pennypusher ]; then LEFT[${#LEFT[@]}]="The empty folder $DIR: sudo rmdir $DIR"
        else LEFT[${#LEFT[@]}]="The empty folder $DIR"; fi
    }
}

main() {
    local line
    read_options "$@"
    make_work_folder
    find_installation
    start_log uninstall
    SERVER_TAG=$(env_get SERVER_IMAGE_TAG)
    MACHINE=""
    printf '\n%sRemove PennyPusher%s from %s\n' "$BOLD" "$PLAIN" "$DIR"
    if ! find_docker; then
        fail "Docker isn't running, so its containers can't be removed." "Start Docker and run this again. Your data is untouched."
    fi
    need_compose
    if [ -z "$DELETE" ] && [ "$INTERACTIVE" = yes ]; then
        choose DELETE "What about your data?" keep \
            keep "Keep it, so it is there if you install PennyPusher again" \
            yes "Delete it too"
        if [ "$DELETE" = keep ]; then DELETE=""; fi
    fi
    if [ -n "$DELETE" ]; then
        confirm_deleting
        last_backup
        free_machine
    elif [ "$INTERACTIVE" = yes ]; then yes_no "Remove PennyPusher and keep the data?" y || fail "Stopped." "Nothing was removed."
    elif [ -z "$YES" ]; then fail "This needs --yes when there is nobody to ask."; fi

    title "Removing"
    if [ -n "$DELETE" ]; then
        run dc down --volumes --remove-orphans --timeout 30 || LEFT[${#LEFT[@]}]="Some containers. See them with: docker ps -a"
        tell_portal
        delete_folder_contents
    else
        run dc down --remove-orphans --timeout 30 || LEFT[${#LEFT[@]}]="Some containers. See them with: docker ps -a"
    fi
    for line in "$SERVER_IMAGE:$SERVER_TAG" "$WEB_IMAGE:$(env_get WEB_IMAGE_TAG)" \
        "$SERVER_IMAGE:$(previous_get server)" "$WEB_IMAGE:$(previous_get web)"; do
        have_image "$line" && { remove_image "$line" || LEFT[${#LEFT[@]}]="The image $line"; }
    done
    if [ -n "$DELETE" ]; then delete_own_files; else mark_set state kept; fi

    title "PennyPusher is removed"
    if [ -z "$DELETE" ]; then
        say "Your data is still in $DIR$(is_mac && printf ' and in Docker')."
        say "To use it again, run install.sh. To delete it, run: bash $(printf '%q' "$DIR")/uninstall.sh --delete-data"
    fi
    if [ ${#LEFT[@]} -gt 0 ]; then
        say "Left over:"
        for line in "${LEFT[@]}"; do say "  - $line"; done
    fi
    say "Docker is still installed. So are the images it shares with other programs, such as nginx and redis."
    say "Your license and account still exist. How to delete those: $DOCS/account/account"
}

main "$@"
