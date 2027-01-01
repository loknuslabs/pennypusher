#!/usr/bin/env bash
# Updates PennyPusher, or goes back to the version before. https://pennypusher.net/docs/manage/update

set -u
#@include common.sh

usage() {
    cat <<'TEXT'
Updates PennyPusher. It makes a backup first, and puts everything back if the new version doesn't work.

  bash update.sh [options]

  --check               Only say whether there is a newer version.
  --rollback            Go back to the version before the last update, with the data of that moment.
  --server-version V    This version instead of the newest one your license allows.
  --web-version V
  --dir FOLDER          Where PennyPusher is. Without it: the folder of this script.
  --yes                 Don't ask anything. It also uses the newest version of this script.
  --keep-script         Use this script, also when there is a newer version of it.
  --reset-external-database
                        With --yes: if going back needs it, PennyPusher's tables in an external database may
                        be deleted and filled again from the backup.
  --help
TEXT
}

CHECK="" ROLLBACK="" WANTED_SERVER="" WANTED_WEB="" YES="${PP_YES:-}" RESET_EXTERNAL="${PP_RESET_EXTERNAL_DATABASE:-}"

read_options() {
    while [ $# -gt 0 ]; do
        case "$1" in
            --help | -h) usage; exit 0 ;;
            --check) CHECK=yes ;;
            --rollback) ROLLBACK=yes ;;
            --yes) YES=yes ;;
            --keep-script) PP_KEEP_SCRIPT=yes ;;
            --reset-external-database) RESET_EXTERNAL=yes ;;
            --server-version | --web-version | --dir)
                [ $# -ge 2 ] || fail "$1 needs a value."
                case "$1" in --server-version) WANTED_SERVER="$2" ;; --web-version) WANTED_WEB="$2" ;; *) DIR="$2" ;; esac
                shift ;;
            *) fail "Unknown option: $1" "See --help." ;;
        esac
        shift
    done
    [ -z "$YES" ] || INTERACTIVE=no
}

channel_of() { case "$1" in *-beta) printf beta ;; *) printf stable ;; esac; }

# Sets SERVER_TAG and WEB_TAG to what should run.
choose_update() {
    local tag web
    SERVER_TAG="$NOW_SERVER" WEB_TAG="$NOW_WEB"
    if [ -n "$WANTED_SERVER" ]; then
        SERVER_TAG="$WANTED_SERVER"
        if newer "$NOW_SERVER" "$SERVER_TAG"; then
            fail "Version $SERVER_TAG is older than the one you have, $NOW_SERVER." \
                "An older version can't read newer data. To go back to the version before the last update, use --rollback."
        fi
        versions_of server | cut -f1 | grep -qxF -- "$SERVER_TAG" || fail "Your license doesn't allow server version $SERVER_TAG, or it doesn't exist." \
            "You can use: $(versions_of server | cut -f1 | head -n 8 | tr '\n' ' ')"
    else
        # The newest one with a web version to go with it. Someone on stable never gets a beta without asking for it.
        for tag in $(versions_of server | cut -f1); do
            newer "$tag" "$NOW_SERVER" || continue
            if [ "$(channel_of "$NOW_SERVER")" = stable ] && [ "$(channel_of "$tag")" = beta ]; then continue; fi
            if [ -z "$NOW_WEB" ] || [ -n "$(web_versions_for "$tag" | head -n 1)" ]; then SERVER_TAG="$tag"; break; fi
        done
    fi
    [ -n "$NOW_WEB" ] || return 0
    if [ -n "$WANTED_WEB" ]; then
        WEB_TAG="$WANTED_WEB"
        versions_of client | cut -f1 | grep -qxF -- "$WEB_TAG" || fail "There is no web version $WEB_TAG for your license."
    else
        web=$(web_versions_for "$SERVER_TAG" | head -n 1)
        if [ -n "$web" ] && newer "$web" "$NOW_WEB"; then WEB_TAG="$web"; fi
    fi
}

