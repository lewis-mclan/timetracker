# TimeTracker

Kleiner Zeiterfasser für macOS: ein schwebendes Mini-Fenster plus Anzeige in der Menüleiste, ohne Dock-Icon.

## Funktionen

- Zeiten je Kunde und Task erfassen, mit Pausen
- Tasks als „Strategisch“ oder „Operativ“ einordnen
- Übersicht über die erfassten Zeiten
- CSV-Export pro Tag oder Monat
- Zu einem runden Button minimierbar

## Voraussetzungen

- Mac mit Apple Silicon (M1 oder neuer)
- macOS 13 oder neuer

## Installation

1. `TimeTracker.dmg` (oder `TimeTracker.zip`) von der [Release-Seite](https://github.com/lewis-mclan/timetracker/releases/latest) laden.
2. `TimeTracker.app` in den Ordner „Programme“ ziehen.
3. App öffnen.

### Warnung beim ersten Start

Die App ist nicht von Apple notarisiert, deshalb blockiert macOS den ersten Start.

- **macOS 15 oder neuer:** App einmal öffnen und die Meldung schließen. Dann unter *Systemeinstellungen → Datenschutz & Sicherheit* bei TimeTracker auf **Dennoch öffnen** klicken.
- **macOS 13 und 14:** Rechtsklick auf die App → **Öffnen** → im Dialog bestätigen.

## Daten

Alle Zeiten bleiben lokal unter `~/Library/Application Support/TimeTracker/data.json`.

## Selbst bauen

Benötigt die Swift-Toolchain (Xcode oder Command Line Tools).

```bash
./build_app.sh
```
