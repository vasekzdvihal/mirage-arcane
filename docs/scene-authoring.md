# Scene authoring

Rules for agents that build scenes for a game night through the MCP server. Read this before you create or change scenes.

## Lights

- Put every scene's lights on the Hue zone **D&D**. Find its id with `list_hue_home`. Do not use the Home zone or single rooms.
- The **Big White Lamp** points at the table so players can read their sheets. Keep it a warm, readable white in every scene. Tint it only slightly to match the mood, and keep it at 40% or more. Use the other lamps for color and mood.
- Name Hue scenes `DnD <scene name>`, so they are easy to tell apart from the user's own scenes. Never delete a Hue scene you did not create.

### Animated lights

- The app animates a scene by recalling the Hue scene's palette (`dynamic_palette`). The `hueDynamic` flag turns this on.
- `create_hue_scene` saves fixed colors per light and **no palette**. With `hueDynamic` on, such a scene does not move.
- To animate a scene, add a `palette` (a list of colors with brightness) and a `speed` (0 to 1) to the Hue scene with `PUT /clip/v2/resource/scene/<id>`. Reuse `loadConfig`, `rawRequest` and `hexToXy` from `mcp/dist/hue.js`. Then set `hueDynamic: true` with `upsert_scene`.
- The palette moves on every light in the scene, the Big White Lamp included. Animate only scenes where reading at the table does not matter, or keep the palette close to warm white.

## Music

- Create new playlists with the Spotify connector's `generate_playlist`, then save each one to the library with `save_to_library`.
- New playlists belong in the Spotify folder **By Claude**. The connector cannot see or change folders, and it cannot delete playlists. Tell the user which playlists to move there.
- The connector cannot list a playlist's tracks. Ask the user for the songs when they matter.

## Scene fields

- Set music and effects with `upsert_scene`. Music is `{type: "spotify", uri, name, shuffle, volume}` or `{type: "youtube", video, volume}`. An effect is `{type: "youtube", video, volume}`. `video` takes a link or an 11-character id. Pass `null` to clear a slot.
- Set the wall image with `attach_image`.
- Set `shuffle: false` for a playlist that tells a story in order. The scene then starts at track 1.
- The iPad saves a whole scene when the user edits it. Ask the user not to edit the same scenes while you work, and read the library back with `list_library` at the end.

## Sound effects

- A sound effect is a YouTube video that plays over the music. Pick long ambience videos (several hours) with no music.
- Before you use a video, check that it exists and allows embedding: `https://www.youtube.com/oembed?url=https://www.youtube.com/watch?v=<id>&format=json` returns 200. A 401 means embedding is off.
- Use a volume of 35–45, so the effect sits under the music.
