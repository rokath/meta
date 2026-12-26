# Syncthing-Wartung

> **Zwei Orte, ein Grund:** Hier liegt das öffentliche Werkzeug, damit jedes
> Gerät es ohne Zugangsdaten holen kann, auch ein Handy in Termux. Die privaten
> Einstellungen der einzelnen Geräte (Ordner, Partner, IDs) liegen in
> `../../pri/setup/syncthing/` ([README](../../pri/setup/syncthing/README.md)).

## Kurzfassung

`syncthing-maintenance.sh` räumt auf einem Gerät alle Syncthing-Ordner auf, die
direkt in einem Elternordner liegen (z. B. `~/Syncthing/Fotos_abc12-def34_`):

1. **Ignorierliste verteilen:** kopiert `master.stignore` als `.stignore` in
   jeden dieser Ordner. Das ist nötig, weil Syncthing `.stignore` nicht selbst
   synchronisiert.
2. **Fremden Systemmüll löschen:** entfernt Dateien anderer Betriebssysteme,
   z. B. auf dem Mac `Thumbs.db` und `Desktop.ini`, unter Windows `.DS_Store`
   und `._*`. Die Dateien des eigenen Systems bleiben.
3. **Konfliktkopien (`*.sync-conflict-*`)** bleiben unangetastet, außer man
   verlangt es per Option: identische Duplikate löschen, alte abweichende
   archivieren oder ein fehlendes Original wiederherstellen.

Das Skript zeigt immer zuerst den Plan und ändert erst nach der Eingabe `ja`.
`--dry-run` und `--status` ändern nie etwas. Tabu sind immer `.stfolder`,
`.stversions`, Papierkörbe und `Android/data`.
Es läuft unter macOS, Linux, Windows (Git Bash) und Android (Termux).

**Empfohlenes Vorgehen:**

| Wann | Was |
|------|-----|
| Ignorierliste ändern | nur hier in `master.stignore`, dann committen und pushen |
| danach auf jedem Gerät | `git pull` in `meta`, dann das Skript (genügt: `--ignore-only`) |
| gelegentlich und nach neuen Ordnern | auf jedem Gerät `--dry-run`, dann echter Lauf |
| Syncthing-Einstellungen geändert | Gerät sichern, siehe `pri/setup/syncthing` |

## Schnellstart

```sh
cd ~/Syncthing                                                  # Elternordner der Syncthing-Ordner
sh ~/repos/meta/syncthing/syncthing-maintenance.sh --dry-run    # nur ansehen
sh ~/repos/meta/syncthing/syncthing-maintenance.sh              # ausführen (Syncthing vorher pausieren)
```

Vorher `git pull` im Repo `meta`, damit `master.stignore` aktuell ist.
Android: einmal in Termux `termux-setup-storage` und
`git clone https://github.com/rokath/meta.git`.

## Dateien

- `syncthing-maintenance.sh`: das Wartungsskript.
- `master.stignore`: die einzige Vorlage für alle `.stignore`-Dateien. Nur hier ändern.

Die Einstellungen der einzelnen Geräte (welche Ordner, welche Partner) sichert
ein eigenes Skript im privaten Setup-Repo. Dort liegen auch die alten Prüf- und
Migrationsskripte.

## Details

## Grundidee

Ignore und Delete sind getrennte Entscheidungen:

- **ignore**: Das Muster steht in `.stignore` und wird nicht synchronisiert.
- **delete**: Das Skript entfernt den Treffer im normalen Lauf.
- **aggressive Bereinigung**: Das Skript bereinigt den ausdrücklich mit
  `--aggressive TYP` gewählten Typ zusätzlich. Nur `sync-conflicts` wird dabei
  archiviert statt gelöscht.

Entscheidend ist das System, auf dem das Skript gerade läuft. Es wird nicht
geraten, wo eine Datei entstanden ist. Kommt eine zuvor unter Windows genutzte
externe Platte an einen Mac, löscht der Mac-Lauf beispielsweise `Desktop.ini`
und `Thumbs.db`. macOS-Metadaten bleiben im normalen Mac-Lauf erhalten.

