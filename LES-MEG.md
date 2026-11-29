# Defence (arbeidstittel) – les meg

All tekst i spillet er på engelsk. Kommentarene i koden er på norsk.

## Starte spillet
1. I Godot: **Import** → `C:\Dev\defence\project.godot` (første gang).
2. Trykk **F5**. Hovedmenyen kommer opp.
3. Velg lengde (Short 6 / Normal 10 / Long 14 netter) og trykk **Start battle**.
   **Stress test** i menyen er den gamle ytelsestesten (Esc tar deg tilbake til menyen).

## Milepæl 1: første spillbare slag (kartet Thornwick Ford)
Borgen står til venstre. Horden (kalde ruter: lilla **Husks** = trege, blå **Runners** = raske) kommer fra øst
gjennom åpningene i to fjellrygger. Flere innganger åpner seg utover nettene.
Dine soldater er varme firkanter: oransje **Levy spears** (nærkamp), gule **Archers** (skyter over murer).

Hver runde har tre faser:
- **Forbered:** bygg, rekrutter og flytt regimenter. Ingen tidspress. Trykk **Start night** (eller Enter).
- **Natt:** horden kommer. Flytt regimentene dit det trengs, åpne/lukk porter. Du kan pause når som helst og gi ordre mens spillet står.
- **Daggry:** sølv og tømmer, og regimentene fylles opp igjen. Et regiment som mistet alle soldatene er borte for godt.
Du taper hvis borgen faller. Du vinner hvis du overlever siste natt.

### Bygge (bare i forberedelsen)
- **Q** Palisade (5 tømmer per rute): hold venstre knapp og dra for å lage en rett mur.
- **E** Port (20): dine soldater går alltid gjennom. Klikk på en port for å åpne den – da slipper horden også gjennom.
- **T** Bueskyttertårn (60): skyter av seg selv. Ringen viser rekkevidden.
- **X** Riv: gir halve prisen tilbake.
- Høyreklikk eller Esc avbryter verktøyet. Rødt felt = kan ikke bygge der (for nær der horden kommer inn).
Horden går rundt murene hvis den finner en åpning, og slår seg gjennom hvis veien rundt er for lang.

### Regimenter
- Klikk på et regiment (eller flagget) for å velge det. Dra en boks for å velge flere. Shift + klikk legger til.
- **Høyreklikk** = gå dit. Flere regimenter stiller seg opp side om side, vendt den veien de går.
- Rekrutter nye med knappene nede (koster sølv). Sølv får du for hver drept fiende og ved daggry.

### Kamera og tid
- **WASD** / piltaster / musa mot skjermkanten / hold midtre museknapp: flytt kameraet. **Hjulet**: zoom.
- Minikartet nede til høyre: klikk eller dra for å hoppe dit.
- **Space**: pause. **1 / 2 / 3**: fart 1x / 2x / 3x. **Esc**: pausemeny (Resume / Main menu).

## Grunnmuren for slagmarken (testgren `feature/battlefield-foundation`)
Dette er nytt grunnlag for slaget med **høyde**: bakke, forhøyning og høyt terreng, klipper og kløfter som horden
ikke kommer over, og ramper som kobler nivåene. Det gamle slaget (Thornwick Ford) bruker fortsatt det flate kartet;
det flyttes over til dette i neste steg.

**Starte:** F5 → hovedmenyen → **Field test (dev)**. Kartet er en lang dal fra øst, en kløft med én bru, en haug
med ramper på begge sider, og en rampe opp til platået med borgen i vest. 3000 fiender kommer fra østenden
(lilla = vandrere, rosa = murbrytere). Når de når borgen, kommer de inn igjen i øst.

**Taster:**
- **WASD** / piltaster / musa mot kanten / hold midtre museknapp: flytt kameraet. **Hjulet**: zoom (holdes innenfor kartet).
- **Space**: pause. **1 / 2 / 3**: fart. Dalen er lang, så bruk 3x for å se dem komme fram.
- **Venstre museknapp (dra)**: bygg murbiter. **Høyre (dra)**: riv. Veikartene bygges på nytt når du slipper knappen.
- **G**: mur over toppen av rampen av/på (stenger borgen helt inne). **R**: riv alle murer.
- **F**: vis veikartet: av / vandrere (blå piler) / murbrytere (oransje piler).
- **Pg Up / Pg Down**: flere / færre fiender (500 om gangen). **Esc**: tilbake til menyen.

**Se etter:**
- Leses høyden? Høyere = lysere, mørk klippevegg på sørsiden, skygge mot øst. Kløfta er svart.
- Går horden gjennom dalen, over brua og opp rampen, aldri utfor eller opp klipper?
- Trykk **G** og vent: vandrerne stiller seg langs muren nærmest borgen og køen bygger seg nedover rampen (de slår
  aldri på muren). Murbryterne går rett på det billigste stedet og slår hull. Da strømmer resten gjennom.
- Bygg en mur over brua: vandrerne samler seg ved brua, murbryterne slår seg gjennom der.
- Teksten øverst viser bilder per sekund (FPS), hvor lang tid logikken tar, og hvor lenge veikartene brukte på å bygges.
  Når en mur **bygges**, regnes veikartene ut på nytt (rundt 0,1 sekund, et lite hakk når du slipper museknappen).
  Når en mur **knuses eller rives**, oppdateres bare området rundt hullet, litt per bilde, så det skal ikke hakke.

## Det jeg vil vite fra deg
- Føles det riktig å bygge og flytte regimenter? Noe som er tungvint?
- Er nettene for lange, for lette eller for vanskelige? (Min automatiske test med et enkelt forsvar klarer 8 av 10.)
- Ser horden og hæren lesbare ut når du zoomer ut?

## For Claude (tester)
- Feilsjekk: `Godot --headless --path . --editor --quit --log-file <fil>`
- 10 netter uten vindu: `powershell -File tools\run.ps1 battle -Headless --autotest --nights=10`
- Skjermbilder (vinduet utenfor skjermen): `powershell -File tools\run.ps1 battle --autotest --shot=<mappe>`
- Feltest uten vindu: `powershell -File tools\run.ps1 field_test -Headless --autotest`
- Skjermbilder av testkartet (langt unna og nært): `powershell -File tools\run.ps1 field_test --shot=<mappe>`
