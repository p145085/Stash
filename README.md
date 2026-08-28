# Stash

Remembers what is in your bank so you can look at it from anywhere — through
Blizzard's own bank window, not a window of its own.

## The idea

Bank contents are only readable while you are standing at a bank, so Stash
records them whenever the bank window opens, changes and closes. That part is
unremarkable.

The interesting part is how the copy gets shown. Instead of drawing a custom
frame, Stash wraps the container and inventory API:

```lua
GetContainerNumSlots        GetInventoryItemTexture
GetContainerItemInfo        GetInventoryItemLink
GetContainerItemLink        GetInventoryItemCount
GetContainerItemCooldown    GetInventoryItemCooldown
GetNumBankSlots             IsInventoryItemLocked
```

While the cached view is open, those functions answer from the cache **for bank
containers only** — container `-1` and bank bags `5` to `10`. Everything else
falls straight through untouched.

Blizzard's `BankFrame` reads exactly those functions, so it renders the cache
without knowing this addon exists. So does any other bag addon that asks the
same questions, which is the point: you keep whichever bag UI you already use.

The wrappers check a flag rather than being installed and removed, so they are
inert when the view is closed and an error can never strand the game answering
from stale data.

Two details worth knowing:

- Hiding `BankFrame` normally calls `CloseBankFrame()`, which talks to a bank
  you are not standing at. That is swallowed while the cached view is up.
- Opening a real bank immediately drops the cached view, so you never see a
  copy in front of the live window.

## Use

| | |
| --- | --- |
| minimap button, left click | your cached bank |
| minimap button, right click | the cached guild bank |
| drag the button | move it around the minimap |

| Command | Effect |
| --- | --- |
| `/stash` | show your cached bank |
| `/stash bank <name>` | show another character's cached bank |
| `/stash guild` | show the cached guild bank |
| `/stash list` | what is cached |
| `/stash probe` | report this client's guild bank support |
| `/stash reset` | wipe the cache |

The cache is account-wide per realm, so alts you have banked on are available
through `/stash bank <name>`.

## Guild bank

**Vanilla 1.12 has no guild bank** — it arrived in patch 2.3 — so whether this
one exists is a property of the client, not something that can be assumed.
Everything guild bank related is feature detected at load against the standard
API and stays completely dormant when it is missing. Run `/stash probe` to see
what your client actually exposes.

Where the API is present, the flow mirrors the player bank: tabs are queried and
cached while the guild bank window is open (one tab at a time, since the server
rate limits those requests), then replayed through Blizzard's `GuildBankFrame`
by diverting `GetGuildBankItemInfo` and friends the same way.

## For other addons

```lua
Stash.offline          -- true while the cached bank view is open
Stash.viewing          -- which character is being shown
Stash.gboffline        -- same for the guild bank
table.insert(Stash.callbacks, function(state, name) end)  -- "open" / "close"
```

Repainting on `open` is only needed if your frame caches item data itself; if it
reads the container API on demand it already works.

## Layout

| File | |
| --- | --- |
| `core.lua` | saved variables, shared helpers, slash commands |
| `cache.lua` | captures the bank on open, change and close |
| `shim.lua` | the container/inventory API wrappers |
| `viewer.lua` | offline mode on/off, drives `BankFrame` |
| `guildbank.lua` | the same for the guild bank, if the client has one |
| `minimap.lua` | the button |

## Limits

- Only the bank is cached. Bags and equipped items are live anyway.
- The copy is as fresh as your last visit; nothing updates it from a distance.
- Items cannot be moved in the cached view — it is a picture, not the bank.
- Every FrameXML call is guarded, so a client that names its bank internals
  differently degrades to "nothing repaints" instead of throwing errors.
