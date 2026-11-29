# Defence – stresstest (arbeidstittel)

All tekst i spillet er på engelsk. Kommentarene i koden er på norsk.

## Hva dette er
Før vi bygger selve spillet, tester vi om Godot klarer **tusenvis av enheter som slåss samtidig**.
Blå firkanter er forsvarere (lyseblå = bueskyttere), røde er angripere, gule prikker er piler.
Grå streker er murer med tre åpninger, gule firkanter er tårn, og det brune feltet til venstre er borgen.

## Starte testen
1. I Godot: **Import** → `C:\Dev\defence\project.godot`
2. Trykk **F5**. Testen starter med en gang.

## Hva testen gjør
- Starter med 2000 enheter og legger til 1000 hvert ca. 7. sekund, så lenge spillet holder minst 57 bilder i sekundet.
- Når det blir for tregt, stopper den og viser en linje som starter med **RESULT**.
- Send meg RESULT-linjen og listen under den (eller et skjermbilde). Det er alt jeg trenger.

## Taster
- **Opp / Ned:** 1000 flere / færre enheter
- **R:** mål på nytt fra start
- **Space:** pause
- **Esc:** avslutt
