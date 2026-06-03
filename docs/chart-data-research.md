# Chart Data Research

## Current Best Source

Project OutFox Serenity is still the safest source for this project. Their music guideline says submissions must use a free content license that allows unrestricted distribution, modification, and commercial use, and recommends CC BY or CC BY-SA.

- Source: https://projectoutfox.com/outfox-serenity/serenity-music-guidelines
- Status: already imported into `assets/audio/outfox_serenity/` and `data/charts/outfox_serenity/`
- Imported charts: 86 `dance-single` 4K charts, 33 exact 5-lane charts (`pump-single`, `gdgf-five`, `ez2-single`), and 10 `kb6-single` 6K charts from license-usable songs
- Use: game content, model training, reward model training
- Note: `bm-single5` charts exist in the pack, but they use a 5-key-plus-scratch layout, so they are not bundled into the current 5-lane game mode yet.

## Good Prototype Candidate

Club Fantastic is a legal StepMania-based dance rhythm game pack with original tracks, strong chart quality, and downloadable step files. It is useful as a prototype/research candidate, but not as a default commercial-distribution source without checking permissions: their site says music copyrights remain with the artists, art is CC BY-NC 4.0, and music/art may not be sold or included in commercial products without creator consent.

- Source: https://www.clubfantastic.com/
- Use: local experiments and quality reference after importing step files
- Caveat: ask/verify permission before bundling in a commercial build

## Large-Scale Training Candidate

EtternaOnline has a very large keyboard chart ecosystem and pack repository. It is promising for model pretraining because of its scale, but licenses are pack-specific and often unclear. Their ranking guidelines also put permission responsibility on the submitter for converted charts, so this should be treated as a dataset-mining source only after adding license and provenance filtering.

- Source: https://etternaonline.com/
- Guidelines: https://etternaonline.com/ranking-guidelines
- Use: possible pretraining data after filtering
- Caveat: do not bundle or redistribute unchecked packs

## Not Drop-In Safe

osu!mania has many key modes, including 6K, but beatmap content permissions depend on song and creator terms. The osu! content usage page emphasizes permission and licensing checks, so it is not safe as an automatic download-and-bundle source without filtering.

- Source: https://osu.ppy.sh/wiki/en/Rules/Content_usage_permissions
- Use: possible future data crawler with explicit license checks
- Caveat: no redistribution without verified permissions

## Recommendation

1. Keep OutFox Serenity as the production-safe baseline.
2. Keep expanding the StepMania/SSC importer so mode-specific layouts, such as 5-key-plus-scratch, can be mapped intentionally instead of flattened accidentally.
3. Prototype with Club Fantastic locally, but keep it out of redistributable builds unless permissions are confirmed.
4. Build a metadata filter before ingesting Etterna/osu!mania-scale data for ML.
5. Keep unchecked 5K/6K packs out of the bundled game until each song and chart license is verified.
