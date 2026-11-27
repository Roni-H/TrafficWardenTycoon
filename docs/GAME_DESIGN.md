# Traffic Warden Tycoon – pelisuunnitelma

> Luonnos. Tämä on lähtöpiste, ei laki: muokatkaa vapaasti ja pyytäkää Claudea päivittämään.
> Kohdat "Päätettävää" lopussa kannattaa käydä läpi yhdessä ennen isoja rakennuspäätöksiä.

## Idea yhdellä lauseella

Aloitat vasta-alkavana parkkivalvojana, sakotat väärin pysäköityjä autoja ja kasvatat
sakkorahoilla valvontaimperiumin: parempia varusteita, apulaisia, kameroita ja uusia kaupunginosia.

## Pelaajan fantasia

"Olen kaupungin pelätyin (ja rikkain) parkkivalvoja." Hauska, kevyt sävy: ylimielinen
kuljettaja huutaa, viitta heiluu, sakkolappu paukahtaa tuulilasiin.

## Ydinsilmukka (30 sekuntia)

1. Näe laittomasti pysäköity auto (merkki + nimi, esim. "Blocking a hydrant")
2. Juokse sen luo, pidä **E** pohjassa → sakko
3. Saat rahaa, auto katoaa, uusi ilmestyy
4. Osta päivitys → liiku/ansaitse nopeammin → toista

## Pidemmän aikavälin silmukka (tycoon-osuus)

- **Warden HQ** – pelaajan oma tontti, jonne ostetaan rakennuksia napeilla (perinteinen tycoon-tyyli):
  sakkokone, kahvila (buffit), autojen hinausasema, valvomo
- **Passiivinen tulo**: valvontakamerat ja palkatut apulaisvalvojat (NPC) sakottavat automaattisesti
- **Kaupunginosat** avautuvat rahalla/tasolla: Downtown → Satama → Ostoskeskus → Stadion
- **Ylennys (rebirth)**: Rookie → Officer → Sergeant → Chief; nollaa edistymisen, antaa pysyvän kertoimen

## Sakkotyypit (nyt Config.luau:ssa)

| Tyyppi | Palkkio | Yleisyys |
| --- | --- | --- |
| Expired meter | $25 | yleinen |
| No parking zone | $40 | melko yleinen |
| Double parked | $60 | harvinaisempi |
| Blocking a hydrant | $90 | harvinainen |
| Disabled bay | $150 | erittäin harvinainen |

Ideoita lisää: ylinopeus (tutkapistooli), rikkinäinen valo, VIP-auto (iso palkkio, kuljettaja
kiihtyy pois jos et ehdi), "rush hour" -tapahtuma (kaksinkertaisesti autoja).

## Päivitykset (nyt koodissa)

| Päivitys | Vaikutus | Max-taso |
| --- | --- | --- |
| Comfy Sneakers | +2 kävelynopeus / taso | 10 |
| Better Pen | +10 % raha / sakko / taso | 20 |

Lisää: sakkoblokki (nopeampi sakotus), laajempi kantama, polkupyörä/skootteri, sarvi, apulaiset.

## Monetisointi (Kauppa-ikkuna, `Shared/Monetization.luau`)

Yksi pitkä vieritys, välilehdet hyppäävät osioon. Kaikki hinnat ja id:t ovat `Monetization.luau`:ssa;
kun id on 0, Studio antaa tuotteen ilmaiseksi testiin.

- **Suositut paketit**: Pro Pack (2 h tuloja + 1 h 2x raha), Ultra Pack (6 h tuloja + 3 h 2x raha +
  eksklusiivinen Ultra GT), Promotion Pack (1 h tuloja + 2 h 2x raha + 2 tasoa)
- **Game passit**: 2x Money Forever (myös henkilöstön sakot ja offline-tulot), VIP (VIP Viper GT,
  +20 % tulot, +25 % onni, kultainen VIP-chattitagi), 2x Walk Speed, Lucky Warden (harvinaiset autot
  ~2x useammin), Chief's Office (4 pikatehtävää, ohitus 30 s välein), Night Shift Crew (offline 100 %
  8 h), Style Studio Pro (kosmetiikka)
- **Boostit** (peliajassa): 2x raha 5 min – 1 päivä, 2x juoksu, 2x henkilöstö, 2x XP, Patrol- ja
  Tycoon-boostipaketit
- **Koko serverille**: Payday (2x raha kaikille), Money Rain (tuloja kaikille)
- **Oikotiet**: legendaarinen auto, +1 / +4 tasoa
- **Rahapaketit**: 30 min – 12 h tuloja (summa kasvaa tason ja henkilöstön mukana) + ilmainen 30 s
  tuloja 15 min välein
- Ei pay-to-win -fiilistä: ostettava asia nopeuttaa, ei estä pelaamasta ilmaiseksi

## Tekninen suunta

- Palvelin päättää kaiken (raha, sakot, päivitykset); client vain näyttää ja pyytää
- Kartta tehdään Studiossa paloina (`map/*.rbxm`); autopaikat merkitään tagilla `ViolationSpot`
- Kaikki balansointiluvut `src/shared/Config.luau`:ssa

## Päätettävää (täyttäkää yhdessä)

- [ ] Tycoon-tontti per pelaaja vai yhteinen kaupunki kaikille?
- [ ] Taidetyyli: lowpoly, cartoon, realistinen?
- [ ] Moninpeli-fiilis: yhteistyö (yhteinen tavoite) vai kilpailu (leaderboard)?
- [ ] Miten rankaisemme? (esim. jos sakotat väärin / auton omistaja huutaa)
- [ ] Pelin lopullinen nimi, ikoni ja kuvaus Robloxia varten
- [ ] Kohderyhmä-ikä (vaikuttaa sävyyn ja monetisointiin)