backups_folder_space() {
    local folder
    folder=$(env_get BACKUPS_LOCATION)
    case "$folder" in ./*) folder="$DIR/${folder#./}" ;; '') folder="$DIR" ;; esac
    free_megabytes "$folder"
}

# A backup that daily cleaning doesn't touch, and a copy of the settings, which are not in it.
make_backup() {
    local answer archive
    STAMP=$(date -u '+%Y%m%dT%H%M%SZ')
    say "Making a backup"
    answer=$(manage backup --label before-update 2>&1) || { log "$answer"; return 1; }
    log "$answer"
    archive=$(printf '%s\n' "$answer" | sed -n 's/^Backup written to //p' | tail -n 1 | tr -d '\r')
    [ -n "$archive" ] || return 1
    BACKUP="/backups/updates/$STAMP.tar.gz"
    # Read to the end, so a broken archive is found now and not when it is needed.
    dc_input exec -T api python - "$archive" "$BACKUP" <<'PYTHON' >"$WORK/check" 2>&1 || { log "$(cat "$WORK/check")"; return 1; }
#@python archive_check
PYTHON
    PREVIOUS="$DIR/previous"
    rm -rf "$PREVIOUS.new" && mkdir -m 700 "$PREVIOUS.new" \
        && cp -p "$DIR/.env" "$DIR/compose.yml" "$DIR/nginx.conf.template" "$DIR/.pennypusher" "$PREVIOUS.new/" \
        && printf 'backup=%s\nserver=%s\nweb=%s\n' "$BACKUP" "$NOW_SERVER" "$NOW_WEB" >"$PREVIOUS.new/about" || return 1
    good "Backup made and checked"
}

may_reset_database() {
    local reply
    [ "$(mark_get database)" = external ] || return 0
    [ -z "$RESET_EXTERNAL" ] || return 0
    if [ "$INTERACTIVE" != yes ]; then return 1; fi
    say ""
    warn "Going back means changing your external database."
    say "PennyPusher's tables in \"$(env_get DB_NAME)\" on $(env_get DB_HOST) are deleted and filled again from the backup."
    say "So is every table that was added to this database since that backup, also by another program."
    ask reply "Type \"reset my database\" to go on, or press Enter to do it yourself later"
    [ "$reply" = "reset my database" ]
}

# The version to go back to has to be on this computer before anything is stopped.
have_previous_version() {
    local server web
    server=$(previous_get server) web=$(previous_get web)
    have_image "$SERVER_IMAGE:$server" || get_image "$SERVER_IMAGE" "$server" "" || return 1
    [ -z "$web" ] || have_image "$WEB_IMAGE:$web" || get_image "$WEB_IMAGE" "$web" ""
}

# Puts back the version, settings and data from before the update.
go_back() {
    local backup name
    backup=$(previous_get backup)
    title "Going back to $(previous_get server)"
    # Docker may not be able to read the setup files of a refresh that was stopped halfway.
    [ "$(mark_get setup)" != changing ] || copy_old_files
    dc stop >/dev/null 2>&1
    if ! may_reset_database; then
        fail "PennyPusher is stopped, and your external database was not touched." \
            "The backup is $backup, in the backups folder." \
            "To go back later, run: bash $(printf '%q' "$DIR")/update.sh --rollback" \
            "To do it by hand: $DOCS/manage/update#going-back-by-hand"
    fi
    dc down --remove-orphans >/dev/null 2>&1
    for name in .env compose.yml nginx.conf.template .pennypusher; do cp -p "$DIR/previous/$name" "$DIR/$name" || return 1; done
    rm -rf "$DIR/setup-before"
    # Until this is done, the database can be empty. Nothing else may start then, and no backup may be deleted.
    mark_set state going-back
    # Only what the restore needs. The old version must not start before the old data is back.
    case "$(mark_get database)" in
        mariadb) run dc up -d --wait database redis || return 1 ;;
        *) run dc up -d --wait redis || return 1 ;;
    esac
    say "Putting the data back"
    run manage_alone restore "$backup" --yes --rebuild || return 1
    run dc up -d --remove-orphans || return 1
    wait_until_ready "$(previous_get server | sed 's/-beta$//')" || return 1
    mark_set state installed
}

rollback() {
    local when
    [ -f "$DIR/previous/about" ] || fail "There is nothing to go back to." "This folder has no backup of an update."
    when=$(previous_get backup); when="${when##*/}"; when="${when%.tar.gz}"
    title "Go back to server $(previous_get server)"
    warn "Everything that was added or changed since $when (UTC) is lost."
    if [ "$INTERACTIVE" = yes ]; then yes_no "Go back?" n || fail "Stopped." "Nothing was changed."
    elif [ -z "$YES" ]; then fail "This needs --yes when there is nobody to ask."; fi
    have_previous_version || fail "Version $(previous_get server) could not be downloaded." "Nothing was changed. Check your internet connection and try again."
    go_back || give_up
    rm -rf "$DIR/previous"
    good "PennyPusher runs version $(env_get SERVER_IMAGE_TAG) again"
}

