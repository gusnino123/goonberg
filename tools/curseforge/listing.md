# CurseForge listing

What the CurseForge project page should say. CurseForge's upload API can't change the page, so paste changes in by hand (the formatted version, ready to copy from a browser, is `description.html`).

- **Name:** Goonberg Terminal
- **Summary:** A trading terminal for the Auction House: price charts, deals, alerts, crafting profit, quick buy and quick sell. Built for WoW Forever.
- **License:** GNU General Public License version 2 (GPLv2)
- **Class:** Addons
- **Main category:** Auction & Economy
- **Logo:** `logo.png` (400 x 400)
- **Source:** https://github.com/gusnino123/goonberg
- **Issues:** https://github.com/gusnino123/goonberg/issues
- **Optional dependencies:** Auctionator, TradeSkillMaster, Goonberg Data (set by the upload script on every release)

## Description

Everything below the line.

---

*Made with love ❤️ by the **Clinton Administration** guild on Horde PvP.*

**Goonberg Terminal turns the Auction House into a trading screen.** Built for World of Warcraft: Forever.

Type **/goon** in game, or click the button on your minimap.

## What it does

- **Charts:** candlestick price charts with zoom, moving averages, market depth and price alerts you can drag.
- **Price ladder:** with the AH open, click a price in Market Depth to buy up to it, or right-click to post just under it.
- **Profile:** one page per item: price, trading, weekly pattern, crafting and what you hold.
- **Overview:** the whole market at a glance, with the biggest gainers and losers and the Goonberg Index.
- **Deals:** listings priced under what they're worth, to flip, vendor or disenchant. Rare finds get their own pop-up. **Resets** finds thin markets you could buy out and relist higher.
- **Strategy Lab:** test trading ideas (weekly flips, buying the dip) on past prices.
- **Crafting:** what every recipe you know costs to craft, what it sells for and your profit after the AH cut.
- **Quick buy:** set the most you'll pay for a commodity, then buy with a macro key.
- **Quick sell:** post your regular items in one click, at the price and stack size you saved.
- **Auctions:** your auctions, sale alerts and the gold on its way in the mail.
- **P&L:** your profit for today, 7 days, 30 days or all time, on a card you can share.
- **Ledger:** link up with one guildmate and see your AH purchases and sales together, and who owes whom.
- **Loot:** dungeon drops worth selling, where they drop, how often and what a run is worth.
- **Tooltips:** market, vendor and disenchant value on the items you hover.
- **Bags and bank:** what they're worth at AH prices.

## Getting started

1. Visit an auctioneer. Goonberg scans the Auction House by itself, then again every 15 minutes while it's open.
2. Close the AH whenever you like. Charts, tooltips and crafting margins keep working from your saved data.
3. Charts start empty and fill in with each scan. Goonberg Data, a separate free download, has daily prices for every US and EU Auction House. If you use Auctionator, Goonberg adds the price history it already has.

## Guild sync

Guildmates running Goonberg share their scans over the game's addon channel, so your prices stay fresh when you're away from the AH. Boss loot for the Loot tab is shared too. Turn it off with **/goon sync off**.

- The guild leaderboard is **opt-in**. Your totals stay private until you share them.
- The Ledger goes only to the partner you link with.

## Good to know

- **Listings, not sales.** WoW doesn't tell addons what sold or what anyone wants to buy (there are no buy orders). "Est. sold" counts listings that disappear between scans. Ones about to expire aren't counted, but cancelled ones are, so it's an upper bound.
- **The AH cut** is 5% at your faction's AH and 15% at the neutral one; every profit uses the right one.
- **Deals are as fresh as the last scan.** Someone may have bought them already.
- **/goon help** lists every command.

## Feedback

Found a bug or have an idea? [Open an issue on GitHub](https://github.com/gusnino123/goonberg/issues).

## Credits

Free software under the GNU GPL v2. Dungeon loot tables come from [Dungeon Codex](https://github.com/dldvlpr-addons-wow/dungeonCodex) (GPL-2.0), with boss loot from [AtlasLootClassic](https://github.com/Hoizame/AtlasLootClassic) (GPL-2.0) and Forever drop chances from [foreverchanges.pro](https://foreverchanges.pro).
