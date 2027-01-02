# Pakke 9 – Balansering av første spillår

## Vinterforberedelser

| Vedskog | Normalt | Uvær |
| --- | ---: | ---: |
| Vår, sommer, høst | 8 ved/dag | 4 ved/dag |
| Vinter | 4 ved/dag | 2 ved/dag |

Ferdighetsbonus øker mengden per handling, men aldri dagskvoten.
Det går fremdeles fire spilletimer på én ved. Kontinuerlig fyring gjennom
28 vinterdager krever derfor opptil 168 ved. Vinterens vedskog gir
maksimalt 112 ved, og mindre i snøstorm. Bygg lagerkiste, legg opp ved
på gode dager og isoler huset. Anbefalt buffer i HUD er tre ved per
vinterdag, 84 ved ved standard sesonglengde. Dette er et planleggingsmål,
ikke en ubetinget minimumsmengde eller en garanti for å overleve.
Spilleren kan fyre mindre, handle ved eller finne andre strategier.

HUD viser «Mat etter svinn» i tillegg til opprinnelig totalreserve.
Enkeltvarene og valgt verktøy/avling vises bare i hurtiglinjen; de
dupliserte ressursfeltene er fjernet fra HUD. Spadehjelpen for drenering
ligger i verktøyets tooltip.
Anslaget beregnes fra de faktiske matpartiene i hurtiglinjen, kister og
jordkjeller, gitt dagens holdbarhet og 24 metthetspoeng per spilldag.
Mat med kortest gjenværende holdbarhet spises først i beregningen.
Kjølig jordkjeller kan gi større beregnet dekning enn kiste eller
hurtiglinje. Hvis maten allerede kan spises før den utløper, endres ikke
matdagene ved innlagring. HUD-ens tooltip viser anslått svinn eller at
svinn ikke forventes. Matlageret viser gjenværende holdbarhet for det
eldste partiet før og etter innlagring, og kun rader med lagret mat.
Menyen har en rullbar liste som tilpasser seg vindusstørrelsen.
Anslaget er fra nå, ikke en prognose for vinterstart;
det simulerer ikke enkeltmåltider, såkorn, nye ressurser eller flytting
av varer. Råvarer som ikke kan spises direkte, bakken og tørkestativet
er ikke med. Visningen oppdateres ved ressursendringer og hver spilltime.

«Mat ved vinterstart» beregner separat hvor mange matdager dagens
beholdning gir ved første minutt av vinteren, dersom maten ikke spises
eller flyttes før da. Beregningen inkluderer bare partier som fortsatt
er spiselige ved den datoen; senere svinn i vinteren er ikke med. F.eks.
gir ferske poteter med 20 dager til vinterstart null matdager ved
vinterstart i hurtiglinjen (14 dagers holdbarhet), men full mengde i
jordkjelleren (56 dager). Mat totalt og Mat etter svinn kan da begge
stå uendret. Under vinteren vises en strek fordi vinteren har startet.

Ingen endringer i sesonglengde, temperaturkurve, metthet, dyras grunnleggende
fôrbehov, handelspriser, ferdighetsnivåer eller vedovnens kapasitet.
Tidligere lagringer er kompatible uten ny versjon.

## Verifisering

Headless Godot 4.8, ni værfrø: 1, 2, 3, 4, 5, 42, 100, 999, 2026.
Helårstesten starter med en ny gård og bruker reelle handlinger:
kjøp av installasjoner, oppbygging av arbeidsbenk og kiste, vedlagring,
såing, jordbehandling, høsting, tørking, spising, fyring, søvn og
reparasjon/isolering. Hver dag belastes en time utendørs; testen
plasserer spilleren ved stasjonene (måler ikke manuell gåtid).

- Før endringen overlevde alle ni værforløp, med 34–35 ved ved vinterstart.
- Etter endringen overlevde alle ni med vedlager, 134–135 ved ved
  vinterstart, 168 ved lagt i ovnen og 104–112 ved sanket i vinterperioden.
- Sammenligning med frø 2026, uten kiste/vedlager, men ellers samme
  strategi (inkludert isolasjon): overlevde med 4 871 kalde spillminutter
  uten brensel i ovnen (ca. 3,4 spilldøgn samlet), 145 ved lagt i ovnen
  mot 168 i forberedt gjennomspilling. Ingen automatisk død uten kiste.
- De tre NPC-ene overlevde forberedte helårstester; Olav hadde behov for
  hjelp til mat ved sesongslutt. Regresjonstesten for økonomi verifiserer
  faktiske transaksjoner, priser, reserver, ukentlig eksport og lagring.
- Dyreholdstesten kjørte også ni separate vinterforløp med tre høner
  og to sauer: alle overlevde med riktig fôr, vann og isolasjon. Helse,
  produksjon, forbruk og ressurser ble kontrollert.
- Automatiske tester viser at en målrettet strategi er mulig. De
  dokumenterer ikke alle mulige værforløp eller vanskelighetsgraden ved
  manuell spilling. Spillerens energi kan fremdeles nå null ved leggetid;
  arbeidsrytme og den endelige energibalansen bør vurderes ved spilltest.
  Dyrehold/økonomi er også testet separat fra helårsstrategien.

Kjør eksempelvis:

```sh
godot --headless --path . tests/first_winter_test.tscn -- --seed=2026
godot --headless --path . tests/first_winter_test.tscn -- --seed=2026 --no-stockpile
godot --headless --path . tests/livestock_winter_test.tscn -- --seed=2026
godot --headless --path . tests/winter_planning_test.tscn
```

## Godot-versjon og Git

Prosjektet utvikles i Godot 4.7.2 på brukerens PC. Behold `.import`-filer
i Git: de inneholder UID og importinnstillinger. De 16 nyere vareikonene
hadde tre ekstra standardparametere fra Godot 4.8. Pakke 9 fjerner bare
disse, slik at de matcher eldre 4.7-importfiler. Ikke ignorer alle
`.import`-filer eller fjern UID-er. Automatiske 4.8-tester kan skrive
standardparametrene tilbake lokalt; disse er ikke en del av endringen.
Windows 4.7.2-verifisering gjenstår.

Lukk Godot før branchbytte, sjekk `git status --short`, og om editoren
har gjort lokale endringer, bruk en navngitt stash før branchbytte.
Ikke bruk `git stash pop` ukritisk på en annen branch. Undersøk
`git diff -- project.godot` hvis konfigurasjonsfilen fortsatt endres.