give_up() {
    log "$(dc ps -a 2>&1)"
    log "$(dc logs --no-color --tail 80 2>&1)"
    fail "Going back did not work either. PennyPusher is not running." \
        "Your data is safe in the backup $(previous_get backup), in the backups folder. Don't delete it." \
        "You can try again: bash $(printf '%q' "$DIR")/update.sh --rollback" \
        "Please send us the file below. $DOCS/manage/update#going-back-by-hand"
}

# An update or a way back that was stopped halfway, for example because the computer was switched off.
finish_what_was_started() {
    case "$(mark_get state)" in
        going-back)
            warn "Going back to an older version was stopped halfway. That has to be finished first."
            ROLLBACK=yes ;;
        updating)
            [ -z "$ROLLBACK" ] || return 0
            warn "The last update was stopped halfway. Going on with it."
            if run dc up -d --remove-orphans && wait_until_ready "$(env_get SERVER_IMAGE_TAG | sed 's/-beta$//')"; then
                mark_set state installed
                good "PennyPusher runs version $(env_get SERVER_IMAGE_TAG)"
                return 0
            fi
            put_everything_back "$(env_get SERVER_IMAGE_TAG)" ;;
    esac
    [ -n "$ROLLBACK" ] || finish_setup_files
}

put_everything_back() {
    log "$(dc ps -a 2>&1)"
    log "$(dc logs --no-color --tail 80 2>&1)"
    warn "Version $1 doesn't work here. Everything is put back as it was."
    go_back || give_up
    rm -rf "$DIR/previous"
    fail "The update did not work. PennyPusher runs version $(env_get SERVER_IMAGE_TAG) again, with all your data." "Please send us the file below."
}

database_image() { sed -n 's/^ *image: *\(mariadb:.*\)$/\1/p' "$1"; }

# The scripts and setup files of this release, when PennyPusher itself is up to date. Otherwise a mistake in them would
# stay until the next version of PennyPusher.
#
# While the mark "setup" is "changing", the new files never worked yet and the old ones are in setup-before. Whatever stops
# this, finish_setup_files puts those back.
refresh_files() {
    local known name bundled old="$DIR/setup-before" changed="" works=yes
    is_release "$INSTALLER_VERSION" && may_change || return 0
    known=$(mark_get installer)
    ! is_release "$known" || newer "$INSTALLER_VERSION" "$known" || return 0
    case "$(mark_get setup)" in
        "later-$INSTALLER_VERSION") return 0 ;;
        "failed-$INSTALLER_VERSION")
            # A scheduled update would otherwise try this again every night.
            if [ "$INTERACTIVE" != yes ]; then
                warn "The setup files of version $INSTALLER_VERSION didn't work here before. To try them again, run this without --yes."
                return 0
            fi ;;
    esac
    if ! is_running; then
        note "PennyPusher is stopped, so it stays as it is. Its setup files are renewed when you run this while it runs."
        return 0
    fi
    get_bundle
    bundled="$WORK/bundle/compose.$(mark_get database).yml"
    if is_ours compose.yml compose_sum "$bundled" && [ "$(database_image "$DIR/compose.yml")" != "$(database_image "$bundled")" ]; then
        note "The newer setup files bring another version of the database. That waits for the next update, which makes a backup first."
        mark_set setup "later-$INSTALLER_VERSION"
        return 0
    fi
    rm -rf "$old" "$old.new" && mkdir "$old.new" || fail "You can't write in $DIR." "Nothing was changed."
    # Before the copy, so that the copy says it too.
    mark_set setup changing
    for name in compose.yml nginx.conf.template .pennypusher; do
        cp "$DIR/$name" "$old.new/" || fail "You can't write in $DIR." "Nothing was changed."
    done
    mv "$old.new" "$old" || fail "You can't write in $DIR." "Nothing was changed."
    place_files "$(mark_get database)"
    for name in compose.yml nginx.conf.template; do cmp -s "$DIR/$name" "$old/$name" || changed=yes; done
    if [ -n "$changed" ]; then
        say "The setup files are newer. PennyPusher is away for a moment."
        if ! restart_with_files "${NOW_SERVER%-beta}"; then
            log "$(dc ps -a 2>&1)"
            log "$(dc logs --no-color --tail 80 2>&1)"
            copy_old_files
            restart_with_files || works=""
            mark_set setup "failed-$INSTALLER_VERSION"
            rm -rf "$old"
            [ -n "$works" ] \
                || fail "The new setup files don't work here. The old ones are back, but PennyPusher doesn't answer with them either." "Your data was not touched. Please send us the file below."
            fail "The new setup files don't work here. PennyPusher runs with the old ones again." "Please send us the file below."
        fi
    fi
    mark_set installer "$FILES_VERSION"
    mark_set setup finished
    rm -rf "$old"
    good "The scripts and setup files are version $FILES_VERSION"
}

