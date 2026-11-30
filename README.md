# Vicenza Underground

Corse in strada sulle vie vere tra Montecchio Maggiore, Alte Ceccato, Altavilla, Creazzo e
Vicenza. Gare singole (niente carriera): sprint, circuito, drag con cambio manuale e drift, di
giorno, al tramonto e di notte, anche sotto la pioggia. Dieci auto ispirate a modelli veri (senza
loghi), ognuna con un'abilità speciale.

Nato come fork di Neon Run (fisica, drift, garage, audio) con il costruttore di città da
OpenStreetMap di Ciamioncino (`scripts/geo/`). Godot 4.7, renderer Compatibility (gira anche nel
browser), fisica Jolt.

Mappa © OpenStreetMap contributors (ODbL). Rilievo: AWS Terrain Tiles (Terrarium).

## Avvio

```sh
godot --path .                                         # gioca
godot --path . -- --race route:montecchio-vicenza --time notte --wet   # gara diretta
godot --path . -- --race route:drag-tavernelle --autodrive --telemetry # prova col bot
godot --path . -- --menu routes:drift                  # pagina menu (screenshot: --shot f.png)
godot --headless --path . --export-release "Web" build/web/index.html  # build web
```

## Comandi

| | |
|---|---|
| W / ↑ | gas |
| S / ↓ | freno, da fermo retromarcia |
| A D / ← → | sterzo (nel drag: cambio corsia) |
| Spazio | freno a mano |
| Shift / N | nitro |
| Q / E | cambio manuale (sempre attivo nel drag; altrove da Opzioni) |
| C | camera · R rimette in strada · Esc pausa |

## Gare (`data/map/routes.json`, generate da `tools/map/routes.py`)

- **Sprint** Montecchio → Vicenza, 14,2 km: Duomo di San Vitale, viale Europa, viale Trieste,
  la SS11 (via Verona, Tavernelle, via Olmo), Ponte Storto, viale San Lazzaro, viale Verona,
  viale Milano, stazione, viale Roma, corso Palladio, piazza dei Signori.
- **Circuiti**: Circonvallazione di Vicenza (6,5 km), Giro di Montecchio (3,5 km).
- **Drag** (800 m, cambio manuale): Tavernelle (Altavilla), via Olmo (Creazzo), viale Europa
  (Montecchio). Ogni cambiata ha un voto: PERFETTA (spinta + nitro), BUONA, PRESTO, TARDI.
  Troppo al limitatore: MOTORE FUSO.
- **Drift**: Zona di Alte Ceccato (anello), Tornanti del Berico (viale Dante).

## Auto e abilità (`scripts/car/car_stats.gd`)

Audi RS3 *Quattro*, BMW M3 E46 *Re del traverso*, Alfa Giulia QV *Scia*, Audi RS6 Avant
*Ariete*, BMW M5 *Doppia bombola*, Mercedes G63 *Tamarro*, Maserati GranTurismo *Sinfonia V8*,
Porsche 911 Turbo S *Launch control*, Ferrari F8 *Cambio F1*, Lamborghini Huracán *Overboost V10*.
Carrozzerie generate in Blender (`tools/blender/`, `docs/car-contract.md`).

## Mappa: come si rigenera

1. Scarica il corridoio dall'Overpass del homelab (estratto Italia, `ciamioncino-overpass`):
   `tools/map/corridor.overpassql` → `data/raw/corridor-osm.json.gz` (vedi comando in fondo).
2. `python3 -I tools/map/routes.py` — percorsi sul grafo stradale vero + elenco dei pezzi da 400 m.
3. `godot --headless --path . -s tools/map/bake_map.gd` — pezzi in `data/map/tiles/`.
4. `godot --headless --path . -s tools/map/bake_dem.gd` — rilievo in `data/dem/` (il gioco non
   scarica nulla).

Aiuto per scegliere nuovi percorsi: `tools/map/plot_area.py LAT LON METRI out.png` (matplotlib).

```sh
scp tools/map/corridor.overpassql homelab:/tmp/vu.q
ssh homelab 'curl -s --data-binary @/tmp/vu.q http://172.17.0.1:12345/api/interpreter | gzip > /tmp/vu.json.gz'
scp homelab:/tmp/vu.json.gz data/raw/corridor-osm.json.gz
```

## Traffico (`scripts/world/corridor_traffic.gd`)

Si guida a destra. Nelle gare sprint e circuito: veicoli nel senso di marcia nella metà destra
(una o due corsie secondo la larghezza vera della strada) e veicoli in senso opposto nella metà
sinistra, tutti solidi. Utilitarie, monovolume, camion, autobus (con le scritte "STAZIONE FS",
"CREAZZO"…), camion della spazzatura. Sulla Statale vanno più forte, nelle vie strette del centro
non c'è traffico, e nemmeno sui primi 320 m della griglia. Una finestra di circa 13 veicoli
viaggia col giocatore (riciclati davanti), quindi i 14 km non pesano. L'IA vede anche chi arriva
di fronte e lo schiva. Densità e on/off in Opzioni. Niente traffico in drag e drift.

## HUD

Posizione grande con distacchi in secondi da chi ti precede e da chi ti segue, km all'arrivo
negli sprint, frecce prima delle curve secche (con i metri), nome della via quando cambia,
contagiri e minimappa grandi.

## Struttura

- `scripts/track/corridor_track.gd`: una gara su strade vere (linea centrale, muri invisibili,
  caricamento dei pezzi di città intorno alle auto).
- `scripts/core/vicenza_env.gd`: giorno / tramonto / notte, lampioni al sodio.
- `scripts/race/events.gd` (gare singole), `drag.gd` (drag), `race.gd`, `ai_driver.gd`.
- `scripts/geo/`: costruttore di città da OSM (da Ciamioncino).
- Da Neon Run restano anche `scripts/track/track_builder.gd` e la città Shinkai (non usati nel menu).

## Da fare

Versione desktop, pagina itch (testi pronti in `itch/page.md`, push con `../tools/itch-push.sh vicenza-underground`).
