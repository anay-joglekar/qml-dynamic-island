# Media player

> **What it is**
>
> Super + P. Whatever is playing, with controls, in the notch.

### What it does
| Part | Behaviour |
|--|--|
| Panel | Cover, title, artist, seek bar, controls; opens even with nothing playing |
| Sources | Dots along the top edge; browser copies of the same track are merged |
| Buttons | Copy link, shuffle (picture-in-picture for a browser), audio output list |
| Visualiser | Follows the shown player's own audio stream; rests when it has none |
| Colour | The cover's dominant vivid colour; with none, red for the first player and white for the others |
| Notch signal | About 3 s of icon, clock and bars when something starts |

### Keys
| Keys | Action |
|--|--|
| Super + P | Open / close |
| Space | Play / pause |
| J / L | Previous / next track |
| Left / Right | Previous / next source |
| Tab / Shift + Tab, Enter | Pick a button, use it |
| Up / Down, Enter | In the output list |
| Esc | Close the list, then the panel |

> **Watch out**
>
> - These keys are a Hyprland submap (`mediaplayer`) that is active while the panel is open
> - The volume popup closes the panel and it comes back afterwards; one early run did not come back
> - Spotify can refuse shuffle changes in some contexts

### Files
| File | Role |
|--|--|
| `bar/MediaState.qml` | Sources, keys, outputs |
| `island/MediaPanel.qml`, `Visualizer.qml`, `CornerCut.qml`, `GlyphPath.qml` | Drawing |
| `scripts/sink-level.py` | Audio levels of the shown player |
| `scripts/art-color.py` | Cover colour; accepts only public web addresses or files in `/tmp` and `~/.cache` |
