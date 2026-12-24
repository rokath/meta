# meta

Private, rechner- und repo-übergreifende Infos und Setups.

| Ordner      | Inhalt                                                  |
|-------------|---------------------------------------------------------|
| `ai/`       | KI-Setups (Claude, Prompts, Skills, Agenten)            |
| `repos/`    | Übersicht und Notizen zu den einzelnen Repos            |
| `machines/` | Rechnerspezifische Einstellungen und Unterschiede       |
| `scripts/`  | Hilfsskripte, z. B. `sync-repos.sh`                     |

**Keine API-Keys oder Tokens ablegen.** Dateien nach dem Muster `*.local.*` und `.env` werden ignoriert.

## Repos synchronisieren

```sh
scripts/sync-repos.sh            # Standard: Ordner über diesem Repo, z. B. ~/repos
scripts/sync-repos.sh ~/anderer/ordner
```

Das Skript holt für jedes Repo den Stand vom Remote und zieht nur per Fast-Forward nach, wenn keine lokalen Änderungen und keine eigenen Commits vorliegen. Alles andere wird nur gemeldet.
