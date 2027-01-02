# Where the people come from

| What | Source | Licence |
|---|---|---|
| Body shapes (`makehuman.npz`) | MakeHuman base mesh and targets, https://github.com/makehumancommunity/makehuman | CC0 1.0 |
| Walks and idles (`motions.bin`, `walk_*`, `idle_*`) | 100STYLE dataset, Ian Mason, Sebastian Starke, Taku Komura: "Real-Time Style Modelling of Human Locomotion via Feature-Wise Transformations and Local Motion Phases" (2022), https://zenodo.org/record/8127870 | CC BY 4.0 |
| Talking, laughing, eating, dancing, the chef's walk and dances (`motions.bin`, the rest) | CMU Graphics Lab Motion Capture Database, https://mocap.cs.cmu.edu. The database was created with funding from NSF EIA-0196217. | Free to use, also in products |

The recordings were changed: turned towards one skeleton, looped, straightened a little and reduced in rate.
Clothes, hair, shoes, accessories, food and face paint are made by the scripts in `art/scripts`.
The music for the dances (`assets/audio/dance_*.ogg`) is our own, played by `art/scripts/dance_music.py`.

**CC BY 4.0 asks for credit:** a released game must name 100STYLE and its authors, for example on a credits page.
