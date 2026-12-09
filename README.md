# esoteric_335a

A collection of addons for 3.3.5a.

## Addons

### esoteric_banner
a semi-transparent panel for the bottom of your screen; changes colour based on class
### esoteric_consumption
eat / drink the best food in your bags and report on it
### esoteric_fortified
full-auto spam click buffer for a multibox party or single player.
### esoteric_shelf
panel of emote buttons and generic helpful actions for multiboxing
### esoteric_slots
action bar dumper / restorer. can restore cross-account.

## Licence
esoteric_335a is licenced under the MIT licence.

## Installation and usage
Copy the addons to your Interface/AddOns folder. Updating can similarly be
done by simply copying the old folder over the new one.

Each addon has a config.default.lua inside its folder. If you would like to
configure it and not have your config be clobbered when updating, copy
config.default.lua to config.lua before editing.

If you do not do this then you run the risk of having your config overwritten
when you update the addons.

## Developer usage
From inside WSL (tested with Debian Trixie)

```
# Must clone the repository to the same drive, e.g. likely somewhere on /mnt/c
git clone https://github.com/esotericnonsense/esoteric_335a
cd esoteric_335a
./link_addons.sh # or WOW_ADDONS="/path/to/Interface/AddOns" ./link_addons.sh
```

This will allow you to commit / pull / push in the repo and have the addons
function and update as necessary.

`stylua` is used for consistent formatting. Before committing run:
`stylua .`
or, from within an addon folder
`stylua -s .`