# They have the mark "changing" too, so until that is taken away, the next run does this again.
copy_old_files() {
    local name now
    [ -d "$DIR/setup-before" ] || return 0
    for name in compose.yml nginx.conf.template; do
        # Somebody may have changed the new one after the interruption.
        now=$(sha256 "$DIR/$name")
        case "$name" in compose.yml) set -- compose_sum compose.changed.yml ;; *) set -- nginx_sum nginx.conf.changed.template ;; esac
        if [ "$now" != "$(mark_get "$1")" ] && [ "$now" != "$(sha256 "$DIR/setup-before/$name")" ]; then
            cp "$DIR/$name" "$DIR/$2"
            warn "You changed $name. Your version is now in $2."
        fi
    done
    for name in compose.yml nginx.conf.template .pennypusher; do
        cp "$DIR/setup-before/$name" "$DIR/" || fail "The old setup files could not be put back." "They are in $DIR/setup-before. Your data was not touched."
    done
}

# When renewing the setup files was stopped halfway.
finish_setup_files() {
    [ "$(mark_get setup)" = changing ] || return 0
    if [ -n "$CHECK" ]; then
        warn "Renewing the setup files was stopped halfway. To finish it, run this without --check."
        return 0
    fi
    if [ -d "$DIR/setup-before" ]; then
        warn "Renewing the setup files was stopped halfway. Putting the old ones back first."
        copy_old_files
        # Without this container, somebody took PennyPusher down, for example to restore a backup by hand.
        if [ -n "$(dc ps --all --quiet api 2>/dev/null)" ]; then
            # Not the end: a newer version of these files may be what repairs it.
            restart_with_files || warn "PennyPusher doesn't answer with the old setup files."
        fi
    fi
    mark_set setup finished
    rm -rf "$DIR/setup-before"
}

