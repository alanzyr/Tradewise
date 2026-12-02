# Tradewise

An auction house addon for WoW Forever (interface 16001), in the spirit of TradeSkillMaster but with little to set up.
Unofficial hobby project. Version 0.3.1. **Nothing has been run in the game yet**: every part is checked only outside
it, against a stand-in written from the Classic documentation (`node tools/test.js`, 77 checks).

## What it does

- **Scan.** `/tw scan` or the Scan button reads every auction. One query for everything when the game allows it (about
  every 15 minutes), otherwise page by page.
- **Prices.** Per item: lowest buyout, market value (the average of the cheapest 30 % of the units, see `Prices.lua`),
  units for sale, and one price per day as history. Per realm and faction. From your own scans, and from guild members
  when sharing is on.
- **Tooltip.** Lowest buyout, market value and normal price in item tooltips.
- **Tips.** After a scan: units under the vendor price (certain), units far under the item's normal price (needs 4 days
  of scans), prices that rise or fall (needs 7 days).
- **Buy list.** Items and the most you pay for one. After a scan it shows what is for sale under that. Find looks the
  item up now; each click on Buy buys the cheapest auction under your price.
- **Sell.** Lists what you carry. A click checks the lowest price right now and suggests one a little under it (never
  under a floor of the normal price, never under the vendor price); Post puts it up. Always two clicks.
- **Auctions.** Your own auctions and which are undercut. Check prices looks each item up; each click on Cancel next
  undercut cancels one.
- **Crafting.** Recipes of a profession are remembered when its window is open: material cost, what the result sells
  for, profit after the 5 % cut. Enchanting too: a recipe that makes an item counts like any other, an enchant put on gear shows only its material cost.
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

Everything that talks to the game is written for the Classic functions (`QueryAuctionItems`, `GetAuctionItemInfo`,
`PostAuction` and the sell slot, `PlaceAuctionBid`, `CancelAuction`, the mailbox invoices, `GetTradeSkillInfo`,
addon messages) and none of it is confirmed on Forever. `/tw probe` lists what the game has and saves it, and each
scan saves a short report (`TradewiseDB.diag`, with the first five rows as the game returned them), so a problem can
be read from `WTF\Account\<account>\SavedVariables\Tradewise.lua` after `/reload`.

## Install

Copy `Tradewise.toc` and the `.lua` files into `Interface\AddOns\Tradewise`. New files need a restart of the game.
