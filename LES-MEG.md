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

## Det jeg vil vite fra deg
- Føles det riktig å bygge og flytte regimenter? Noe som er tungvint?
- Er nettene for lange, for lette eller for vanskelige? (Min automatiske test med et enkelt forsvar klarer 8 av 10.)
- Ser horden og hæren lesbare ut når du zoomer ut?

## For Claude (tester)
- Feilsjekk: `Godot --headless --path . --editor --quit --log-file <fil>`
- 10 netter uten vindu: `powershell -File tools\run.ps1 battle -Headless --autotest --nights=10`
- Skjermbilder (vinduet utenfor skjermen): `powershell -File tools\run.ps1 battle --autotest --shot=<mappe>`
