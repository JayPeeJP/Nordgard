# Pakke 8 – Ferdigheter
Trykk **K** eller **Ferdigheter (K)** i HUD. Oversikten viser nivå,
erfaring mot neste nivå, hva som gir erfaring og aktive fordeler. Lukk med
K, E, Esc eller lukkeknappen. Åpning av bygge-/bygdeoversikt lukker
ferdighetsoversikten; den lukkes også på kartbytte, ved søvn og ved død.
Erfaring og nye nivåer vises kort over hurtiglinjen.

Spilleren starter med alle sju ferdigheter på nivå 1. Erfaring gis for
utført arbeid og resultat, ikke for tid brukt på å stå stille.

| Ferdighet | Erfaring | Bonus fra nivå 6 |
|---|---|---|
| Gårdsdrift | 2 per såing, 8 per brukbar høsting | +1 fra moden (ikke overmoden) avling med minst 80 % helse |
| Skogsarbeid | 8 per felt tre, 2 per ved sanket fra vedskogen | +1 ved per sankehandling, innenfor samme dagskvote |
| Sanking | 4 per vellykket bær-/høysanking | +1 vare |
| Fiske | 6 per vellykket fangst | +1 fisk |
| Jakt | 10 per vellykket fangst | +1 viltkjøtt |
| Dyrehold | 2 per dyr som har fått tilstrekkelig fôr, vann og ly og oppfyller produksjonskravene den dagen; 1 per reelt hentet produkt | Ingen ekstra produksjon |
| Håndverk | 6 per bygg, 3 per plankeoppskrift, 6 per verktøy/isolering av dyrebygg; husreparasjon/isolering inntil 6 basert på materialkostnad | Ingen ekstra produksjon |

Alle nivåer over 1 reduserer energikostnad for feltarbeidet med 2
prosentpoeng per nivå (maks 18 %). Sanking, fiske og jakt tar også
3 prosentpoeng kortere arbeidstid per nivå (maks 27 %, rundet opp til
hele spillminutter). Treets antall slag, plantealder, avlingsskade,
værbegrensninger, materialkostnader, nødvendige verktøy, kulde,
sult, dyrevelferd og dagskvoter er fortsatt gjeldende.

Erfaring gis ikke for mislykkede forsøk, oppsamling av varer fra bakken,
vanning, gjentatt bearbeiding, opprydding, riving eller flytting av fôr.
Daglig dyrestell avgjøres én gang per bygning per spilldag, også under
søvn, ut fra faktisk forbruk og dyrenes tilstand.

## Progresjon
Kumulativ XP for nivå 1–10: 0, 40, 100, 180, 280, 400, 550, 730, 940, 1180.
XP har tak på 1180 per ferdighet. Nivået beregnes fra XP; det lagres ikke
separat. Tallene er foreløpige balanseringsverdier, og justeres etter
spilling gjennom alle fire årstider.

Lagring v21 inkluderer sju heltallsverdier i `skills`. Gamle lagringer
v1–20 starter ferdighetene på nivå 1 uten å nullstille tidligere fremgang.
Ny gård nullstiller ferdighetene. Se [save-system.md](save-system.md).

Headless-test: `godot --headless --path . tests/player_skills_test.tscn`.
