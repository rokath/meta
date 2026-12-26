#!/bin/sh

# Plattformabhaengige Syncthing-Wartung fuer macOS, Linux,
# Android/Termux und Windows/Git Bash. Bewusst ohne Bash-Erweiterungen.

set -u

PROGRAM=${0##*/}
SCRIPT_DIR=$(CDPATH= cd "$(dirname "$0")" 2>/dev/null && pwd -P) || exit 1
MASTER=$SCRIPT_DIR/master.stignore

dry_run=false
status_mode=false
show_all=false
list_limit=20
mode=both
mode_seen=
os_override=
aggressive_types=
show_protected=false
show_conflict_folders=false
restore_sync_conflicts=false
dedupe_conflicts=false
archive_conflicts=false
archive_days=30
archive_without_age=false
found_folders=0
had_errors=0
ignore_updated=0
files_deleted=0
dirs_deleted=0
conflicts_deleted=0
conflicts_archived=0
conflicts_restored=0
empty_dirs_removed=0
actions_skipped=0
execution_errors=0

FOLDERS_FILE=
IGNORE_FILE=
DELETE_FILES=
DELETE_DIRS=
PROTECTED_FILE=
CONFLICT_ALL=
CONFLICT_DIRS=
RESTORE_CANDIDATES=
RESTORE_CONFLICTS=
CONFLICT_IDENTICAL=
CONFLICT_DIFFERENT=
CONFLICT_MISSING=
CONFLICT_UNCLEAR=
ARCHIVE_CONFLICTS=
ARCHIVE_COLLISIONS=
FILTERED_PROTECTED=
SCAN_STATUS=

cleanup_temp() {
    [ -n "$FOLDERS_FILE" ] && rm -f "$FOLDERS_FILE"
    [ -n "$IGNORE_FILE" ] && rm -f "$IGNORE_FILE"
    [ -n "$DELETE_FILES" ] && rm -f "$DELETE_FILES"
    [ -n "$DELETE_DIRS" ] && rm -f "$DELETE_DIRS"
    [ -n "$PROTECTED_FILE" ] && rm -f "$PROTECTED_FILE"
    [ -n "$CONFLICT_ALL" ] && rm -f "$CONFLICT_ALL"
    [ -n "$CONFLICT_DIRS" ] && rm -f "$CONFLICT_DIRS"
    [ -n "$RESTORE_CANDIDATES" ] && rm -f "$RESTORE_CANDIDATES"
    [ -n "$RESTORE_CONFLICTS" ] && rm -f "$RESTORE_CONFLICTS"
    [ -n "$CONFLICT_IDENTICAL" ] && rm -f "$CONFLICT_IDENTICAL"
    [ -n "$CONFLICT_DIFFERENT" ] && rm -f "$CONFLICT_DIFFERENT"
    [ -n "$CONFLICT_MISSING" ] && rm -f "$CONFLICT_MISSING"
    [ -n "$CONFLICT_UNCLEAR" ] && rm -f "$CONFLICT_UNCLEAR"
    [ -n "$ARCHIVE_CONFLICTS" ] && rm -f "$ARCHIVE_CONFLICTS"
    [ -n "$ARCHIVE_COLLISIONS" ] && rm -f "$ARCHIVE_COLLISIONS"
    [ -n "$FILTERED_PROTECTED" ] && rm -f "$FILTERED_PROTECTED"
    [ -n "$SCAN_STATUS" ] && rm -f "$SCAN_STATUS"
}

trap cleanup_temp 0
trap 'cleanup_temp; exit 130' HUP INT TERM

show_aggressive_types() {
    cat <<'EOF'
Zulaessige Werte fuer --aggressive:
  all                  alle unten genannten aggressiven Bereinigungstypen
  ds-store             .DS_Store
  apple-double         ._* und .AppleDouble
  spotlight            .Spotlight-V100
  fseventsd            .fseventsd
  temporary-items      .TemporaryItems
  ls-override          .LSOverride
  thumbs-db            Thumbs.db, ehthumbs.db, ehthumbs_vista.db
  desktop-ini          Desktop.ini
  directory            .directory
  android-media-cache  Android/media/*/cache
  thumbnails           .thumbnails
  sync-conflicts       abweichende Konfliktkopien sofort archivieren

Beispiele:
  --aggressive all
  --aggressive desktop-ini
  --aggressive ds-store --aggressive thumbnails
  --aggressive sync-conflicts
  --aggressive list
EOF
}

usage() {
    cat <<EOF
Syncthing-Wartung: master.stignore verteilen und plattformfremde
Systemmetadaten entfernen.

Aufruf:
  $PROGRAM [OPTIONEN] [ELTERNORDNER ...]

Ohne ELTERNORDNER wird das aktuelle Verzeichnis verwendet. Bearbeitet werden
nur direkte Unterordner mit einer Syncthing-ID am Namensende, zum Beispiel
Fotos_abc12-def34_.

Optionen:
  -n, --dry-run           Plan anzeigen, nichts veraendern
      --status            kompakter Status ohne Aenderungen und ohne Pfadlisten
      --show-all          alle statt nur 20 Beispielpfade anzeigen
      --ignore-only       nur master.stignore verteilen
      --garbage-only      nur Garbage bereinigen
      --aggressive TYP    TYP aggressiv bereinigen; Pflichtwert, wiederholbar
      --dedupe-conflicts  byte-identische Konfliktkopien zum Loeschen planen
      --archive-conflicts [TAGE]
                          abweichende Konflikte archivieren; Standard: 30 Tage
      --show-protected    geschuetzte Beispielpfade zusaetzlich anzeigen
      --show-conflict-folders
                          jeden Ordner mit Konfliktkopien per ls -la anzeigen
      --restore-sync-conflicts
                          neueste Konfliktkopie bei fehlendem Original
                          auf den Originalnamen zurueckbenennen
      --os SYSTEM         Erkennung ueberschreiben:
                          windows, macos, linux oder android
  -h, --help              diese Hilfe anzeigen

Ein echter Lauf startet erst nach der exakten Eingabe "ja". Andere Eingaben
fragen erneut; abgebrochen werden kann mit Ctrl-C.
Vor jedem echten Lauf muss Syncthing lokal gestoppt oder pausiert werden.

EOF
    show_aggressive_types
    cat <<'EOF'

Konfliktkopien:
  --dedupe-conflicts vergleicht streng benannte *.sync-conflict-* Dateien mit
  dem exakten Original im selben Verzeichnis. Nur gleiche Groesse plus
  vollstaendige Byte-Identitaet (cmp) fuehren zu einem Loeschplan. Vor dem
  Loeschen wird erneut verglichen. Syncthing sollte dabei pausiert oder sicher
  im Stillstand sein.

  --restore-sync-conflicts benennt pro fehlendem Original nur die zeitlich
  neueste streng benannte Konfliktkopie auf den Originalnamen zurueck. Ist
  der Zielpfad als Datei, Ordner oder Symlink vorhanden, bleibt alles
  unangetastet. Weitere Konfliktkopien desselben Originals bleiben erhalten.

  --archive-conflicts verschiebt inhaltlich abweichende Konfliktkopien, die
  mindestens 30 Kalendertage alt sind. Eine andere Frist kann direkt folgen,
  zum Beispiel --archive-conflicts 90. Das Datum stammt aus dem Konfliktnamen.
  Fehlt das Original, bleibt die Konfliktkopie immer unangetastet.

  --aggressive sync-conflicts sowie --aggressive all archivieren alle
  geeigneten abweichenden Konfliktkopien ohne Altersfrist. Archiviert wird in
  einen benachbarten Ordner NAME_ID_sync-conflicts mit gleicher Unterstruktur.

Beispiele:
  syncthing-maintenance.sh --status /daten/Syncthing
  syncthing-maintenance.sh --dry-run --show-all /daten/Syncthing
  syncthing-maintenance.sh --dry-run --dedupe-conflicts /daten/Syncthing
  syncthing-maintenance.sh --dedupe-conflicts /daten/Syncthing
  syncthing-maintenance.sh --dry-run --archive-conflicts /daten/Syncthing
  syncthing-maintenance.sh --archive-conflicts 90 /daten/Syncthing
  syncthing-maintenance.sh --dedupe-conflicts --archive-conflicts /daten/Syncthing
EOF
}

valid_aggressive_type() {
    case $1 in
        all|ds-store|apple-double|spotlight|fseventsd|temporary-items|\
        ls-override|thumbs-db|desktop-ini|directory|android-media-cache|\
        thumbnails|sync-conflicts)
            return 0
            ;;
    esac
    return 1
}

add_aggressive_type() {
    add_type=$1
    case " $aggressive_types " in
        *" $add_type "*) ;;
        *) aggressive_types="$aggressive_types $add_type" ;;
    esac
}

while [ "$#" -gt 0 ]; do
    case $1 in
        -n|--dry-run)
            dry_run=true
            shift
            ;;
        --status)
            status_mode=true
            dry_run=true
            shift
            ;;
        --show-all)
            show_all=true
            shift
            ;;
        --ignore-only)
            if [ -n "$mode_seen" ] && [ "$mode_seen" != ignore ]; then
                printf 'Fehler: --ignore-only und --garbage-only sind nicht kombinierbar.\n' >&2
                exit 2
            fi
            mode=ignore
            mode_seen=ignore
            shift
            ;;
        --garbage-only)
            if [ -n "$mode_seen" ] && [ "$mode_seen" != garbage ]; then
                printf 'Fehler: --ignore-only und --garbage-only sind nicht kombinierbar.\n' >&2
                exit 2
            fi
            mode=garbage
            mode_seen=garbage
            shift
            ;;
        --aggressive)
            if [ "$#" -lt 2 ]; then
                printf 'Fehler: --aggressive benoetigt einen Pflichtwert.\n\n' >&2
                show_aggressive_types >&2
                exit 2
            fi
            if [ "$2" = list ]; then
                show_aggressive_types
                exit 0
            fi
            if ! valid_aggressive_type "$2"; then
                printf 'Fehler: Unbekannter aggressiver Dateityp: %s\n\n' "$2" >&2
                show_aggressive_types >&2
                exit 2
            fi
            add_aggressive_type "$2"
            shift 2
            ;;
        --show-protected)
            show_protected=true
            shift
            ;;
        --show-conflict-folders)
            show_conflict_folders=true
            shift
            ;;
        --restore-sync-conflicts)
            restore_sync_conflicts=true
            shift
            ;;
        --dedupe-conflicts)
            dedupe_conflicts=true
            shift
            ;;
        --archive-conflicts)
            archive_conflicts=true
            if [ "$#" -ge 2 ]; then
                case $2 in
                    ''|*[!0-9]*) shift ;;
                    *)
                        archive_days=$(awk -v n="$2" 'BEGIN { printf "%.0f\n", n + 0 }')
                        shift 2
                        ;;
                esac
            else
                shift
            fi
            ;;
        --archive-conflicts=*)
            archive_value=${1#*=}
            case $archive_value in
                ''|*[!0-9]*)
                    printf 'Fehler: --archive-conflicts erwartet eine Anzahl Tage.\n' >&2
                    exit 2
                    ;;
            esac
            archive_conflicts=true
            archive_days=$(awk -v n="$archive_value" 'BEGIN { printf "%.0f\n", n + 0 }')
            shift
            ;;
        --os)
            if [ "$#" -lt 2 ]; then
                printf 'Fehler: --os benoetigt windows, macos, linux oder android.\n' >&2
                exit 2
            fi
            case $2 in
                windows|macos|linux|android) os_override=$2 ;;
                *)
                    printf 'Fehler: Unbekanntes System fuer --os: %s\n' "$2" >&2
                    exit 2
                    ;;
            esac
            shift 2
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        --)
            shift
            break
            ;;
        -*)
            printf 'Fehler: Unbekannte Option: %s\n\n' "$1" >&2
            usage >&2
            exit 2
            ;;
        *)
            break
            ;;
    esac
done

if [ "$status_mode" = true ] && [ "$show_all" = true ]; then
    printf 'Fehler: --status ist kompakt und nicht mit --show-all kombinierbar.\n' >&2
    exit 2
fi

if [ "$status_mode" = true ] && [ "$show_protected" = true ]; then
    printf 'Fehler: --status ist kompakt und nicht mit --show-protected kombinierbar.\n' >&2
    exit 2
fi

if [ "$status_mode" = true ] && [ "$show_conflict_folders" = true ]; then
    printf 'Fehler: --status ist kompakt und nicht mit --show-conflict-folders kombinierbar.\n' >&2
    exit 2
fi

if [ "$mode" = ignore ] && [ -n "$aggressive_types" ]; then
    printf 'Fehler: --aggressive ist zusammen mit --ignore-only wirkungslos.\n' >&2
    exit 2
fi

if [ "$mode" = ignore ] && [ "$show_protected" = true ]; then
    printf 'Fehler: --show-protected ist zusammen mit --ignore-only wirkungslos.\n' >&2
    exit 2
fi

if [ "$mode" = ignore ] && [ "$show_conflict_folders" = true ]; then
    printf 'Fehler: --show-conflict-folders ist zusammen mit --ignore-only wirkungslos.\n' >&2
    exit 2
fi

if [ "$mode" = ignore ] && [ "$restore_sync_conflicts" = true ]; then
    printf 'Fehler: --restore-sync-conflicts ist zusammen mit --ignore-only wirkungslos.\n' >&2
    exit 2
fi

if [ "$mode" = ignore ] && [ "$dedupe_conflicts" = true ]; then
    printf 'Fehler: --dedupe-conflicts ist zusammen mit --ignore-only wirkungslos.\n' >&2
    exit 2
fi

if [ "$mode" = ignore ] && [ "$archive_conflicts" = true ]; then
    printf 'Fehler: --archive-conflicts ist zusammen mit --ignore-only wirkungslos.\n' >&2
    exit 2
fi

case " $aggressive_types " in
    *" all "*|*" sync-conflicts "*)
        archive_conflicts=true
        archive_without_age=true
        ;;
esac

install_ignore=true
clean_garbage=true
case $mode in
    ignore) clean_garbage=false ;;
    garbage) install_ignore=false ;;
esac

if [ "$install_ignore" = true ] && [ ! -f "$MASTER" ]; then
    printf 'Fehler: master.stignore fehlt neben dem Skript:\n  %s\n' "$MASTER" >&2
    exit 1
fi

detect_os() {
    if [ -n "$os_override" ]; then
        printf '%s\n' "$os_override"
        return
    fi

    os_name=$(uname -s 2>/dev/null || printf unknown)
    case $os_name in
        Darwin)
            printf '%s\n' macos
            ;;
        MINGW*|MSYS*|CYGWIN*)
            printf '%s\n' windows
            ;;
        Linux)
            if [ -n "${ANDROID_ROOT-}" ] || [ -n "${ANDROID_DATA-}" ]; then
                printf '%s\n' android
            elif command -v getprop >/dev/null 2>&1 &&
                 [ -n "$(getprop ro.build.version.release 2>/dev/null)" ]; then
                printf '%s\n' android
            else
                printf '%s\n' linux
            fi
            ;;
        *)
            printf '%s\n' unknown
            ;;
    esac
}

current_os=$(detect_os)

if [ "$current_os" = unknown ] && [ "$clean_garbage" = true ]; then
    printf 'WARNUNG: Betriebssystem nicht erkannt; Garbage wird nicht geloescht.\n' >&2
    printf '          Bei Bedarf --os windows|macos|linux|android verwenden.\n' >&2
fi

make_temp() {
    mktemp "${TMPDIR:-/tmp}/syncthing-maintenance.XXXXXX"
}

FOLDERS_FILE=$(make_temp) || exit 1
IGNORE_FILE=$(make_temp) || exit 1
DELETE_FILES=$(make_temp) || exit 1
DELETE_DIRS=$(make_temp) || exit 1
PROTECTED_FILE=$(make_temp) || exit 1
CONFLICT_ALL=$(make_temp) || exit 1
CONFLICT_DIRS=$(make_temp) || exit 1
RESTORE_CANDIDATES=$(make_temp) || exit 1
RESTORE_CONFLICTS=$(make_temp) || exit 1
CONFLICT_IDENTICAL=$(make_temp) || exit 1
CONFLICT_DIFFERENT=$(make_temp) || exit 1
CONFLICT_MISSING=$(make_temp) || exit 1
CONFLICT_UNCLEAR=$(make_temp) || exit 1
ARCHIVE_CONFLICTS=$(make_temp) || exit 1
ARCHIVE_COLLISIONS=$(make_temp) || exit 1
FILTERED_PROTECTED=$(make_temp) || exit 1
SCAN_STATUS=$(make_temp) || exit 1

is_syncthing_folder_name() {
    case $1 in
        *_[[:alnum:]][[:alnum:]][[:alnum:]][[:alnum:]][[:alnum:]]-[[:alnum:]][[:alnum:]][[:alnum:]][[:alnum:]][[:alnum:]]_)
            return 0
            ;;
        *_[[:alnum:]][[:alnum:]][[:alnum:]][[:alnum:]][[:alnum:]]-[[:alnum:]][[:alnum:]][[:alnum:]][[:alnum:]][[:alnum:]])
            printf 'WARNUNG: Altform ohne abschliessendes "_": %s\n' "$1" >&2
            return 0
            ;;
    esac
    return 1
}

discover_root() {
    discover_arg=$1
    if [ ! -d "$discover_arg" ]; then
        printf 'FEHLER: Elternordner existiert nicht: %s\n' "$discover_arg" >&2
        had_errors=1
        return
    fi

    discover_abs=$(CDPATH= cd "$discover_arg" 2>/dev/null && pwd -P) || {
        printf 'FEHLER: Elternordner ist nicht lesbar: %s\n' "$discover_arg" >&2
        had_errors=1
        return
    }

    discover_count=0
    for discover_folder in "$discover_abs"/*; do
        [ -d "$discover_folder" ] || continue
        discover_name=${discover_folder##*/}
        if is_syncthing_folder_name "$discover_name"; then
            printf '%s\n' "$discover_folder" >> "$FOLDERS_FILE"
            discover_count=$((discover_count + 1))
        fi
    done

    if [ "$discover_count" -eq 0 ]; then
        printf 'FEHLER: Keine Syncthing-Unterordner in %s gefunden.\n' "$discover_abs" >&2
        had_errors=1
    fi
}