Auf allen Geräten wird dieselbe `master.stignore` verteilt. Deshalb besitzt die
Matrix nur eine gemeinsame Spalte **ignore**.

## Löschmatrix

- `X`: Wird ignoriert beziehungsweise im normalen Lauf gelöscht.
- `a`: Wird nur mit dem passenden `--aggressive TYP` oder
  `--aggressive all` bereinigt. Bei `sync-conflicts` bedeutet das
  Archivieren, bei den Matrixeinträgen Löschen.
- Leeres Feld: Wird nicht ignoriert beziehungsweise nicht gelöscht.

| Dateityp oder Muster | ignore | Windows | macOS | Linux | Android | Aggressiver Typ / Begründung |
|---|:---:|:---:|:---:|:---:|:---:|---|
| `*.sync-conflict-*` | X | | | | | Identische Duplikate löschen oder alte abweichende Fassungen archivieren – jeweils nur per Option. |
| `.nomedia` | | | | | | Normal synchronisieren und niemals löschen. |
| `.cache` | | | | | | Weder ignorieren noch löschen. |
| `Android/data` | | | | | | Normal synchronisieren und niemals bereinigen. |
| `.DS_Store` | X | X | a | X | X | `ds-store` |
| `._*` | X | X | a | X | X | `apple-double` |
| `.AppleDouble` | X | X | a | X | X | `apple-double` |
| `.Spotlight-V100` | X | X | a | X | X | `spotlight` |
| `.fseventsd` | X | X | a | X | X | `fseventsd` |
| `.TemporaryItems` | X | X | a | X | X | `temporary-items` |
| `.LSOverride` | X | X | a | X | X | `ls-override` |
| `Thumbs.db`, alle Schreibweisen | X | a | X | X | X | `thumbs-db` |
| `ehthumbs.db` | X | a | X | X | X | `thumbs-db` |
| `ehthumbs_vista.db` | X | a | X | X | X | `thumbs-db` |
| `Desktop.ini`, alle Schreibweisen | X | a | X | X | X | `desktop-ini` |
| `.directory` | X | X | X | a | X | `directory` |
| `Android/media/*/cache` | X | X | X | X | a | `android-media-cache` |
| `.thumbnails` | X | a | a | a | a | `thumbnails`; nicht eindeutig zuzuordnen. |
| `.trashed-*` | X | | | | | Papierkorb-/Wiederherstellungsdatei. |
| `.globalTrash` | X | | | | | Android-/Hersteller-Papierkorb. |
| `.deleteRecord` | X | | | | | Android-/Hersteller-Löschprotokoll. |
| `.trash` oder `.Trash` | X | | | | | Papierkorb; niemals automatisch leeren. |
| `.Trash-*` | X | | | | | Benutzerbezogener Unix/Linux-Papierkorb. |
| `.Trashes` | X | | | | | macOS-Papierkorb auf externen Datenträgern. |
| `$RECYCLE.BIN` | X | | | | | Windows-Papierkorb. |
| `System Volume Information` | X | | | | | Windows-Systemdaten. |
| `lost+found` | X | | | | | Wiederhergestellte Dateisystemdaten. |
| `~$*` | X | | | | | Office-Sperr-/Besitzerdatei. |
| `.*.swp` | X | | | | | Vim-Recovery-Datei. |
| `.*.swo` | X | | | | | Weitere Vim-Recovery-Datei. |
| `*~` | X | | | | | Editor-Sicherungskopie. |
| `.nfs*` | X | | | | | Kann eine noch geöffnete NFS-Datei darstellen. |
| `.fuse_hidden*` | X | | | | | Kann eine noch geöffnete FUSE-Datei darstellen. |

### Ignorierte Konfliktkopien

