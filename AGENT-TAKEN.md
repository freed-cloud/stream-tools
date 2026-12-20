# Taken voor de verbeter-agent (Kliplab)

Bovenste open taak eerst. Afgevinkt = klaar en in een pull request.

## 1. Nieuwe clips komen niet in de wachtrij, telefoon toont geen filmpjes

- [x] Staande clips met een naam die Kliplab niet herkent werden stil overgeslagen (`Get-AllClips`, `continue` zonder melding). Nu staan ze bij Overgeslagen met de reden ("naam niet herkend ...", "dubbel ..."). Branch `claude/verbeter-20261220-23`.
- [ ] Op de pc nakijken (kon deze run niet: de mappen waren niet aan de sessie gekoppeld):
  - welke versie er geïnstalleerd is (`Kliplab\versie.txt` in de installatiemap) tegenover `Kliplab/versie.txt` in de repo;
  - de echte namen van de nieuwe clips in `Clips voor socials` (precies `Kliplab JJJJ-MM-DD UU-MM-SS moment NN - staand.mp4`?);
  - of `ClipsMap` in de instellingen naar dezelfde map wijst als de map van de telefoon-keuring;
  - wat er bij Overgeslagen staat na deze wijziging.
- [ ] Telefoon toont niets: `Telefoon-Sync` stopt zonder melding als keuren uit staat (`Aan` is false). Laat het venster zichtbaar melden dat keuren uit staat en dat er dan niets naar de telefoon gaat.
- [ ] Clipsmap bestaat niet: `Get-AllClips` geeft dan een lege lijst zonder melding. Laat Kliplab melden dat de map niet bestaat.

## 2. Betrouwbaarheid

- [ ] Nog niet onderzocht.

## 3. Afwerking

- [ ] Nog niet onderzocht.
