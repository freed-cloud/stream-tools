# Events: versiering voor stream, app en clips

`event-overlay.html` is een versiering voor OBS. Hij kiest op de datum van de pc zelf het juiste event. Buiten een event is hij leeg, dus hij kan altijd aan blijven staan.

## In OBS zetten (eenmalig)

1. Klik bij Bronnen op +, kies **Browser** en geef hem de naam `Events`.
2. Vink **Lokaal bestand** aan en kies `event-overlay.html`.
3. Breedte `1920`, hoogte `1080`.
4. Zet de bron boven je spelbeeld. Is je canvas groter dan 1920 x 1080: rechtsklik, Transformeren, Aan scherm aanpassen.

Eerst kijken? Open het bestand in je browser. Onderin staan knoppen om elk event te proberen.

## Kalender

| Event | Versiering aan | Status |
|---|---|---|
| Kerst | 14 t/m 26 december | klaar |
| Oud en Nieuw | 27 december t/m 1 januari | klaar, met aftellen |
| Carnaval | 1 t/m 9 februari 2027 (carnaval is 7, 8 en 9 februari) | te maken |
| Valentijnsdag | 12 t/m 14 februari | te maken |
| Pasen | 22 t/m 29 maart 2027 (Pasen is 28 en 29 maart) | te maken |
| Koningsdag | 24 t/m 27 april | te maken, let op oranje |
| Moederdag | 6 t/m 9 mei 2027 | te maken |
| Vaderdag | 17 t/m 20 juni 2027 | te maken |
| Halloween | 24 t/m 31 oktober | te maken, let op oranje |
| Sinterklaas | 15 november t/m 5 december | te maken |

Carnaval, Pasen, Moederdag en Vaderdag vallen elk jaar anders: reken de datum elk jaar na.

## Regels voor een nieuw event

Kliplab maakt clips uit de opname, en daar zit deze versiering in. Daarom:

- Vaste versiering blijft in de bovenste 250 beeldlijnen. Alleen los vallend spul mag lager.
- Rechtsonder (x vanaf 1240, y vanaf 590) blijft leeg: daar staat de webcam.
- **Geen oranje onder lijn 360.** Kliplab herkent de webcam aan het oranje kader. Oranje is hier: rood boven 190, groen 50 tot 140, blauw onder 90.
- Weinig beweging. Anders ziet Kliplab een stilstaand menu niet meer en komt dat in een clip.
- Geen snel geknipper (hooguit 3 lichtflitsen per seconde).
- Geen logo's, bekende figuren of muziek van anderen.

Controleren: `python events/test_event_overlay.py`. Voeg het nieuwe event daar toe bij `MOMENTEN`.

## Kader voor staande clips

`event-overlay.html?kader=kerst` en `?kader=nieuwjaar` tekenen een kader van 1080 x 1920. Het gebruikt alleen de lege strook boven de webcam en de strook onderin.

Dit zit nog niet in Kliplab. De wachtrij post de oudste clip eerst, dus een clip met een kerstkader zou pas in januari online komen. Eerst moet de wachtrij event-clips voorrang geven zolang het event duurt, en ze daarna zonder kader posten of overslaan.