main() {
    local status oldest_server oldest_web
    read_options "$@"
    make_work_folder
    find_installation
    case "$(mark_get state)" in installed | updating | going-back) ;; *) fail "The installation in $DIR is not finished." "Run install.sh again first." ;; esac
    start_log update
    need_docker
    need_compose
    finish_what_was_started
    NOW_SERVER=$(env_get SERVER_IMAGE_TAG) NOW_WEB=$(env_get WEB_IMAGE_TAG)
    [ -z "$(env_get WEB_UPSTREAM)" ] || NOW_WEB=""

    # Going back has to work without internet, and with the script that made the backup.
    if [ -n "$ROLLBACK" ]; then rollback; return 0; fi
    # The new script runs in a temporary folder, so it can't find PennyPusher beside it.
    use_newest_script update.sh "$@" --dir "$DIR"

    check_license || fail "Your license doesn't work any more." "Look it up at $PORTAL, or write to $SUPPORT. PennyPusher was not changed."
    choose_update
    if [ "$SERVER_TAG" = "$NOW_SERVER" ] && [ "$WEB_TAG" = "$NOW_WEB" ]; then
        good "You have the newest version: server $NOW_SERVER${NOW_WEB:+, web $NOW_WEB}"
        [ -n "$CHECK" ] || refresh_files
        return 0
    fi
    title "Update"
    printf '  %-12s %s\n' "Server" "$NOW_SERVER  →  $SERVER_TAG"
    [ -z "$NOW_WEB" ] || printf '  %-12s %s\n' "Web client" "$NOW_WEB  →  $WEB_TAG"
    say "  What's new: $DOCS/server/latest/reference/release-notes"
    [ -z "$CHECK" ] || return 0
    if [ "$(channel_of "$NOW_SERVER")" = stable ] && [ "$(channel_of "$SERVER_TAG")" = beta ]; then
        warn "This is a beta version. You can't go from it to a stable one until that has everything the beta has."
    fi
    if [ "$INTERACTIVE" = yes ]; then yes_no "Update now? PennyPusher is away for a few minutes" y || fail "Stopped." "Nothing was changed."
    elif [ -z "$YES" ]; then fail "This needs --yes when there is nobody to ask."; fi

    if [ -z "$(server_state)" ]; then
        say "PennyPusher is not running. Starting it, because only then it can make a backup."
        run dc up -d
        wait_until_ready || fail "PennyPusher doesn't start, so it can't make a backup." "Nothing was changed. See $DOCS/manage/troubleshooting"
    fi
    [ "$(backups_folder_space)" -ge "${PP_NEED_MEGABYTES:-2500}" ] \
        || fail "There is not enough free space for an update." "It needs about 2.5 GB. Free: $(backups_folder_space) MB. Nothing was changed."

    get_bundle
    get_images "$SERVER_TAG" "$WEB_TAG" || fail "The new version could not be downloaded." "Nothing was changed. Try again later."

    # From here nobody can add anything, so the backup has everything.
    title "Updating"
    run dc stop proxy
    dc stop worker beat >/dev/null 2>&1
    if ! make_backup; then
        run dc up -d && wait_until_ready && fail "The backup did not work, so nothing was updated." "PennyPusher runs again as before."
        fail "The backup did not work, so nothing was updated." "PennyPusher is stopped. Start it with: docker compose up -d, in $DIR"
    fi
    oldest_server=$(previous_get server) oldest_web=$(previous_get web)
    rm -rf "$DIR/previous" && mv "$DIR/previous.new" "$DIR/previous" || { run dc up -d; fail "The backup could not be put in place. Nothing was updated."; }

    mark_set state updating
    place_files "$(mark_get database)"
    env_set SERVER_IMAGE_TAG "$SERVER_TAG"
    [ -z "$NOW_WEB" ] || env_set WEB_IMAGE_TAG "$WEB_TAG"
    mark_set installer "$FILES_VERSION"
    status=1
    if run dc up -d --remove-orphans; then wait_until_ready "${SERVER_TAG%-beta}"; status=$?; fi
    [ $status -eq 0 ] || put_everything_back "$SERVER_TAG"
    mark_set state installed

    # Backups of earlier updates are not needed any more.
    dc exec -T api find /backups/updates -name '*.tar.gz' ! -name "$STAMP.tar.gz" -delete >/dev/null 2>&1
    # The version from before this update stays, so that going back works without internet. The one before that can go.
    case "$oldest_server" in '' | "$NOW_SERVER" | "$SERVER_TAG") ;; *) remove_image "$SERVER_IMAGE:$oldest_server" ;; esac
    case "$oldest_web" in '' | "$NOW_WEB" | "$WEB_TAG") ;; *) remove_image "$WEB_IMAGE:$oldest_web" ;; esac
    good "PennyPusher runs server $SERVER_TAG${NOW_WEB:+ and web $WEB_TAG}"
    note "Something wrong with it? This goes back: bash $(printf '%q' "$DIR")/update.sh --rollback"
}

main "$@"
