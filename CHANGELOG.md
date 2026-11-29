# Changelog

## Phase 0 – Datenquellen-Spike (in Arbeit)

- `docs/data-sources.md`: erster Entwurf mit Abdeckung pro Liga, Feldern, Kosten und Rechtelage DBBL.
- TheSportsDB v1 getestet: BBL (4441), ProA (5132) und DBBL (5787) mit Saison 2026-2027 vorhanden, **ProB fehlt**.
- `tools/data-spike.sh`: Abrufskript für beide Anbieter, nutzt API-Keys aus Umgebungsvariablen.
- `Secrets.example.xcconfig` als Vorlage.

Offen: Tests mit echten Keys (API-Basketball, TheSportsDB Premium), danach endgültige Empfehlung pro Liga.