if [ "$#" -eq 0 ]; then
    discover_root .
else
    for requested_root in "$@"; do
        discover_root "$requested_root"
    done
fi

if [ "$had_errors" -ne 0 ]; then
    exit 1
fi

LC_ALL=C sort -u -o "$FOLDERS_FILE" "$FOLDERS_FILE" || exit 1
found_folders=$(awk 'END { print NR + 0 }' "$FOLDERS_FILE")

is_aggressive_selected() {
    selected_key=$1
    case " $aggressive_types " in
        *" all "*|*" $selected_key "*) return 0 ;;
    esac
    return 1
}

should_delete_type() {
    rule_key=$1

    [ "$current_os" != unknown ] || return 1
    if is_aggressive_selected "$rule_key"; then
        return 0
    fi

    case $rule_key in
        ds-store|apple-double|spotlight|fseventsd|temporary-items|ls-override)
            [ "$current_os" != macos ]
            ;;
        thumbs-db|desktop-ini)
            [ "$current_os" != windows ]
            ;;
        directory)
            [ "$current_os" != linux ]
            ;;
        android-media-cache)
            [ "$current_os" != android ]
            ;;
        thumbnails)
            return 1
            ;;
        *)
            return 1
            ;;
    esac
}

# Ein einziger find-Lauf je Sync-Ordner ersetzt die frueheren separaten
# Vollscans pro Metadatentyp. Kurze Datensaetze entstehen fuer jedes
# tatsaechlich besuchte Objekt und ermoeglichen sichtbaren Fortschritt, ohne
# alle (moeglicherweise sehr langen) Pfade durch die Pipe zu schicken.
# Geschuetzte Verzeichnisse werden gemeldet, aber weder durchsucht noch
# geloescht. Dateinamen mit Zeilenumbruechen sind wie bisher nicht unterstuetzt.
scan_folder_once() {
    scan_root=$1
    scan_selected_types=$2
    : > "$SCAN_STATUS" || return 1

    printf '  Inhalt: ' >&2
    (
        find "$scan_root" -xdev \
            \( -type d \( \
                -name '.stfolder' -o -name '.stversions' -o \
                -name '.globalTrash' -o -name '.deleteRecord' -o \
                -name '.trash' -o -name '.Trash' -o -name '.Trash-*' -o \
                -name '.Trashes' -o -name '$RECYCLE.BIN' -o \
                -name 'System Volume Information' -o -name 'lost+found' -o \
                -path '*/Android/data' \
            \) -prune -exec printf 'P%s\n' {} + \) -o \
            \( -type f \( \
                -name '.DS_Store' -o -name '._*' -o -name '.LSOverride' -o \
                -name 'Thumbs.db' -o -name 'thumbs.db' -o -name 'THUMBS.DB' -o \
                -name 'ehthumbs.db' -o -name 'ehthumbs_vista.db' -o \
                -name 'Desktop.ini' -o -name 'desktop.ini' -o \
                -name 'DESKTOP.INI' -o -name '.directory' -o \
                -name '*.sync-conflict-*' -o -name '.trashed-*' -o \
                -name '~$*' -o -name '.*.swp' -o -name '.*.swo' -o \
                -name '*~' -o -name '.nfs*' -o -name '.fuse_hidden*' \
            \) -exec printf 'F%s\n' {} + \) -o \
            \( -type d \( \
                -name '._*' -o -name '.AppleDouble' -o \
                -name '.Spotlight-V100' -o -name '.fseventsd' -o \
                -name '.TemporaryItems' -o \
                -path '*/Android/media/*/cache' -o -name '.thumbnails' \
            \) -exec printf 'D%s\n' {} + \) -o \
            -exec printf 'S\n%.0s' {} +
        printf '%s\n' "$?" > "$SCAN_STATUS"
    ) | awk \
        -v selected=" $scan_selected_types " \
        -v delete_files="$DELETE_FILES" \
        -v delete_dirs="$DELETE_DIRS" \
        -v protected_file="$PROTECTED_FILE" '
        function selected_type(key) {
            return index(selected, " " key " ") > 0
        }
        function base_name(path, name) {
            name = path
            sub(/^.*\//, "", name)
            return name
        }
        function progress() {
            objects++
            if (objects == 1 || objects % 1000 == 0) {
                printf "." > "/dev/stderr"
                fflush("/dev/stderr")
                dots++
                if (dots % 60 == 0)
                    printf "\n          " > "/dev/stderr"
            }
        }
        {
            tag = substr($0, 1, 1)
            progress()
            if (tag == "S")
                next

            path = substr($0, 2)
            if (tag == "P") {
                print path >> protected_file
                next
            }

            name = base_name(path)
            if (tag == "F") {
                if (name == ".DS_Store" && selected_type("ds-store"))
                    print path >> delete_files
                else if (name ~ /^\._/ && selected_type("apple-double"))
                    print path >> delete_files
                else if (name == ".LSOverride" && selected_type("ls-override"))
                    print path >> delete_files
                else if ((name == "Thumbs.db" || name == "thumbs.db" ||
                          name == "THUMBS.DB" || name == "ehthumbs.db" ||
                          name == "ehthumbs_vista.db") && selected_type("thumbs-db"))
                    print path >> delete_files
                else if ((name == "Desktop.ini" || name == "desktop.ini" ||
                          name == "DESKTOP.INI") && selected_type("desktop-ini"))
                    print path >> delete_files
                else if (name == ".directory" && selected_type("directory"))
                    print path >> delete_files
                else if (index(name, ".sync-conflict-") || name ~ /^\.trashed-/ ||
                         name ~ /^~\$/ || name ~ /^\..*\.sw[op]$/ ||
                         name ~ /~$/ || name ~ /^\.nfs/ ||
                         name ~ /^\.fuse_hidden/)
                    print path >> protected_file
                next
            }

            if (tag == "D") {
                if ((name ~ /^\._/ || name == ".AppleDouble") &&
                    selected_type("apple-double"))
                    print path >> delete_dirs
                else if (name == ".Spotlight-V100" && selected_type("spotlight"))
                    print path >> delete_dirs
                else if (name == ".fseventsd" && selected_type("fseventsd"))
                    print path >> delete_dirs
                else if (name == ".TemporaryItems" && selected_type("temporary-items"))
                    print path >> delete_dirs
                else if (name == "cache" && path ~ /\/Android\/media\/[^\/]+\/cache$/ &&
                         selected_type("android-media-cache"))
                    print path >> delete_dirs
                else if (name == ".thumbnails" && selected_type("thumbnails"))
                    print path >> delete_dirs
            }
        }
        END {
            printf " fertig (%d Objekte)\n", objects > "/dev/stderr"
            fflush("/dev/stderr")
        }
    '
    scan_parser_status=$?
    scan_find_status=$(sed -n '1p' "$SCAN_STATUS" 2>/dev/null)
    [ "$scan_parser_status" -eq 0 ] && [ "$scan_find_status" = 0 ]
}

derive_original_path() {
    conflict_path=$1
    conflict_dir=${conflict_path%/*}
    conflict_name=${conflict_path##*/}

    # Aktuelles Format:
    # name.sync-conflict-YYYYMMDD-HHMMSS-DEVICE.ext
    # Aelteres Format ohne DEVICE wird ebenfalls streng erkannt.
    original_name=$(printf '%s\n' "$conflict_name" | LC_ALL=C sed -n \
        -e 's/^\(.*\)\.sync-conflict-[0-9]\{8\}-[0-9]\{6\}-[[:alnum:]]\{7\}\(\.[^/]*\)\{0,1\}$/\1\2/p' \
        -e 's/^\(.*\)\.sync-conflict-[0-9]\{8\}-[0-9]\{6\}\(\.[^/]*\)\{0,1\}$/\1\2/p')

    [ -n "$original_name" ] || return 1
    printf '%s/%s\n' "$conflict_dir" "$original_name"
}

conflict_date_from_name() {
    date_name=${1##*/}
    printf '%s\n' "$date_name" | LC_ALL=C sed -n \
        -e 's/^.*\.sync-conflict-\([0-9]\{8\}\)-[0-9]\{6\}-[[:alnum:]]\{7\}\(\.[^/]*\)\{0,1\}$/\1/p' \
        -e 's/^.*\.sync-conflict-\([0-9]\{8\}\)-[0-9]\{6\}\(\.[^/]*\)\{0,1\}$/\1/p'
}

conflict_timestamp_from_name() {
    timestamp_name=${1##*/}
    printf '%s\n' "$timestamp_name" | LC_ALL=C sed -n \
        -e 's/^.*\.sync-conflict-\([0-9]\{8\}\)-\([0-9]\{6\}\)-[[:alnum:]]\{7\}\(\.[^/]*\)\{0,1\}$/\1\2/p' \
        -e 's/^.*\.sync-conflict-\([0-9]\{8\}\)-\([0-9]\{6\}\)\(\.[^/]*\)\{0,1\}$/\1\2/p'
}

calculate_archive_cutoff() {
    if cutoff=$(date -d "$archive_days days ago" +%Y%m%d 2>/dev/null); then
        printf '%s\n' "$cutoff"
        return 0
    fi
    if cutoff=$(date -v-"${archive_days}"d +%Y%m%d 2>/dev/null); then
        printf '%s\n' "$cutoff"
        return 0
    fi
    return 1
}

archive_destination_for() {
    archive_source=$1
    while IFS= read -r archive_sync_root; do
        [ -n "$archive_sync_root" ] || continue
        case $archive_source in
            "$archive_sync_root"/*)
                archive_parent=${archive_sync_root%/*}
                archive_folder_name=${archive_sync_root##*/}
                case $archive_folder_name in
                    *_) archive_folder_name=${archive_folder_name%_} ;;
                esac
                archive_relative=${archive_source#"$archive_sync_root"/}
                printf '%s/%s_sync-conflicts/%s\n' \
                    "$archive_parent" "$archive_folder_name" "$archive_relative"
                return 0
                ;;
        esac
    done < "$FOLDERS_FILE"
    return 1
}

sync_root_for_path() {
    root_source=$1
    while IFS= read -r root_candidate; do
        [ -n "$root_candidate" ] || continue
        case $root_source in
            "$root_candidate"/*)
                printf '%s\n' "$root_candidate"
                return 0
                ;;
        esac
    done < "$FOLDERS_FILE"
    return 1
}

remove_empty_source_parents() {
    empty_source=$1
    empty_root=$(sync_root_for_path "$empty_source") || return 0
    empty_dir=${empty_source%/*}
    while [ "$empty_dir" != "$empty_root" ]; do
        if rmdir "$empty_dir" 2>/dev/null; then
            empty_dirs_removed=$((empty_dirs_removed + 1))
            if should_print_action "$empty_dirs_removed"; then
                printf 'Leer gewordener Ursprungsordner entfernt: %s\n' "$empty_dir"
            fi
            empty_dir=${empty_dir%/*}
        else
            break
        fi
    done
}

conflict_old_enough() {
    age_path=$1
    [ "$archive_without_age" = false ] || return 0
    age_date=$(conflict_date_from_name "$age_path")
    [ -n "$age_date" ] || return 1
    awk -v conflict="$age_date" -v cutoff="$archive_cutoff" \
        'BEGIN { exit !(conflict <= cutoff) }'
}

file_size() {
    size_path=$1
    if stat -f '%z' "$size_path" 2>/dev/null; then
        return 0
    fi
    if stat -c '%s' "$size_path" 2>/dev/null; then
        return 0
    fi
    LC_ALL=C wc -c < "$size_path" | tr -d '[:space:]'
}

filter_protected_paths() {
    remove_file=$1
    [ "$(count_lines "$remove_file")" -gt 0 ] || return 0
    awk 'NR==FNR { remove[$0]=1; next } !($0 in remove)' \
        "$remove_file" "$PROTECTED_FILE" > "$FILTERED_PROTECTED" || return 1
    mv -f "$FILTERED_PROTECTED" "$PROTECTED_FILE" || return 1
}

plan_conflict_restores() {
    : > "$RESTORE_CANDIDATES" || return 1
    : > "$RESTORE_CONFLICTS" || return 1

    while IFS= read -r conflict_path; do
        [ -n "$conflict_path" ] || continue
        if ! original_path=$(derive_original_path "$conflict_path"); then
            continue
        fi
        if ! conflict_timestamp=$(conflict_timestamp_from_name "$conflict_path"); then
            continue
        fi
        [ -n "$conflict_timestamp" ] || continue
        [ -f "$conflict_path" ] && [ ! -L "$conflict_path" ] || continue

        # Auch ein Verzeichnis oder ein defekter Symlink am Ziel gilt als
        # vorhanden und wird unter keinen Umstaenden ersetzt.
        if [ -e "$original_path" ] || [ -L "$original_path" ]; then
            continue
        fi

        original_length=$(printf '%s' "$original_path" | LC_ALL=C wc -c | tr -d '[:space:]')
        printf '%s:%s%s%s\n' "$original_length" "$original_path" \
            "$conflict_timestamp" "$conflict_path" >> "$RESTORE_CANDIDATES" || return 1
    done < "$CONFLICT_ALL"

    # Der Laengenpraefix erlaubt beliebige Zeichen ausser dem ohnehin nicht
    # unterstuetzten Zeilenumbruch in Pfaden. Pro Original gewinnt der neueste
    # Zeitstempel; bei identischem Zeitstempel entscheidet der Pfad stabil.
    LC_ALL=C awk '
        {
            separator = index($0, ":")
            if (!separator)
                next
            original_length = substr($0, 1, separator - 1) + 0
            rest = substr($0, separator + 1)
            original = substr(rest, 1, original_length)
            timestamp = substr(rest, original_length + 1, 14)
            conflict = substr(rest, original_length + 15)
            if (!(original in newest_timestamp) ||
                timestamp > newest_timestamp[original] ||
                (timestamp == newest_timestamp[original] &&
                 conflict > newest_conflict[original])) {
                newest_timestamp[original] = timestamp
                newest_conflict[original] = conflict
            }
        }
        END {
            for (original in newest_conflict)
                print newest_conflict[original]
        }
    ' "$RESTORE_CANDIDATES" > "$RESTORE_CONFLICTS" || return 1
    LC_ALL=C sort -u -o "$RESTORE_CONFLICTS" "$RESTORE_CONFLICTS" || return 1
    filter_protected_paths "$RESTORE_CONFLICTS"
}

analyze_conflicts() {
    conflict_total=$(count_lines "$CONFLICT_ALL")
    [ "$conflict_total" -gt 0 ] || return 0

    printf 'Analysiere %s Konfliktkopien byteweise; das kann dauern ...\n' \
        "$conflict_total" >&2
    conflict_done=0

    while IFS= read -r conflict_path; do
        [ -n "$conflict_path" ] || continue
        conflict_done=$((conflict_done + 1))

        if ! original_path=$(derive_original_path "$conflict_path"); then
            printf '%s\n' "$conflict_path" >> "$CONFLICT_UNCLEAR"
        elif [ ! -f "$conflict_path" ] || [ -L "$conflict_path" ]; then
            printf '%s\n' "$conflict_path" >> "$CONFLICT_UNCLEAR"
        elif [ ! -f "$original_path" ] || [ -L "$original_path" ]; then
            printf '%s\n' "$conflict_path" >> "$CONFLICT_MISSING"
        else
            conflict_size=$(file_size "$conflict_path" 2>/dev/null || printf unknown)
            original_size=$(file_size "$original_path" 2>/dev/null || printf unknown)
            if [ "$conflict_size" != unknown ] &&
               [ "$conflict_size" = "$original_size" ] &&
               cmp -s "$conflict_path" "$original_path"; then
                printf '%s\n' "$conflict_path" >> "$CONFLICT_IDENTICAL"
            else
                printf '%s\n' "$conflict_path" >> "$CONFLICT_DIFFERENT"
            fi
        fi

        if [ $((conflict_done % 250)) -eq 0 ]; then
            printf '  Konflikte geprueft: %s/%s\n' "$conflict_done" "$conflict_total" >&2
        fi
    done < "$CONFLICT_ALL"

    for conflict_list in "$CONFLICT_IDENTICAL" "$CONFLICT_DIFFERENT" \
                         "$CONFLICT_MISSING" "$CONFLICT_UNCLEAR"; do
        LC_ALL=C sort -u -o "$conflict_list" "$conflict_list" || return 1
    done

    if [ "$archive_conflicts" = true ]; then
        while IFS= read -r conflict_path; do
            [ -n "$conflict_path" ] || continue
            conflict_old_enough "$conflict_path" || continue
            if ! archive_target=$(archive_destination_for "$conflict_path"); then
                printf '%s\n' "$conflict_path" >> "$ARCHIVE_COLLISIONS"
            elif [ -e "$archive_target" ] || [ -L "$archive_target" ]; then
                printf '%s\n' "$conflict_path" >> "$ARCHIVE_COLLISIONS"
            else
                printf '%s\n' "$conflict_path" >> "$ARCHIVE_CONFLICTS"
            fi
        done < "$CONFLICT_DIFFERENT"
        LC_ALL=C sort -u -o "$ARCHIVE_CONFLICTS" "$ARCHIVE_CONFLICTS" || return 1
        LC_ALL=C sort -u -o "$ARCHIVE_COLLISIONS" "$ARCHIVE_COLLISIONS" || return 1
    fi

    if [ "$dedupe_conflicts" = true ]; then
        filter_protected_paths "$CONFLICT_IDENTICAL" || return 1
    fi
    if [ "$archive_conflicts" = true ]; then
        filter_protected_paths "$ARCHIVE_CONFLICTS" || return 1
    fi
}

type_catalog='ds-store apple-double spotlight fseventsd temporary-items ls-override thumbs-db desktop-ini directory android-media-cache thumbnails'

selected_type_catalog=
if [ "$clean_garbage" = true ]; then
    for catalog_key in $type_catalog; do
        if should_delete_type "$catalog_key"; then
            selected_type_catalog="$selected_type_catalog $catalog_key"
        fi
    done
fi

plan_folder_number=0
while IFS= read -r plan_folder; do
    [ -n "$plan_folder" ] || continue
    plan_folder_number=$((plan_folder_number + 1))
    printf 'Pruefe Sync-Ordner %s/%s: %s\n' \
        "$plan_folder_number" "$found_folders" "$plan_folder" >&2

    if [ "$install_ignore" = true ]; then
        if [ ! -f "$plan_folder/.stignore" ] ||
           ! cmp -s "$MASTER" "$plan_folder/.stignore"; then
            printf '%s\n' "$plan_folder" >> "$IGNORE_FILE"
        fi
    fi

    if [ "$clean_garbage" = true ]; then
        if ! scan_folder_once "$plan_folder" "$selected_type_catalog"; then
            printf 'FEHLER beim Durchsuchen von %s\n' "$plan_folder" >&2
            had_errors=1
        fi
    else
        printf '  .stignore geprueft; kein Inhaltsscan (--ignore-only).\n' >&2
    fi
done < "$FOLDERS_FILE"

if [ "$had_errors" -ne 0 ]; then
    exit 1
fi

for plan_list in "$IGNORE_FILE" "$DELETE_FILES" "$DELETE_DIRS" "$PROTECTED_FILE"; do
    LC_ALL=C sort -u -o "$plan_list" "$plan_list" || exit 1
done

count_lines() {
    awk 'END { print NR + 0 }' "$1"
}

# Die ungefilterte Konfliktliste bleibt auch dann erhalten, wenn eine spaetere
# Deduplizierungs- oder Archivplanung einzelne Pfade aus der Schutzliste nimmt.
awk 'index($0, ".sync-conflict-") { print }' \
    "$PROTECTED_FILE" > "$CONFLICT_ALL" || exit 1

if [ "$restore_sync_conflicts" = true ]; then
    if ! plan_conflict_restores; then
        printf 'FEHLER bei der Planung der Konflikt-Wiederherstellung.\n' >&2
        exit 1
    fi
fi

should_print_action() {
    action_number=$1
    [ "$show_all" = true ] || [ "$action_number" -le "$list_limit" ]
}

report_skip() {
    skip_reason=$1
    skip_path=$2
    actions_skipped=$((actions_skipped + 1))
    if should_print_action "$actions_skipped"; then
        printf 'UEBERSPRUNGEN (%s): %s\n' "$skip_reason" "$skip_path" >&2
    fi
}

print_action_remainder() {
    remainder_total=$1
    remainder_noun=$2
    remainder_action=$3
    if [ "$show_all" = false ] && [ "$remainder_total" -gt "$list_limit" ]; then
        remainder_count=$((remainder_total - list_limit))
        printf '... %s weitere %s %s (Einzelpfade ausgeblendet).\n' \
            "$remainder_count" "$remainder_noun" "$remainder_action"
    fi
}

archive_cutoff=
if [ "$archive_conflicts" = true ] && [ "$archive_without_age" = false ]; then
    if ! archive_cutoff=$(calculate_archive_cutoff); then
        printf 'FEHLER: Das Systemdatum kann fuer die Konfliktfrist nicht berechnet werden.\n' >&2
        exit 1
    fi
fi

if [ "$dedupe_conflicts" = true ] || [ "$archive_conflicts" = true ]; then
    if ! analyze_conflicts; then
        printf 'FEHLER bei der Analyse der Konfliktkopien.\n' >&2
        exit 1
    fi
fi

ignore_count=$(count_lines "$IGNORE_FILE")
delete_file_count=$(count_lines "$DELETE_FILES")
delete_dir_count=$(count_lines "$DELETE_DIRS")
protected_count=$(count_lines "$PROTECTED_FILE")
conflict_identical_count=$(count_lines "$CONFLICT_IDENTICAL")
conflict_different_count=$(count_lines "$CONFLICT_DIFFERENT")
conflict_missing_count=$(count_lines "$CONFLICT_MISSING")
conflict_unclear_count=$(count_lines "$CONFLICT_UNCLEAR")
archive_conflict_count=$(count_lines "$ARCHIVE_CONFLICTS")
archive_collision_count=$(count_lines "$ARCHIVE_COLLISIONS")
restore_candidate_count=$(count_lines "$RESTORE_CANDIDATES")
restore_conflict_count=$(count_lines "$RESTORE_CONFLICTS")
restore_alternative_count=$((restore_candidate_count - restore_conflict_count))
dedupe_change_count=0
if [ "$dedupe_conflicts" = true ]; then
    dedupe_change_count=$conflict_identical_count
fi
change_count=$((ignore_count + delete_file_count + delete_dir_count + dedupe_change_count + archive_conflict_count + restore_conflict_count))

print_list() {
    list_title=$1
    list_file=$2
    list_noun=${3-Eintraege}
    list_count=$(count_lines "$list_file")
    printf '%s (%s):\n' "$list_title" "$list_count"
    if [ "$list_count" -eq 0 ]; then
        printf '  -\n'
    elif [ "$status_mode" = true ]; then
        printf '  (kompakte Statusansicht; keine Einzelpfade)\n'
    else
        list_shown=0
        while IFS= read -r list_path; do
            [ -n "$list_path" ] || continue
            list_shown=$((list_shown + 1))
            if [ "$show_all" = false ] && [ "$list_shown" -gt "$list_limit" ]; then
                break
            fi
            printf '  %s\n' "$list_path"
        done < "$list_file"
        if [ "$show_all" = false ] && [ "$list_count" -gt "$list_limit" ]; then
            list_remaining=$((list_count - list_limit))
            printf '  ... %s weitere %s\n' "$list_remaining" "$list_noun"
        fi
    fi
    printf '\n'
}

print_conflict_folders() {
    : > "$CONFLICT_DIRS" || return 1
    while IFS= read -r conflict_path; do
        [ -n "$conflict_path" ] || continue
        printf '%s\n' "${conflict_path%/*}" >> "$CONFLICT_DIRS" || return 1
    done < "$CONFLICT_ALL"
    LC_ALL=C sort -u -o "$CONFLICT_DIRS" "$CONFLICT_DIRS" || return 1

    conflict_dir_count=$(count_lines "$CONFLICT_DIRS")
    printf 'Ordner mit Syncthing-Konfliktkopien (%s):\n' "$conflict_dir_count"
    if [ "$conflict_dir_count" -eq 0 ]; then
        printf '  -\n\n'
        return 0
    fi

    while IFS= read -r conflict_dir; do
        [ -n "$conflict_dir" ] || continue
        printf '\n===== ls -la: %s =====\n' "$conflict_dir"
        if ! ls -la "$conflict_dir"; then
            printf 'FEHLER: Ordner konnte nicht aufgelistet werden: %s\n' \
                "$conflict_dir" >&2
        fi
    done < "$CONFLICT_DIRS"
    printf '\n'
}

print_restore_plan() {
    printf 'Fehlende Originale aus Konfliktkopien wiederherzustellen (%s):\n' \
        "$restore_conflict_count"
    if [ "$restore_conflict_count" -eq 0 ]; then
        printf '  -\n'
    elif [ "$status_mode" = true ]; then
        printf '  (kompakte Statusansicht; keine Einzelpfade)\n'
    else
        restore_shown=0
        while IFS= read -r restore_source; do
            [ -n "$restore_source" ] || continue
            restore_shown=$((restore_shown + 1))
            if [ "$show_all" = false ] && [ "$restore_shown" -gt "$list_limit" ]; then
                break
            fi
            restore_target=$(derive_original_path "$restore_source") || continue
            printf '  %s\n    -> %s\n' "$restore_source" "$restore_target"
        done < "$RESTORE_CONFLICTS"
        if [ "$show_all" = false ] && [ "$restore_conflict_count" -gt "$list_limit" ]; then
            restore_remaining=$((restore_conflict_count - list_limit))
            printf '  ... %s weitere Wiederherstellungen\n' "$restore_remaining"
        fi
    fi
    if [ "$restore_alternative_count" -gt 0 ]; then
        printf '  Aeltere Konfliktkopien desselben Originals bleiben erhalten: %s\n' \
            "$restore_alternative_count"
    fi
    printf '\n'
}

print_protected_summary() {
    summary_file=$1
    summary_count=$(count_lines "$summary_file")
    printf 'Geschuetzt und nicht zu loeschen (%s):\n' "$summary_count"
    if [ "$summary_count" -eq 0 ]; then
        printf '  -\n\n'
        return
    fi

    awk '
        {
            path=$0
            count=split(path, parts, "/")
            base=parts[count]

            if (base == ".stfolder") {
                stfolder++
            } else if (base == ".stversions") {
                stversions++
            } else if (path ~ /\.sync-conflict-/) {
                conflicts++
            } else if (base == ".globalTrash" || base == ".deleteRecord" ||
                       base == ".trash" || base == ".Trash" ||
                       base ~ /^\.Trash-/ || base == ".Trashes" ||
                       base == "$RECYCLE.BIN" || base ~ /^\.trashed-/) {
                trash++
            } else if (base == "System Volume Information" ||
                       base == "lost+found" || path ~ /\/Android\/data$/) {
                system_data++
            } else if (base ~ /^~\$/ || base ~ /^\..*\.sw[op]$/ ||
                       base ~ /~$/ || base ~ /^\.nfs/ ||
                       base ~ /^\.fuse_hidden/) {
                recovery++
            } else {
                other++
            }
        }
        END {
            if (stfolder)    printf "  Syncthing .stfolder:            %d\n", stfolder
            if (stversions)  printf "  Syncthing .stversions:          %d\n", stversions
            if (conflicts)   printf "  Syncthing-Konfliktkopien:       %d\n", conflicts
            if (trash)       printf "  Papierkorb/Löschprotokolle:     %d\n", trash
            if (system_data) printf "  System-/Anwendungsdaten:        %d\n", system_data
            if (recovery)    printf "  Recovery-/Sperrdateien:         %d\n", recovery
            if (other)       printf "  Sonstige geschützte Objekte:    %d\n", other
        }
    ' "$summary_file"

    summary_conflicts=$(awk 'index($0, ".sync-conflict-") { n++ } END { print n + 0 }' "$summary_file")
    if [ "$summary_conflicts" -gt 0 ]; then
        if [ "$dedupe_conflicts" = false ]; then
            printf '  Hinweis: Byte-identische Konfliktkopien pruefen mit --dedupe-conflicts\n'
        fi
        if [ "$archive_conflicts" = false ]; then
            printf '  Hinweis: Alte abweichende Konflikte pruefen mit --archive-conflicts\n'
        fi
    fi

    if [ "$show_protected" = true ]; then
        printf '\n'
        print_list 'Geschuetzte Pfade im Detail' "$summary_file" 'Pfade'
    else
        printf '  Details bei Bedarf: --show-protected\n\n'
    fi
}

print_conflict_analysis() {
    analysis_total=$((conflict_identical_count + conflict_different_count + conflict_missing_count + conflict_unclear_count))
    conflict_different_protected=$((conflict_different_count - archive_conflict_count - archive_collision_count))
    printf 'Konfliktanalyse (%s):\n' "$analysis_total"
    if [ "$dedupe_conflicts" = true ]; then
        printf '  Byte-identisch, zum Loeschen geplant: %s\n' "$conflict_identical_count"
    else
        printf '  Byte-identisch, geschuetzt:            %s\n' "$conflict_identical_count"
    fi
    if [ "$archive_conflicts" = true ]; then
        printf '  Inhalt abweichend, zu archivieren:     %s\n' "$archive_conflict_count"
        if [ "$archive_without_age" = false ]; then
            printf '  Noch zu jung, geschuetzt:              %s\n' "$conflict_different_protected"
        fi
        printf '  Archivziel belegt, geschuetzt:         %s\n' "$archive_collision_count"
    else
        printf '  Inhalt abweichend, geschuetzt:         %s\n' "$conflict_different_count"
    fi
    if [ "$restore_sync_conflicts" = true ]; then
        printf '  Original fehlt, wiederherzustellen:    %s\n' "$restore_conflict_count"
        printf '  Weitere Fassungen, geschuetzt:         %s\n' "$restore_alternative_count"
    else
        printf '  Original fehlt, immer geschuetzt:      %s\n' "$conflict_missing_count"
    fi
    printf '  Name/Dateityp unklar, geschuetzt:      %s\n' "$conflict_unclear_count"
    printf '  Sicherheit: Syncthing vorher pausieren oder Stillstand abwarten.\n\n'
}

print_archive_plan() {
    printf 'Abweichende Konfliktkopien zu archivieren (%s):\n' "$archive_conflict_count"
    if [ "$archive_conflict_count" -eq 0 ]; then
        printf '  -\n\n'
        return
    fi
    if [ "$status_mode" = true ]; then
        printf '  (kompakte Statusansicht; keine Einzelpfade)\n\n'
        return
    fi
    archive_shown=0
    while IFS= read -r archive_source; do
        [ -n "$archive_source" ] || continue
        archive_shown=$((archive_shown + 1))
        if [ "$show_all" = false ] && [ "$archive_shown" -gt "$list_limit" ]; then
            break
        fi
        archive_target=$(archive_destination_for "$archive_source") || continue
        printf '  %s\n    -> %s\n' "$archive_source" "$archive_target"
    done < "$ARCHIVE_CONFLICTS"
    if [ "$show_all" = false ] && [ "$archive_conflict_count" -gt "$list_limit" ]; then
        archive_remaining=$((archive_conflict_count - list_limit))
        printf '  ... %s weitere Konfliktdateien\n' "$archive_remaining"
    fi
    printf '\n'
}

print_archive_collisions() {
    [ "$archive_collision_count" -gt 0 ] || return 0
    printf 'Nicht zu archivieren: Ziel bereits belegt (%s):\n' "$archive_collision_count"
    if [ "$status_mode" = true ]; then
        printf '  (kompakte Statusansicht; keine Einzelpfade)\n\n'
        return
    fi
    collision_shown=0
    while IFS= read -r archive_source; do
        [ -n "$archive_source" ] || continue
        collision_shown=$((collision_shown + 1))
        if [ "$show_all" = false ] && [ "$collision_shown" -gt "$list_limit" ]; then
            break
        fi
        archive_target=$(archive_destination_for "$archive_source") || continue
        printf '  %s\n    -> %s\n' "$archive_source" "$archive_target"
    done < "$ARCHIVE_COLLISIONS"
    if [ "$show_all" = false ] && [ "$archive_collision_count" -gt "$list_limit" ]; then
        collision_remaining=$((archive_collision_count - list_limit))
        printf '  ... %s weitere Konfliktdateien\n' "$collision_remaining"
    fi
    printf '\n'
}

printf '\n=== Syncthing-Wartungsplan ===\n'
printf 'System: %s\n' "$current_os"
printf 'Modus:  '
if [ "$status_mode" = true ]; then
    printf 'STATUS'
elif [ "$dry_run" = true ]; then
    printf 'VORSCHAU'
else
    printf 'AUSFUEHREN'
fi
if [ -n "$aggressive_types" ]; then
    printf ', aggressiv:%s' "$aggressive_types"
fi
if [ "$archive_conflicts" = true ]; then
    if [ "$archive_without_age" = true ]; then
        printf ', Konfliktarchiv ohne Altersfrist'
    else
        printf ', Konfliktarchiv ab %s Tagen (Stichtag %s)' "$archive_days" "$archive_cutoff"
    fi
fi
printf '\n\n'

print_list 'Erkannte Syncthing-Ordner' "$FOLDERS_FILE" 'Ordner'
if [ "$install_ignore" = true ]; then
    print_list '.stignore zu aktualisieren' "$IGNORE_FILE" 'Ordner'
fi
if [ "$clean_garbage" = true ]; then
    print_list 'Zu loeschende Dateien' "$DELETE_FILES" 'Dateien'
    print_list 'Zu loeschende Verzeichnisse' "$DELETE_DIRS" 'Verzeichnisse'
    if [ "$dedupe_conflicts" = true ] || [ "$archive_conflicts" = true ]; then
        print_conflict_analysis
    fi
    if [ "$dedupe_conflicts" = true ]; then
        print_list 'Byte-identische Konfliktkopien zu loeschen' "$CONFLICT_IDENTICAL" 'Dateien'
    fi
    if [ "$archive_conflicts" = true ]; then
        print_archive_plan
        print_archive_collisions
    fi
    if [ "$restore_sync_conflicts" = true ]; then
        print_restore_plan
    fi
    if [ "$show_conflict_folders" = true ]; then
        print_conflict_folders
    fi
    print_protected_summary "$PROTECTED_FILE"
fi

if [ "$status_mode" = true ]; then
    printf 'Statusabfrage beendet: Es wurde nichts veraendert.\n'
    exit 0
fi

if [ "$dry_run" = true ]; then
    printf 'Vorschau beendet: Es wurde nichts veraendert. Vollstaendige Listen: --show-all\n'
    exit 0
fi

if [ "$change_count" -eq 0 ]; then
    printf 'Keine Aenderungen erforderlich.\n'
    exit 0
fi

printf 'Geplante Aenderungen: %s\n' "$change_count"
cat <<'EOF'

!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!
ACHTUNG: Syncthing jetzt auf diesem Rechner STOPPEN oder PAUSIEREN.
Waehrend der Bereinigung darf Syncthing die betroffenen Ordner nicht
veraendern. Das Skript stoppt Syncthing nicht automatisch.
!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!

EOF
while :; do
    printf 'Zum Start bitte exakt "ja" eingeben (Abbruch mit Ctrl-C): '
    answer=
    if ! IFS= read -r answer; then
        printf '\nAbgebrochen: Eingabe wurde geschlossen.\n' >&2
        exit 1
    fi
    [ "$answer" = ja ] && break
    printf 'Die Eingabe war nicht exakt "ja". Bitte erneut versuchen.\n'
done
printf 'Bestaetigt. Wartung startet.\n\n'

if [ "$install_ignore" = true ]; then
    while IFS= read -r deploy_folder; do
        [ -n "$deploy_folder" ] || continue
        deploy_target=$deploy_folder/.stignore
        deploy_tmp=$deploy_folder/.stignore.tmp.$$
        if cp "$MASTER" "$deploy_tmp" && mv -f "$deploy_tmp" "$deploy_target"; then
            ignore_updated=$((ignore_updated + 1))
            if should_print_action "$ignore_updated"; then
                printf '.stignore aktualisiert: %s\n' "$deploy_target"
            fi
        else
            rm -f "$deploy_tmp"
            printf 'FEHLER: .stignore konnte nicht aktualisiert werden: %s\n' "$deploy_target" >&2
            had_errors=1
            execution_errors=$((execution_errors + 1))
        fi
    done < "$IGNORE_FILE"
fi

if [ "$clean_garbage" = true ]; then
    if [ "$restore_sync_conflicts" = true ]; then
        while IFS= read -r conflict_path; do
            [ -n "$conflict_path" ] || continue

            # Direkt vor dem Verschieben nochmals sicherstellen, dass Quelle
            # und Ziel noch genau den Bedingungen des Plans entsprechen.
            if ! original_path=$(derive_original_path "$conflict_path"); then
                report_skip 'Name nicht mehr eindeutig' "$conflict_path"
                continue
            fi
            if [ ! -f "$conflict_path" ] || [ -L "$conflict_path" ]; then
                report_skip 'Konfliktkopie fehlt oder Dateityp geaendert' "$conflict_path"
                continue
            fi
            if [ -e "$original_path" ] || [ -L "$original_path" ]; then
                report_skip 'Originalname inzwischen belegt' "$original_path"
                continue
            fi

            if mv -n "$conflict_path" "$original_path"; then
                if [ -e "$conflict_path" ] || [ -L "$conflict_path" ]; then
                    report_skip 'Originalname wurde zwischenzeitlich belegt' "$original_path"
                else
                    conflicts_restored=$((conflicts_restored + 1))
                    if should_print_action "$conflicts_restored"; then
                        printf 'Konfliktkopie als Original wiederhergestellt: %s\n  -> %s\n' \
                            "$conflict_path" "$original_path"
                    fi
                fi
            else
                printf 'FEHLER beim Wiederherstellen der Konfliktkopie: %s\n' \
                    "$conflict_path" >&2
                had_errors=1
                execution_errors=$((execution_errors + 1))
            fi
        done < "$RESTORE_CONFLICTS"
    fi

    if [ "$archive_conflicts" = true ]; then
        while IFS= read -r conflict_path; do
            [ -n "$conflict_path" ] || continue

            # Vor dem Verschieben alle Schutzbedingungen erneut pruefen.
            # Insbesondere wird ohne weiterhin vorhandenes Original niemals
            # archiviert: Die Konfliktkopie koennte die letzte Fassung sein.
            if ! original_path=$(derive_original_path "$conflict_path"); then
                report_skip 'Name nicht mehr eindeutig' "$conflict_path"
                continue
            fi
            if [ ! -f "$conflict_path" ] || [ -L "$conflict_path" ] ||
               [ ! -f "$original_path" ] || [ -L "$original_path" ]; then
                report_skip 'Original fehlt oder Dateityp geaendert' "$conflict_path"
                continue
            fi
            if ! conflict_old_enough "$conflict_path"; then
                report_skip 'Altersfrist nicht mehr erfuellt' "$conflict_path"
                continue
            fi

            conflict_size=$(file_size "$conflict_path" 2>/dev/null || printf unknown)
            original_size=$(file_size "$original_path" 2>/dev/null || printf unknown)
            if [ "$conflict_size" != unknown ] &&
               [ "$conflict_size" = "$original_size" ] &&
               cmp -s "$conflict_path" "$original_path"; then
                report_skip 'inzwischen byte-identisch; --dedupe-conflicts verwenden' \
                    "$conflict_path"
                continue
            fi

            if ! archive_target=$(archive_destination_for "$conflict_path"); then
                report_skip 'Syncthing-Ursprungsordner unklar' "$conflict_path"
                continue
            fi
            if [ -e "$archive_target" ] || [ -L "$archive_target" ]; then
                report_skip 'Archivziel bereits vorhanden' "$archive_target"
                continue
            fi
            archive_target_dir=${archive_target%/*}
            if ! mkdir -p "$archive_target_dir"; then
                printf 'FEHLER: Archiv-Unterordner konnte nicht erstellt werden: %s\n' \
                    "$archive_target_dir" >&2
                had_errors=1
                execution_errors=$((execution_errors + 1))
                continue
            fi

            if mv -n "$conflict_path" "$archive_target"; then
                if [ -e "$conflict_path" ] || [ -L "$conflict_path" ]; then
                    report_skip 'Archivziel wurde zwischenzeitlich belegt' "$archive_target"
                else
                    conflicts_archived=$((conflicts_archived + 1))
                    if should_print_action "$conflicts_archived"; then
                        printf 'Konfliktkopie archiviert: %s\n  -> %s\n' \
                            "$conflict_path" "$archive_target"
                    fi
                fi
            else
                printf 'FEHLER beim Archivieren der Konfliktkopie: %s\n' "$conflict_path" >&2
                had_errors=1
                execution_errors=$((execution_errors + 1))
            fi
        done < "$ARCHIVE_CONFLICTS"
    fi

    while IFS= read -r delete_path; do
        [ -n "$delete_path" ] || continue
        if rm -f "$delete_path"; then
            files_deleted=$((files_deleted + 1))
            if should_print_action "$files_deleted"; then
                printf 'Datei geloescht: %s\n' "$delete_path"
            fi
        else
            printf 'FEHLER beim Loeschen: %s\n' "$delete_path" >&2
            had_errors=1
            execution_errors=$((execution_errors + 1))
        fi
    done < "$DELETE_FILES"

    while IFS= read -r delete_path; do
        [ -n "$delete_path" ] || continue
        if rm -rf "$delete_path"; then
            dirs_deleted=$((dirs_deleted + 1))
            if should_print_action "$dirs_deleted"; then
                printf 'Verzeichnis geloescht: %s\n' "$delete_path"
            fi
        else
            printf 'FEHLER beim Loeschen: %s\n' "$delete_path" >&2
            had_errors=1
            execution_errors=$((execution_errors + 1))
        fi
    done < "$DELETE_DIRS"

    if [ "$dedupe_conflicts" = true ]; then
        while IFS= read -r conflict_path; do
            [ -n "$conflict_path" ] || continue

            # Direkt vor dem Loeschen nochmals vergleichen. Falls sich seit
            # der Planung etwas geaendert hat, bleibt die Konfliktkopie stehen.
            if ! original_path=$(derive_original_path "$conflict_path"); then
                report_skip 'Name nicht mehr eindeutig' "$conflict_path"
                continue
            fi
            if [ ! -f "$conflict_path" ] || [ -L "$conflict_path" ] ||
               [ ! -f "$original_path" ] || [ -L "$original_path" ]; then
                report_skip 'Original fehlt oder Dateityp geaendert' "$conflict_path"
                continue
            fi

            conflict_size=$(file_size "$conflict_path" 2>/dev/null || printf unknown)
            original_size=$(file_size "$original_path" 2>/dev/null || printf unknown)
            if [ "$conflict_size" = unknown ] ||
               [ "$conflict_size" != "$original_size" ] ||
               ! cmp -s "$conflict_path" "$original_path"; then
                report_skip 'Inhalt inzwischen abweichend' "$conflict_path"
                continue
            fi

            if rm -f "$conflict_path"; then
                conflicts_deleted=$((conflicts_deleted + 1))
                if should_print_action "$conflicts_deleted"; then
                    printf 'Byte-identische Konfliktkopie geloescht: %s\n' "$conflict_path"
                fi
            else
                printf 'FEHLER beim Loeschen der Konfliktkopie: %s\n' "$conflict_path" >&2
                had_errors=1
                execution_errors=$((execution_errors + 1))
            fi
        done < "$CONFLICT_IDENTICAL"
    fi

    # Nur Elternpfade von tatsaechlich geplanten Bereinigungsobjekten werden
    # betrachtet. rmdir entfernt dabei ausschliesslich wirklich leere Ordner
    # und stoppt immer vor dem Syncthing-Hauptordner.
    for cleanup_list in "$DELETE_FILES" "$DELETE_DIRS" "$ARCHIVE_CONFLICTS"; do
        while IFS= read -r cleanup_path; do
            [ -n "$cleanup_path" ] && remove_empty_source_parents "$cleanup_path"
        done < "$cleanup_list"
    done
    if [ "$dedupe_conflicts" = true ]; then
        while IFS= read -r cleanup_path; do
            [ -n "$cleanup_path" ] && remove_empty_source_parents "$cleanup_path"
        done < "$CONFLICT_IDENTICAL"
    fi
fi

print_action_remainder "$ignore_updated" '.stignore-Dateien' 'aktualisiert'
print_action_remainder "$files_deleted" 'Dateien' 'geloescht'
print_action_remainder "$dirs_deleted" 'Verzeichnisse' 'geloescht'
print_action_remainder "$conflicts_deleted" 'Konfliktdateien' 'geloescht'
print_action_remainder "$conflicts_archived" 'Konfliktdateien' 'archiviert'
print_action_remainder "$conflicts_restored" 'Konfliktdateien' 'wiederhergestellt'
print_action_remainder "$empty_dirs_removed" 'Ursprungsordner' 'entfernt'
print_action_remainder "$actions_skipped" 'Aktionen' 'uebersprungen'

printf '\n=== Ergebnis der Syncthing-Wartung ===\n'
printf 'Erkannte Syncthing-Ordner:              %s\n' "$found_folders"
printf '.stignore aktualisiert:                 %s\n' "$ignore_updated"
printf 'Garbage-Dateien geloescht:              %s\n' "$files_deleted"
printf 'Garbage-Verzeichnisse geloescht:        %s\n' "$dirs_deleted"
printf 'Byte-identische Konflikte geloescht:    %s\n' "$conflicts_deleted"
printf 'Abweichende Konflikte archiviert:       %s\n' "$conflicts_archived"
printf 'Fehlende Originale wiederhergestellt:   %s\n' "$conflicts_restored"
printf 'Leer gewordene Ursprungsordner entfernt: %s\n' "$empty_dirs_removed"
printf 'Wegen zwischenzeitlicher Aenderung uebersprungen: %s\n' "$actions_skipped"
printf 'Fehler:                                 %s\n' "$execution_errors"

printf 'Fertig.\n'
exit "$had_errors"