`*.sync-conflict-*` wird ignoriert und ohne ausdrückliche Zusatzoption weder
gelöscht noch verschoben. Die Konfliktkopie bleibt damit lokal auf dem Gerät,
auf dem sie entstanden ist, und wird nicht auf andere Geräte übertragen.
Wegen `(?d)` darf Syncthing sie entfernen, wenn sie die remote ausgelöste
Löschung ihres übergeordneten Ordners verhindert.

### Byte-identische Konfliktkopien entfernen

Ohne Zusatzoption bleiben alle Konfliktkopien geschützt. Bei vorhandenen
Konflikten zeigt die Zusammenfassung einen Hinweis auf `--dedupe-conflicts`.

Die konservative Duplikatprüfung wird ausdrücklich aktiviert mit:

```sh
sh syncthing-maintenance.sh --dry-run --dedupe-conflicts /pfad/zum/elternordner
sh syncthing-maintenance.sh --dedupe-conflicts /pfad/zum/elternordner
```

Eine Konfliktkopie kommt nur in den Löschplan, wenn:

1. ihr Originalname streng aus dem Syncthing-Konfliktnamen ableitbar ist,
2. das Original exakt im selben Verzeichnis existiert,
3. beide Objekte reguläre Dateien und keine Symlinks sind,
4. beide Dateien dieselbe Größe haben und
5. `cmp` vollständige Byte-Identität bestätigt.

Abweichende Dateien sowie Konflikte mit fehlendem oder unklarem Original
bleiben geschützt. Direkt vor der Löschung werden Größe und Inhalt erneut
verglichen. Falls sich etwas geändert hat, wird die Datei übersprungen.

Die Analyse kann bei vielen großen Mediendateien längere Zeit dauern, da
identische Dateien vollständig gelesen werden. Syncthing sollte vorher
pausiert sein oder sicher keine Dateien mehr verändern.

### Fehlende Originale aus Konfliktkopien wiederherstellen

Eine Konfliktkopie kann auf ihren ursprünglichen Namen zurückbenannt werden,
wenn dieser Zielpfad fehlt:

```sh
sh syncthing-maintenance.sh --dry-run --restore-sync-conflicts /pfad/zum/elternordner
sh syncthing-maintenance.sh --restore-sync-conflicts /pfad/zum/elternordner
```

Das Skript ersetzt dabei niemals vorhandene Daten. Existiert der Originalpfad
als Datei, Verzeichnis oder Symlink, bleibt die Konfliktkopie unverändert. Gibt
es mehrere streng benannte Konfliktkopien für dasselbe fehlende Original, wird
nur die anhand von Datum und Uhrzeit im Syncthing-Namen neueste Fassung
wiederhergestellt. Alle älteren Fassungen bleiben unter ihren Konfliktnamen
erhalten. Bei identischen Zeitstempeln erfolgt die Auswahl deterministisch nach
dem vollständigen Pfad.

Unmittelbar vor dem Umbenennen werden Quelle und Ziel erneut geprüft. Ist der
Zielname inzwischen belegt, wird die geplante Aktion sicher übersprungen.
Syncthing sollte wie bei allen echten Konfliktänderungen vorher pausiert sein.

### Abweichende Konfliktkopien archivieren

Inhaltlich unterschiedliche Konfliktkopien können nach einer Sicherheitsfrist
in einen lokalen Archivordner verschoben werden:

```sh
sh syncthing-maintenance.sh --dry-run --archive-conflicts /pfad/zum/elternordner
sh syncthing-maintenance.sh --archive-conflicts /pfad/zum/elternordner
```

Ohne Zahlenwert beträgt die Frist 30 Kalendertage. Ein anderer Wert kann direkt
folgen; mit `=` bleibt der Aufruf auch bei einem rein numerischen Elternpfad
eindeutig:

```sh
sh syncthing-maintenance.sh --archive-conflicts 90 /pfad/zum/elternordner
sh syncthing-maintenance.sh --archive-conflicts=90 /pfad/zum/elternordner
```

Für eine vollständige konservative Konfliktwartung lassen sich beide Prüfungen
in einem Lauf kombinieren:

```sh
sh syncthing-maintenance.sh --dry-run --dedupe-conflicts --archive-conflicts /pfad/zum/elternordner
sh syncthing-maintenance.sh --dedupe-conflicts --archive-conflicts /pfad/zum/elternordner
```

Das Alter wird aus dem Datum im Syncthing-Konfliktnamen bestimmt, nicht aus dem
leicht veränderbaren Dateisystem-Zeitstempel. Das Skript archiviert nur, wenn
der Originalname streng ableitbar ist, das Original im gleichen Verzeichnis
weiterhin existiert und beide Inhalte voneinander abweichen.

Ohne `--restore-sync-conflicts` wird eine Konfliktkopie mit fehlendem Original
niemals verschoben oder gelöscht. Sie könnte die letzte erhaltene Fassung sein
und bleibt deshalb geschützt. Unklare Dateinamen und Symlinks bleiben ebenfalls
unangetastet.

Aus beispielsweise
`Buecher_abc12-def34_/Autor/Titel/buch.sync-conflict-…epub` wird:

```text
Buecher_abc12-def34_sync-conflicts/Autor/Titel/buch.sync-conflict-…epub
```

Der Archivordner liegt direkt neben dem Syncthing-Ordner und übernimmt dessen
relative Unterstruktur. Sein Name endet nicht im Muster eines erkannten
Syncthing-Ordners; das Wartungsskript bearbeitet ihn daher nicht. Das Archiv
ist nicht automatisch synchronisiert und sollte bei Bedarf separat gesichert
werden.

Vorhandene Archivdateien werden nie überschrieben. Ist das berechnete Ziel
bereits belegt, bleibt die Quellkopie geschützt und der Wartungsplan meldet den
Fall. Direkt vor dem Verschieben werden Original, Inhalt, Alter und Ziel erneut
geprüft.

Ohne Altersfrist werden geeignete abweichende Konflikte mit
`--aggressive sync-conflicts` archiviert. `--aggressive all` schließt diese
Archivierung ebenfalls ein; Konflikte werden dabei weiterhin nicht gelöscht.

Nach allen Bereinigungen versucht das Skript mit `rmdir`, nur die Elternordner
der tatsächlich gelöschten oder verschobenen Objekte zu entfernen. `rmdir`
funktioniert ausschließlich bei vollkommen leeren Verzeichnissen. Die Prüfung
läuft von innen nach außen und stoppt stets vor dem Syncthing-Hauptordner.

## Normaler Ablauf

Im Terminal in den Elternordner mit den direkt benachbarten Syncthing-Ordnern
wechseln:

```sh
cd ~/Syncthing
```

Zuerst empfiehlt sich die Vorschau (Pfad zum Repo `meta` anpassen):

```sh
sh ~/repos/meta/syncthing/syncthing-maintenance.sh --dry-run
```

Danach der echte Lauf:

```sh
sh ~/repos/meta/syncthing/syncthing-maintenance.sh
```

Das Skript zeigt vor Änderungen:

1. das erkannte Betriebssystem,
2. alle erkannten Syncthing-Ordner,
3. zu aktualisierende `.stignore`-Dateien,
4. zu löschende Dateien und Verzeichnisse,
5. zu archivierende Konfliktkopien mit Quell- und Zielpfad sowie
6. gefundene, aber geschützte Objekte als Zusammenfassung nach Kategorien.

Schon während der Planung wird jeder Sync-Ordner einzeln angezeigt. Der
Inhalt wird nur einmal vollständig durchlaufen; ein Aktivitätspunkt erscheint
beim ersten und danach bei jeweils 1000 tatsächlich besuchten Objekten. Die
abschließende Objektzahl pro Ordner macht auch bei sehr großen Datenbeständen
sichtbar, dass der Scan arbeitet und wann er fertig ist. Geschützte
Verzeichnisse werden dabei wie bisher nicht betreten.

