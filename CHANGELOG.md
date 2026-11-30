# Changelog

## Phase 0 – Datenquellen-Spike (in Arbeit)

- `docs/data-sources.md`: erster Entwurf mit Abdeckung pro Liga, Feldern, Kosten und Rechtelage DBBL.
- TheSportsDB v1 getestet: BBL (4441), ProA (5132) und DBBL (5787) mit Saison 2026-2027 vorhanden, **ProB fehlt**.
- `tools/data-spike.sh`: Abrufskript für beide Anbieter, nutzt API-Keys aus Umgebungsvariablen.
- `Secrets.example.xcconfig` als Vorlage.

- API-Basketball mit Free-Key getestet: Liga-IDs 40 (BBL), 41 (DBBL), 42 (ProA), 43 (ProB) bestätigt; Viertelergebnisse vorhanden.
- **Empfehlung:** API-Basketball (Pro-Tarif) für BBL, ProA und DBBL; ProB vorerst „nur Termine“, weil dort keine Saison 2026-2027 angelegt ist. TheSportsDB als Ersatzquelle.

Offen:
- Upgrade auf API-Basketball Pro, dann Live-Aktualisierung an einem echten Spieltag messen und Vollständigkeit 2026-2027 prüfen.
- ProB nach dem Upgrade erneut prüfen.
- Offizielle Quelle für den ProB-Spielplan (Fallback) klären.
