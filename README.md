# Tradewise

An auction house addon for WoW Forever (interface 16001), in the spirit of TradeSkillMaster but with little to set up.
Unofficial hobby project. Version 0.4.3. Versions up to 0.3.1 were written for the Classic functions and did not work:
`/tw probe` in the game (2 Dec 2026, build 1.60.1) showed that Forever has the modern ones (`C_AuctionHouse`,
`C_TradeSkillUI`, `C_Item`). From 0.4.0 it is rewritten for those. The scan has worked in the game (price list: 7,312 items in 584 s), and so have a price lookup and a post from the Sell tab (38 Linen Cloth, 2 Dec 2026); the rest **has not been run there yet** and is checked
outside it against a stand-in written from the public documentation of those functions (`node tools/test.js`, 87 checks).

## What it does

- **Scan.** `/tw scan` or the Scan button. Every auction in one go when the game allows it (about every 15 minutes).
  Otherwise the price list is read: per item the lowest price and how many are for sale, and the items that look like
  a tip are then looked up one by one.
- **Prices.** Per item: lowest buyout, market value (the average of the cheapest 30 % of the units, see `Prices.lua`),
  units for sale, and one price per day as history. Per realm and faction. From your own scans, and from guild members
  when sharing is on.
- **Tooltip.** Lowest buyout, market value and normal price in item tooltips.
- **Tips.** After a scan: units under the vendor price (certain), units far under the item's normal price (needs 4 days
  of scans), prices that rise or fall (needs 7 days).
- **Buy list.** Items and the most you pay for one. After a scan it shows what is for sale under that. Find looks the
  item up now. Buy buys: an item sold auction by auction one auction a click; a commodity in two clicks (the game
  first gives a price for all the units under your limit, the second click confirms).
- **Sell.** Lists what you carry. A click checks the lowest price right now and suggests one a little under it (never
  under a floor of the normal price, never under the vendor price); Post puts up the number of units you give, at a
  price for one. Always two clicks.
- **Auctions.** Your own auctions and which are undercut. Check prices looks each item up; each click on Cancel next
  undercut cancels one.
- **Crafting.** Recipes of a profession are remembered when its window is open: material cost, what the result sells
  for, profit after the 5 % cut. A recipe that makes no item (an enchant put on gear) shows only its material cost.
- **Ledger.** Sales (when the gold is taken from the mailbox), purchases (buyouts, and bids won when the item is taken
  from the mailbox), deposits of posts made from the Sell tab, and your gold day by day.
- **Sharing.** Off until turned on. Sends the prices of your scans to guild members who run Tradewise and takes theirs
  in when they are newer. Over the guild's addon channel; nothing shows in chat.
- **Settings.** Every feature can be turned off; its tab then disappears.

The game only lets an addon buy, post or cancel from a click, so each of those is one auction (or one post) a click.

## Files

| File | What it is |
|---|---|
| `Core.lua` | Shared table, saved data (`TradewiseDB`), feature switches, events, `/tw`, `/tw probe`. |
| `Prices.lua` | Market value, price ladder, history. |
| `Scan.lua` | The scan and the lookup of one item, as a small state machine driven by `OnUpdate` and `AUCTION_ITEM_LIST_UPDATE`. |
| `Tips.lua` | The investment tips. |
| `Sell.lua` | Bags, the suggested price, the post. |
| `Buy.lua` | The buy list, Find and Buy. |
| `Craft.lua` | Recipes and their profit. |
| `Ledger.lua` | Sales, purchases, fees, gold per day. |
| `Mine.lua` | Your own auctions: undercut check and cancel. |
| `Share.lua` | Prices between guild members. |
| `Tooltip.lua` | Prices in tooltips. |
| `UI.lua` | The window and the buttons above the auction house. |
| `Minimap.lua` | The minimap button. |
| `tools/test.js` | Runs the addon outside the game against `tools/mock.lua`. `tools/patch*.js` are one-off edit scripts, kept as a record. |

## What is not known

Which functions the game has is known from `/tw probe`. How they answer is not: the scan, the lookups, posting,
buying, cancelling, the mailbox invoices, the recipes and the addon messages are written from the public documentation
of those functions. Two things are open in particular: whether the buyout of a row in the fast scan is for one unit
or for the whole lot (the scan decides from the data, see `finishAll` in `Scan.lua`), and which functions
`C_TradeSkillUI` has here (the next `/tw probe` lists them). `/tw probe` lists what the game has and saves it, and each
scan saves a short report (`TradewiseDB.diag`, with the first five rows as the game returned them), so a problem can
be read from `WTF\Account\<account>\SavedVariables\Tradewise.lua` after `/reload`.

## Install

Copy `Tradewise.toc` and the `.lua` files into `Interface\AddOns\Tradewise`. New files need a restart of the game.