Damit die Ausgabe auch bei vielen Tausend Treffern lesbar bleibt, zeigt jede
Pfadliste standardmäßig höchstens 20 Beispiele. Danach folgt beispielsweise
`… 347 weitere Dateien`. Die Zähler beziehen sich trotzdem stets auf den
vollständigen Plan. Alle Einzelpfade zeigt ausdrücklich:

```sh
sh syncthing-maintenance.sh --dry-run --show-all /pfad/zum/elternordner
```

Bei geschützten Objekten erscheint standardmäßig nur eine Übersicht nach
Kategorien, beispielsweise:

```text
Geschützt und nicht zu löschen (9197):
  Syncthing .stfolder:            2
  Syncthing-Konfliktkopien:       9195
  Details bei Bedarf: --show-protected
```

Bei Bedarf werden bis zu 20 geschützte Beispielpfade ergänzt. Für wirklich alle
geschützten Pfade müssen beide Schalter kombiniert werden:

```sh
sh syncthing-maintenance.sh --dry-run --show-protected /pfad/zum/elternordner
sh syncthing-maintenance.sh --dry-run --show-protected --show-all /pfad/zum/elternordner
```

Um stattdessen jeden Ordner, der mindestens eine Syncthing-Konfliktkopie
enthaelt, genau einmal vollstaendig mit `ls -la` anzuzeigen:

```sh
sh syncthing-maintenance.sh --dry-run --show-conflict-folders /pfad/zum/elternordner
```

Diese Ordnerausgabe wird nicht auf 20 Eintraege begrenzt. Sie listet sowohl
normale als auch versteckte Eintraege des jeweiligen Ordners, aber keine
Unterordner rekursiv.

Für eine schnelle rein lesende Bestandsaufnahme gibt es die kompakte
Statusansicht. Sie zeigt Zähler und Kategorien, aber keine Einzelpfade und
verändert nichts:

```sh
sh syncthing-maintenance.sh --status /pfad/zum/elternordner
```

Vor der Bestätigungsfrage für jede geplante Bereinigung erscheint ein deutlich
umrahmter Hinweis, die lokale Syncthing-Instanz zu stoppen oder zu pausieren.
Erst danach startet die exakte Eingabe `ja` den Plan. Nach jeder anderen
Eingabe wird die Frage erneut gestellt; der Lauf kann an dieser Stelle mit
`Ctrl-C` abgebrochen werden. Nur ein geschlossenes Eingabegerät (`EOF`) führt
zusätzlich zu einem Fehlerabbruch, weil dann keine weitere Antwort gelesen
werden kann. Das Skript stoppt Syncthing nicht automatisch, weil es je nach
Gerät als Desktop-App, Systemdienst, Container oder Termux-Prozess betrieben
werden kann. Ein universell zuverlässiges Stoppen und späteres Wiederanlaufen
ist daher nicht möglich. Der Hinweis erscheint deshalb vorsichtshalber vor
jeder `ja`-Abfrage, auch bei `--ignore-only`.

Nach einem echten Lauf folgt immer eine Ergebniszusammenfassung mit den Zahlen
der aktualisierten Ignore-Dateien, gelöschten Dateien und Verzeichnisse,
gelöschten oder archivierten Konflikte, entfernten Leerordner, übersprungenen
Aktionen und Fehler. Auch die laufenden Erfolgsmeldungen sind auf 20 Beispiele
je Kategorie begrenzt und nennen anschließend die Anzahl der weiteren
Aktionen. Sind keine Änderungen notwendig, endet das Skript ohne Rückfrage.

Die vollständige integrierte Hilfe zeigt alle Optionen und Beispiele:

```sh
sh syncthing-maintenance.sh --help
```

## Aggressive Bereinigung

`--aggressive` hat immer einen Pflichtparameter:

```sh
sh syncthing-maintenance.sh --aggressive all
sh syncthing-maintenance.sh --aggressive desktop-ini
sh syncthing-maintenance.sh --aggressive ds-store
```

Mehrere Typen können wiederholt angegeben werden:

```sh
sh syncthing-maintenance.sh \
  --aggressive ds-store \
  --aggressive thumbnails
```

Die aktuelle Liste muss man sich nicht merken:

```sh
sh syncthing-maintenance.sh --aggressive list
```

| Typ | Erfasste Dateien oder Verzeichnisse |
|---|---|
| `all` | Alle nachfolgenden aggressiven Typen. |
| `ds-store` | `.DS_Store` |
| `apple-double` | `._*` und `.AppleDouble` |
| `spotlight` | `.Spotlight-V100` |
| `fseventsd` | `.fseventsd` |
| `temporary-items` | `.TemporaryItems` |
| `ls-override` | `.LSOverride` |
| `thumbs-db` | `Thumbs.db`, `ehthumbs.db`, `ehthumbs_vista.db` |
| `desktop-ini` | `Desktop.ini` |
| `directory` | `.directory` |
| `android-media-cache` | `Android/media/*/cache` |
| `thumbnails` | `.thumbnails` |
| `sync-conflicts` | Alle geeigneten abweichenden Konfliktkopien sofort archivieren; nicht löschen. |

`--aggressive all` bedeutet „Tabula Rasa für regenerierbare Metadaten und
Caches“. Zusätzlich archiviert er geeignete abweichende Konfliktkopien ohne
Altersfrist, löscht sie aber nicht. Auch dieser Modus löscht keine Papierkörbe,
Recovery-Dateien, Sperrdateien oder System-/Anwendungsdaten. `.cache`,
`.nomedia`, `Android/data` sowie Konfliktkopien ohne Original bleiben
unberührt.

## Weitere Optionen

Kompakter, garantiert schreibgeschützter Status ohne Einzelpfade:

```sh
sh syncthing-maintenance.sh --status /pfad/zum/elternordner
```

In einer Vorschau sämtliche statt höchstens 20 Beispielpfade anzeigen:

```sh
sh syncthing-maintenance.sh --dry-run --show-all /pfad/zum/elternordner
```

Mehrere Elternordner:

```sh
sh syncthing-maintenance.sh /pfad/eins /pfad/zwei /pfad/drei
```

Nur Ignore-Dateien verteilen:

```sh
sh syncthing-maintenance.sh --ignore-only /pfad/zum/elternordner
```

Nur Garbage entfernen, optional mit aggressiven Typen:

```sh
sh syncthing-maintenance.sh --garbage-only /pfad/zum/elternordner
sh syncthing-maintenance.sh \
  --garbage-only \
  --aggressive desktop-ini \
  /pfad/zum/elternordner
```

Byte-identische Syncthing-Konfliktkopien prüfen beziehungsweise löschen:

```sh
sh syncthing-maintenance.sh --dry-run --dedupe-conflicts /pfad/zum/elternordner
sh syncthing-maintenance.sh --dedupe-conflicts /pfad/zum/elternordner
```

Alte abweichende Syncthing-Konfliktkopien archivieren, standardmäßig ab
30 Tagen oder mit eigener Frist:

```sh
sh syncthing-maintenance.sh --dry-run --archive-conflicts /pfad/zum/elternordner
sh syncthing-maintenance.sh --archive-conflicts 90 /pfad/zum/elternordner
```

Je fehlendem Original die neueste Konfliktkopie auf den freien Originalnamen
zurückbenennen:

```sh
sh syncthing-maintenance.sh --dry-run --restore-sync-conflicts /pfad/zum/elternordner
sh syncthing-maintenance.sh --restore-sync-conflicts /pfad/zum/elternordner
```

Geschützte Beispielpfade beziehungsweise alle geschützten Pfade zusätzlich
anzeigen:

```sh
sh syncthing-maintenance.sh --dry-run --show-protected /pfad/zum/elternordner
sh syncthing-maintenance.sh --dry-run --show-protected --show-all /pfad/zum/elternordner
```

Alle Ordner mit mindestens einer Konfliktkopie jeweils per `ls -la` anzeigen:

