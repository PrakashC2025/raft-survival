# Living sky

The photographed skies (day, morning, evening, moonlit clouds) keep their pictures, colours and brightness; the clouds in them now move.

- **Drift:** each photograph turns slowly as one sheet, horizon included, so nothing is stretched after a long session. Day about 0.09 degrees a second in an ordinary breeze, night 0.11. Day and night wrap by whole turns. Morning and evening carry the sun's glow, so they stay within 0.055 of a turn (20 degrees) of their place and return to it while unseen.
- **Shape:** `cloud_flow()` in `SkyMaterial.gdshader` bends the picture with a smooth travelling field, lets high thin cloud outrun the sheet and far low banks lag, and raises the cumulus tops. Two samples of one photograph half a cycle (20 s) apart are cross-faded, with the phase varied over the sky so edges form and dissolve without a common pulse.
- **Light:** soft brighter and darker patches (at most 5.5 percent) pass over grey and white cloud, not over blue sky. Stars and moon are untouched. The mask that thins the night clouds slides slowly past them.
- **Wind:** `ocean_atmosphere.gd` sets `SkyDome.cloud_pace` (0.8 to 3) from `RainSystem.wind_velocity()`; a gale drives the clouds faster.
- **Cost:** two photo samples when one photograph is showing; one of each while two are blending (`SkyDome` fades the second out over 8 s); one on Battery Saver (`SkyDome.cloud_detail = false`) and in the light-probe pass. A narrow strip at each photograph's edge takes one more look per sample. No loops and no new textures.
- **Uniforms:** `pano_drift` (day, morning, evening, night, in turns) and `cloud_motion` (looping 20 minute clock, detail, wind side), both written by `SkyDome._move_panoramas()`. `ocean.gd` passes `pano_drift` to `shaders/main.gdshader`, so the water mirrors the turned sky. The old `pano_cloud_x` is gone.
- Nothing is saved. Drifting cloud shadows on sea and land do not exist.
