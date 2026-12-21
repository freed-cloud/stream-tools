# Logboek verbeter-agent

Per run: datum, waar aan gewerkt, wat veranderd en waarom. Wijzigingen aan andere agents (geplande taken) staan hier ook.

## 2026-12-20 (run 23:10)

- Project: Kliplab (stream-tools), branch `claude/verbeter-20261220-23`.
- Probleem: staande clips met een naam die Kliplab niet herkende werden stil overgeslagen, zonder melding.
- Veranderd: zulke clips staan nu bij Overgeslagen met de reden. Tests toegevoegd.
- Niet gedaan: controle op de pc. De mappen `stream-tools` en `Clips voor socials` waren niet aan de sessie gekoppeld en er was geen shell op de pc. Gewerkt in een kopie van de repo in de cloud.
- Agents: deze run geen agent aangepast.

## 2026-12-21 (run 12:26)

- Project: Kliplab, zelfde branch en pull request als de vorige run (verder verbeterd in plaats van een tweede).
- Gevonden: de namen van de echte clips kloppen, dus de vorige verklaring (naam niet herkend) was niet de oorzaak. De telefoon loopt vol bij 80 clips en weigert daarna nieuwe clips.
- Veranderd: telefoon maakt plaats voor nieuwe clips, keuringen blijven bewaard als de clipsmap even weg is, en Kliplab zegt waarom er niets op de telefoon komt en waar de nieuwste clip in de wachtrij staat.
- Agents: deze run geen agent aangepast.