```sh
sh syncthing-maintenance.sh --dry-run --show-conflict-folders /pfad/zum/elternordner
```

Systemerkennung für WSL, Tests oder ungewöhnliche Shells überschreiben:

```sh
sh syncthing-maintenance.sh --os windows
sh syncthing-maintenance.sh --os macos
sh syncthing-maintenance.sh --os linux
sh syncthing-maintenance.sh --os android
```

Bei einem unbekannten System wird nichts gelöscht. `.stignore` kann trotzdem
verteilt werden.

## Plattformen und Ordnererkennung

- macOS und Linux: Terminal mit `sh` verwenden.
- Windows: Git Bash verwenden.
- Android: Termux verwenden, einmal `termux-setup-storage` ausführen und das
  Skript mit `sh` starten.

Bearbeitet werden nur direkte Unterordner mit einem Namen wie
`Fotos_abc12-def34_`. Die vorhandene Altform ohne letzten Unterstrich wird
ebenfalls erkannt und gemeldet. Andere Ordner werden nicht angerührt.

Leerzeichen in Pfaden sind unterstützt. Zeilenumbrüche innerhalb eines Datei-
oder Verzeichnisnamens werden nicht unterstützt. Das Skript folgt keinen
symbolischen Links und überschreitet keine Dateisystemgrenzen.

## Unantastbare Daten

| Name | Behandlung |
|---|---|
| `.stignore` | Wird nur aus `master.stignore` aktualisiert. |
| `.stfolder` | Syncthing-Ordnerkennzeichen; niemals löschen oder durchsuchen. |
| `.stversions` | Syncthing-Dateiversionen; niemals löschen oder durchsuchen. |
| `.syncthing.*.tmp` | Wird ausschließlich von Syncthing verwaltet. |

Auch Papierkorb-, Recovery-, Sperr-, System- und Anwendungsdaten werden nicht
durchsucht oder gelöscht. So wird beispielsweise keine `.DS_Store` innerhalb
eines Papierkorbs oder einer `.stversions` entfernt.

## Warum `(?d)` wichtig ist

Eine ignorierte lokale Datei kann verhindern, dass Syncthing einen auf einem
anderen Gerät gelöschten Ordner lokal entfernt. Alle Regeln in
`master.stignore` beginnen deshalb mit `(?d)`. Syncthing darf den ignorierten
Rest dann ohne Rückfrage mit entfernen.

`.stignore` selbst wird nicht synchronisiert. Das Wartungsskript muss daher auf
jedem Gerät für dessen lokale Elternordner gestartet werden. Die per Git
(`git pull` im Repo `meta`) verteilte `master.stignore` bleibt die einzige Vorlage.

Das Skript verlangt vorsichtshalber vor jedem tatsächlichen Änderungslauf, die
lokale Syncthing-Instanz zu stoppen oder zu pausieren. Besonders wichtig ist
das bei `--dedupe-conflicts` und `--archive-conflicts`. Status und Vorschau
verändern nichts und benötigen deshalb keinen Stopp.

## Quellen

- [Syncthing: Ignore-Muster und `(?d)`](https://docs.syncthing.net/users/ignoring.html)
- [Syncthing: Konfliktkopien](https://docs.syncthing.net/users/syncing)
- [Android: Bedeutung von `.nomedia`](https://developer.android.com/reference/android/provider/MediaStore.html#MEDIA_IGNORE_FILENAME)
- [Microsoft: Bedeutung von `Desktop.ini`](https://learn.microsoft.com/windows/win32/shell/how-to-customize-folders-with-desktop-ini)
- [Microsoft: Office-Besitzerdateien `~$*`](https://support.microsoft.com/en-gb/topic/-the-document-is-locked-for-editing-by-another-user-error-message-when-you-try-to-open-a-document-in-word-10b92aeb-2e23-25e0-9110-370af6edb638)
- [Vim: Swap-Dateien und Wiederherstellung](https://vimhelp.org/recover.txt.html)
