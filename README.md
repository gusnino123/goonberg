# Goonberg Terminal

**A trading terminal for the Auction House.** Built for World of Warcraft: Forever.

Goonberg Terminal turns the Auction House into a stock market screen: candlestick price charts, market depth, price alerts, a market overview with the biggest movers, a deal finder, crafting profit for your professions, a P&L card for your trading, and AH value on every item you hover. Your guild shares its scans, so prices stay fresh even when you're nowhere near an auctioneer.

Type **`/goon`** in game to open it, or click the gold coin button on your minimap.

---

## Install

1. Download the latest `GoonbergTerminal-x.y.z.zip` from the [Releases page](https://github.com/gusnino123/goonberg/releases).
2. Unzip it so the `GoonbergTerminal` folder sits in your WoW Forever `Interface/AddOns` folder. You should end up with `AddOns/GoonbergTerminal/GoonbergTerminal.toc`, not a folder inside a folder.
3. Quit the game completely and start it again (new addons aren't picked up by `/reload`).
4. At character select, click **AddOns** and make sure **Goonberg Terminal** is ticked.

**CurseForge:** Goonberg Terminal (and Goonberg Data) are also on CurseForge, so the CurseForge app can install and update them.

**Automatic updates from GitHub:** in [WowUp](https://wowup.io), choose **Get Addons → Install from URL** and paste `https://github.com/gusnino123/goonberg`. WowUp updates Goonberg whenever a new version is released.

---

## How it works

**1. Scanning.** Open the Auction House and Goonberg opens beside it and scans the whole AH on its own, then again every 15 minutes while the AH stays open. That's as often as Blizzard allows (one full scan per 15 minutes per account). Each scan saves every item's price, quantity and depth, which is what builds the charts. If another addon (like Auctionator) runs the full scan, Goonberg reads the same results instead of missing out.

**2. Everything works away from the AH.** Close the AH and the charts, overview, tooltips and crafting margins keep working from your saved data, anywhere in the world. Prices are as fresh as the last scan, yours or your guild's.

**3. Guild sync.** Every guildmate running Goonberg shares their scans with the rest of the guild over the game's addon channel. It's kept light: it sends nothing unless a guildmate runs Goonberg, and after that only items whose price or quantity changed:
- **Live:** when a guildmate scans, your prices update within minutes wherever you are, and your price alerts can fire from their scan.
- **Catch-up:** when you log in after being away, a guildmate fills in everything they scanned while you were gone, so your charts have no gaps.
- **New installs:** if you have little history, a guildmate sends you up to 21 days of daily prices at login.

Only your own scans are sent, nothing is relayed twice, and price data is only accepted from guildmates (guild messages, or whispered answers from someone on your guild roster or already heard on the guild channel; before the roster loads, other whispers are refused). One item in a guildmate's scan priced over 3x (or under a third of) what you saw in the last 2 days, or listed 5x as much, is skipped; the rest of the scan is kept.

**4. Auctionator import.** If you've used Auctionator, Goonberg adds every day of price history it remembers to your charts at each login, so you start with weeks of history.

**TradeSkillMaster prices (optional).** With TSM installed, tooltips show TSM's market value beside Goonberg's, and crafting uses it for any material or crafted item Goonberg has no recent price for (marked "TSM"). Your own and your guild's scans always come first. TSM's prices are only read from TSM in game: never saved with yours or sent to anyone. `/goon tsm` picks which TSM price (DBMarket by default) or turns it off.

**5. Daily Blizzard prices (optional, US and EU).** With the free **[Goonberg Data](#goonberg-data-daily-prices)** addon installed, tooltips, charts, crafting, loot and what your bags are worth use Blizzard's own auction house data wherever it's newer than your scans. Each item's price is from whichever is newest: your scan, a guildmate's or Blizzard's, and tooltips say which. These prices are never saved with yours or sent to anyone, and nothing over 28 days old is used.

**About "est. sold":** the game doesn't show sales. Goonberg counts units that disappear between two scans close together. Your scans read how long each auction has left, so units that were about to run out are taken as expired, not sold. A dip that's back by the next scan (within 3 hours) is a scan that missed listings, not sales, and isn't counted, and a listing cancelled and reposted between two scans counts nothing. Cancelled listings still count, and so do expiries between guildmates' scans (they don't send time left), so treat it as an upper bound.

**The Goonberg Index** is one number for your market (your region, ruleset and faction, or the neutral AH). It starts at 100 and moves with the average price change of the 25 most-traded trade goods (deep, liquid markets only; no gear), weighted by gold traded, like a stock index. It uses the geometric average, so +25% then -20% lands back where it started instead of drifting up on noise.

**The market price** is the average of the cheapest 15% of units listed, but it stops at a jump: a listing over 1.5x the one before it, and everything above it, isn't counted. So a wall of overpriced listings can't push the price up without anything selling. A wall priced just under that jump still could, so a rise of over 25% has to show in two scans in a row (yours or a guildmate's) before it counts: a wall posted for one scan and pulled doesn't move the price. Drops count at once.

**The AH cut** is 5% at your faction's Auction House and 15% at the neutral one (Booty Bay, Gadgetzan, Everlook). Deals, Resets, crafting, the Lab and tooltips use the cut of the market you're looking at.

**What no addon can know:** WoW doesn't tell addons what actually sold or what anyone wants to buy (there are no buy orders). Every number here comes from listings: what's up for sale and what disappeared between scans. Treat sales figures as upper bounds and profits as "if it sells at that price".

---

## The screens

### Overview
The whole market at a glance.
- Cards: the **Goonberg Index**, est. gold traded, listings on the AH, top gainer and top loser.
- Timeframes: **15m · 1h · 6h · 12h · 24h · 7d**. Every number on the screen follows the one you pick.
- Filters by category (Herbs, Ore & Bars, Cloth, Leather, Enchanting, Trade Goods, Consumables, Gear, Recipes, Other), **Gainers / Losers**, a price range, **Volume** (leave out what sells less than 1, 5, 20 or 50 a day, so a move on something nobody buys doesn't top the list), and a search box.
- Click any column header to sort; click again to flip. Click a row to open its chart; shift-click to link it in chat.

### Deals
Listings in the latest scan you can buy and make money on:
- **Rare:** a seldom-listed item (worth 5g+) showing up at least 20% under its **usual price** (its 60-day median) **and** under the cheapest it typically goes for. See *Rare finds* below.
- **Flip:** cheaper than the item's **market value**: its average over the last 14 days, counting the latest 3 days more (the same idea TradeSkillMaster uses). Buy and relist.
- **Vendor:** cheaper than what an NPC vendor pays for it. Buy it, vendor it: guaranteed profit, no waiting.
- **Disenchant:** gear cheaper than what it disenchants into. Because the value is an estimate, these need a **10%+ margin**, materials priced in the **last day**, and only count as many units as the materials' AH sales cover in **2 days** (more would flood the market: the Units column shows e.g. `20/50` in orange). Their **Volume** is how many items' worth of materials the AH takes a day. Hover for the **likely range** of your profit (disenchanting is luck) and how many of your own disenchants back the odds.

**Gear with random suffixes** ("of the Owl", "of the Monkey"...) is priced suffix by suffix: each full scan keeps every suffix's own listings and daily price. A flip on suffixed gear is judged only against that suffix's usual price (its 14-day median, once it's been listed on 3+ days), shows the suffix in its name, and counts only that suffix's listings. Suffixes Goonberg hasn't seen long enough get no flip, and suffixed gear gets no rare finds. Tooltips show the hovered suffix's own market price ("Market of the Owl"), or say "(any suffix)" when that suffix hasn't been seen yet. Only your own full scans record suffixes; guild sync doesn't carry them.

Each deal shows **Buy at** (the cheapest listing), **Sell for** (what you'd get per item: after the AH cut when you relist on the AH, or the full price from a vendor), **profit per item**, its **7d price** (orange on a flip whose price fell 15%+ this week: maybe a falling price, not a bargain), how many **units** are counted and the **total** profit on them, plus how fast it sells (green when sales are picking up, red when they're slowing). **Hover a column header** for what it means. **Hover a row** for the margin, the full math and the deposit to relist (learned from your own posts: back when it sells, lost if it expires).

**How "Sell for" is worked out** (flips): the relist price starts at the 14-day market value. If the item is falling it's lowered to the last 3 days' price, or to the scan before this one (within 12 hours). If another seller would still be listed below that once you've bought the cheap ones, it goes just under them. Sell for is that price minus the AH cut. The row's hover shows each step and marks the one that applied.

**Risk flags.** Flips, rare finds and resets get an amber **!** after the name when something about the item calls for a closer look (red for an unusual price). Hover the row for each flag and the numbers behind it:
- **Unusual price:** a lone price 4x off the scans around it in the last 14 days, up 100%+ in 7 days, or a 14-day price twice its 60-day one. One or two listings can set a price like that: check the chart. A caution, not proof of anything.
- **Falling:** down 15%+ in 7 days.
- **Volatile:** moves 25%+ from one day to the next.
- **Low volume:** under 1 sold a day, or fewer than 3 listed in all (rare finds aren't flagged for this).
- **Thin history:** under 6 days of prices in the last 60.
- **Old scan** (resets): the listings are from a scan over 6 hours old.

Tick **Hide flagged** under the table to leave flagged rows out.

**Units and Total Profit don't assume everything sells.** Flips and rare finds count at most what the AH buys in **3 days** at the item's est. sales a day (`6/200` in orange: 6 counted of 200 listed). With no sales measured yet every unit is counted and the hover says so; with none seen selling, one is. The hover also shows how long the counted units take to sell and how many days of prices back the value.

Pick a minimum margin of **5%, 10%, 20% or 50%** after the AH cut (5% shows everything worth doing). Set **Volume** (est. sales a day) to 1+, 5+, 20+ or 50+ to skip thin items that are hard to judge and to sell again. Pick a **Category** (Herb, Cooking, Cloth, Metal & Stone, Consumable, Armor...) to see only those: it lists the categories the deals are in, with how many, and is remembered between sessions. Disenchant deals sit under their gear's category (Armor, Weapon), not their materials'. Sort by total, per item, margin or sales. **Click** a deal to search for it on the open Auction House, **right-click** for its chart, hover for the full math.

**Resets** (the Deals tab's second view): thin markets you could buy out and relist higher, found during each full scan from every listing. Goonberg buys (on paper) the listings under 80% of the item's usual price that still pay after the AH cut (the usual price is its 14-day price, or its last 3 days', last day's or last scan's if lower, so a crash doesn't look like a bargain), relists at that price or just under the cheapest listing left, and shows the **cost**, the **est. profit**, and how many **days** they'd take to sell back. Est. profit is what sells back in 7 days at its est. sales a day, after the AH cut, minus the deposits lost relisting the rest each day; units left over count at what you paid. Items with no sales seen show "-". Hover a column header for what it means, a row for the usual price it's judged by, the best case (every unit sells) and the deposit. Limit what you spend and how long you'd wait. Est. sold can still count cancelled listings, and others may relist cheap: only spend what you can hold.

**Arcane Salvager:** WoW Forever's enchanting station gives "more efficient disenchanting", but nobody has published how much. Goonberg measures it: disenchants done at one (noticed from its buff, or `/goon salvager here`) are kept apart from normal ones, and after 20 of them `/goon salvager` shows the boost. Turn on **I disenchant at an Arcane Salvager** in Options and disenchant values use it.

After every live scan you get a pop-up when new deals with a 10%+ margin add up to 5g or more (change it with `/goon deals alert 10`).

Deals are only as fresh as the last scan: someone may have bought them already. Deals from a guildmate's scan know the lowest price but not how many are listed ("1+").

### Rare finds
Rare items (a world-drop epic, a pricey blue, an uncommon recipe) are only listed now and then, so they never build up enough recent history for normal deals. Goonberg judges them over 60 days instead:
- **Usual price:** the median of the item's daily prices over 60 days.
- **Cheapest typical:** the low end it normally hits (cheaper than 90% of its days).
- A listing is a **rare find** when it's at least **20% under the usual price and under the cheapest typical**. That second check matters: an item that swings between 5g and 15g isn't special at 7g; one that's always 9g-11g is.
- Only items worth **5g+**, seen on **3+ separate days**, that are listed on at most half the days the AH was scanned (or usually just a couple at a time).
- **RARE** means solid history (6+ days); **RARE?** means thin (3-5 days). **Orange** means the whole item is trending down (its 14-day price is well under its 60-day one), so it may be cheap because the market is falling.
- Each new rare find gets its own pop-up. Change the rules with `/goon rare 30` (percent), `/goon rare min 10` (gold), `/goon rare days 4`, or turn pop-ups off with `/goon rare off`.

As with every deal, these are listing prices: the game doesn't show what things actually sold for.

### Chart
An interactive chart, TradingView-style:
- **Timeframes** in the chart's top bar: **15M · 1H · 6H · 12H · 1D · 1W · 1M · All**.
- **Crosshair:** move the mouse over the chart for a crosshair with the price on the right axis and the time on the bottom. The **legend** (top left) shows that candle's open, high, low, close, change and est. sold.
- **Zoom:** scroll the mouse wheel to zoom in and out around the cursor. **Pan:** click and drag to look back in time; **Back to now** returns to the present.
- **Styles:** Candles, Line or Area. **MA 7/25:** two moving averages. **Usual price:** shows the item's 60-day usual price and the cheapest it typically goes for.
- **Alerts on the chart:** **right-click** to set a price alert at that level (below the current price = "notify below", above = "notify above"). **Drag** a gold alert line to move it.
- **Draw:** turn on **Draw** in the toolbar and drag to draw a trend line (hold **Shift** to extend it to the right). Each line shows its % change. **Right-click** a line to delete it, **Shift-right-click** to clear them all. Lines are saved per item and stay put as you zoom and pan. Your technical analysis is between you and the market.
- The header's change, high, low and est. sold follow whatever window the chart shows.
- **Market depth** on the right: how many are listed at each price, and where the **wall** is. It's from your last full scan and says so when a guildmate's price is newer. WoW has no buy orders, so it shows sellers only. **Watchlist** on the left (type a name or shift-click an item to add it; right-click to remove). Alerts can also be typed in on the right.

The chart is only as detailed as the scans: zoomed into an hour you'll see a few candles about 15 minutes apart. Candles are built from listing prices, not sales, and a candle after a gap in scans opens at its own first price.

**Price ladder** (Market depth, while the Auction House is open): the depth turns live and tradable for commodities (cloth, herbs, flasks and other stackable goods).
- **Live listings:** every price level, refreshed as you watch. A gold edge marks levels with your own listings.
- **Click a price** to buy everything listed up to it. The game prices the purchase first; the box that opens shows its quote (amber if it's gone up since), and nothing is bought until you press **Buy**. A quote you leave is cancelled after 20 seconds.
- **Right-click a price** to post yours 1c under it (at it, if every listing there is yours), with the item's Quick sell stack size and duration if it has them. A price far under the market price asks for a second right-click.
- Hover a level for what buying up to it costs. Gear is listed one auction at a time, so buy it at the AH itself.

**Profile** (the Chart tab's second view, or `/goon des <item>`): one page per item, like a terminal's description screen.
- **Price:** market, lowest now, 24h and 7d change, usual price, typical low, 14-day market value.
- **Trading:** listed now, sold a day, days to sell what's listed, high and low, average daily move.
- **Week pattern:** how each weekday compares with the week's average, its cheapest and dearest days, and its best weekly flip.
- **Making it:** craft cost and margin, who in the guild crafts it, vendor and disenchant value. **Used in:** recipes you know that take it.
- **You:** what you hold in bags and bank, what it's worth, your alerts.

### Lab (`/goon lab`)
Test trading ideas on past prices, then rank the items they worked on.
- **Weekly flip:** buy on one weekday, sell on another (Mats on Monday, sell on raid night). Pick the days, or leave **Best day** to use each item's own cheapest and dearest weekdays. Best day is tested walk-forward: each week's days are picked from the weeks before it only, then traded that week, so it never grades itself on the weeks it learned from.
- **Buy the dip:** buy when it's 10/20/30% under its 14-day median, list it back at that median, or sell after 3/7/14 days. Dips still held are counted at today's price, losses included.
- **Baskets:** everything, a category (herbs, ore, enchanting, flasks & elixirs, potions...), your watchlist, or the materials your guild's recipes use.
- Each row shows how often it **won**, its **average return** after the AH cut, its **worst** trade, and **profit a week** selling a tenth of a day's estimated sales at a time. Hover for every trade.
- Every sale is counted **3% under the day's price** (you get undercut), after the AH cut, less **one deposit** (a relist after being undercut once). The deposit is learned from your own posts, so it's 0 until you've posted something with Goonberg watching.
- To keep luck out: a result needs to have won 60% of 3+ trades and made 3%+ on average; only steadily listed items count; a day priced by one odd listing is left out. Patterns seen 5+ times come first; **amber** ones were seen 3 or 4 times.
- History is short for now, so treat results as patterns to watch. They firm up every week the guild scans.

### Crafting (`/goon2`)
- **Recipes:** every recipe you know with cost to craft, what it sells for after the AH cut, **profit**, **margin** and how fast it sells. Click a recipe to expand it: each reagent with quantity, price each, where the price came from (AH or vendor) and the line cost, then the total. Filter by profession, show **Profitable only**, sort by profit, margin or sold per day.
- **Overview:** how all your recipes perform: profitable count, median margin, daily profit pool, crafted items you actually sold, a 14-day margin chart, each profession, and which recipes are getting more or less profitable than last week.
- Recipes are learned when you open each profession window once. Vendor prices (vials, thread...) are learned when you open a vendor, so reagents use the cheaper of the vendor and the AH.

### Auctions
Everything you have up, with prices, bids and when each auction ends, even after you leave the AH. **Mail on the way** lists the gold and returned items heading to your mailbox and when they arrive. When one of your auctions sells, chat says how many went and for how much: in place of the game's line, or right after it where the game prints its line straight to chat (`/goon sales off` to stop).

### P&L
A shareable profit card for **Today, 7 days, 30 days or All time**: net profit, ROI (when you flip), sold, bought, the AH cut, your best item and what your bags are worth, with a goblin on a pile of gold. **Share in chat** posts it to your guild; **Screenshot** saves the screen. Trades are read from your AH mail invoices, so open a mailbox to update it.

**Leaderboard** (P&L tab): your guild's traders ranked by profit. It's opt-in: turn it on with `/goon share on`, and guildmates see only your P&L totals (today, 7 and 30 days), nothing else.

### Ledger
A shared ledger for two people who trade together. Link up with **one guildmate** and you both see each other's Auction House purchases and sales in one list: who bought or sold what, how many, the price each and the total. **By item** adds it up per item: what you paid, what your partner paid, what you paid together, what it sold for and the net. The cards at the top sum it for you, your partner and the two of you, and **Settling Up** says who owes whom for an even split (change your share with `/goon partner split 60`). To settle up on some items only, click them on **By item** (or `/goon partner only <item>`): the cards and Settling Up then count just those, and the other rows are faded. **Pause** (on the Ledger tab, or `/goon partner pause`) for the times you aren't working together: trades from the moment you press it are left out on both of your Ledger tabs until either of you presses **Resume**. Gold you trade or mail each other is noted by itself and taken off what Settling Up says is owed.

- **Linking up:** type your guildmate's name on the Ledger tab and press **Link up** (or `/goon partner <name>`). They get the question on their Ledger tab and in chat, and it starts when they accept. You both need Goonberg 0.41 or newer and have to be online for the question.
- **What is sent:** your AH purchases and sales (item, quantity, gold, AH cut, time), only to your partner, by addon whisper. Nothing goes to the guild, and nothing else is sent: not your gold, your bags, your crafts or your vendor sales.
- **Staying current:** trades are exchanged when you're both online: at login, after each mailbox visit, and with **Sync now**. Like the P&L, they come from the AH mail, so open a mailbox.
- **Unlinking** (either of you, any time) removes the other's trades from your saved data and stops the sharing. A link belongs to the character that made it.

Not linked, the tab shows your own purchases and sales.

### Income
Your own books, per character, kept on your computer (nothing is sent to anyone). Four views:

- **Income:** gold in and out by source (quests, loot, vendors, Auction House, mail, player trades, repairs, training, flights) for Today, This week, Last week, 30 days or All time. What the addon can't place goes under **Other**. It counts from the day you install this version.
- **Trades:** every trade with another player, with the gold and items each way, what each side was worth at AH prices, and a rating: **Fair**, **Check** (you gave 20%+ more than you got back, or an item had no AH price) or **Lopsided** (you gave 50%+ more, 10g or over). Hover a row for the items and the reason; right-click it to put that player on your watchlist. A gift to a friend rates Lopsided too: it's arithmetic for you, not a verdict on them.
- **Players:** your private watchlist, each player with a note. Opening a trade with one of them warns you in chat and on screen.
- **Week:** this week and last week (Tuesday to Monday): in, out, net, the biggest sources, and trades to look at. Last week's report prints once at your first login of the week.

**Hover or target a player** you've traded with (or put on your watchlist) to see your dealings with them: trades, gold and worth each way, whether you're ahead or behind, and your note. The game doesn't let addons see other players' gold, so it's only what passed between you two.

### Tooltips
Hover any item (bags, bank, mail, chat links, the AH) to see:
- Market price, **stack value**, lowest buyout now, **7-day change**, est. sold per day
- **Vendor price**, in green when vendoring pays more than the AH
- **Buy cap** and **Buy quantity** on an item you've set a quick-buy cap for: the most you pay each, and the smallest listing the quick-buy key takes (`/goon quantity 20`)
- **Disenchant value** for green, blue and purple gear, in green when disenchanting beats selling. Hold **Shift** to see what it breaks into. It uses each material's last known price and says how old it is when that's over a day. It starts from the WoW Forever disenchanting table, which goes by the item's **required level** (an estimate: the game doesn't tell addons what an item breaks into), and **learns from every disenchant you do**: after 20 of one kind of gear (say level 31-35 green armor) the odds are half yours, after 100 mostly yours.

### Quick sell
A **Quick sell** panel to the left of the Auction House posts your regular items in one click, at the price and stack size you saved, so you don't split stacks or type prices again. To save one, put the item in the AH's Sell slot, set its price each, the quantity per post (your stack size) and the duration, and press **Save** on the panel (or type `/goon sell save Linen Cloth 25s x5`). Then **click its row** to post a stack of that size at that price: the game splits a bigger stack for you, and each click posts one auction (a commodity posts all you have unless you saved a quantity). **Shift + right-click** a row removes it; saving the same item again replaces it. Alt + drag moves the panel.

### Quick search
Under Quick sell, a **Quick search** panel keeps the searches you run all the time. Type a search in the AH's search box (or open an item in the Buy view) and press **Add**; then **click its row** to search the AH for it again. **Shift + right-click** removes one. Alt + drag moves it.

### Minimap button
The gold coin button on your minimap: **click** to open the terminal, **right-click** for your P&L, **drag** to move it. Hover it for the Goonberg Index and when the last scan was.

---

## Commands

Every command starts with `/goon` (or `/goonberg`). Wherever a command takes an `<item>`, you can type the name, shift-click the item into chat, or use its item ID.

### Windows
| Command | What it does |
|---|---|
| `/goon` | Open or close the terminal |
| `/goon overview` | Market overview |
| `/goon deals` | Listings priced under what they're worth |
| `/goon chart <item>` | Price chart for an item |
| `/goon des <item>` | The item's profile page |
| `/goon lab` | Strategy Lab: test trading ideas on past prices |
| `/goon salvager` | The Arcane Salvager's measured disenchanting boost (`on`/`off` to use it for values, `here` if its buff isn't noticed) |
| `/goon2` or `/goon craft` | Crafting profit for your professions |
| `/goon pnl` | Your profit and loss card |
| `/goon ledger` | The ledger you share with a partner |
| `/goon income` | Your gold in and out by source, your trades with players and your player watchlist |
| `/goon report` | This week's gold report in chat (`last` for last week, `off`/`on` for the one at login) |
| `/goon player add <name>: <why>` | Put a player on your watchlist: you're warned when a trade with them opens (`remove <name>`, or nothing to list them) |
| `/goon player stats off` | Hide your dealings with a player on their tooltip and under the target frame (`on` to show) |
| `/goon skin goonberg` / `win95` / `win95dark` / `classic` | The window's look: goonberg.io's terminal (black, amber, IBM Plex Mono), Windows 95 (silver, 3D buttons, navy title bars; light or dark), or the game's own. Shows after a `/reload`; also under Appearance on the Settings tab |

### Scanning and data
| Command | What it does |
|---|---|
| `/goon loot` | Loot tab: dungeon drops worth selling (where, drop chance, AH value, gold per run) |
| `/goon scan` | Full Auction House scan now (the AH must be open; once per 15 minutes) |
| `/goon data` (or `/goon market`) | The daily Blizzard prices: which market, how many items, how old |
| `/goon data off` / `on` | Stop or restart using them |
| `/goon data pvp` (`normal`, `rp`, `rppvp`, `auto`) | Say which ruleset this character is on, only if the game doesn't. You only ever see your own ruleset's prices |
| `/goon data claim` | Use prices saved after Nov 20 (before this was fixed), set aside because they could be from more than one ruleset. Only if all your characters of this faction are on one |
| `/goon import` | Pull price history from Auctionator now |
| `/goon import off` / `on` | Stop or restart the automatic Auctionator import at login |
| `/goon tsm` | TradeSkillMaster prices: on or off, and which one is used |
| `/goon tsm on` / `off` | Use TSM's prices on tooltips and in crafting, or don't |
| `/goon tsm DBMinBuyout` | Use another TSM price source or custom price (`/goon tsm default` for DBMarket) |
| `/goon sync` | Guild sync status: who in your guild runs Goonberg and the last guild scan |
| `/goon sync on` / `off` | Turn guild sync on or off |
| `/goon sync history` | Ask your guild for price history again |
| `/goon sync catchup` | Ask your guild for everything scanned since your last scan |
| `/goon sync scan` | Ask your guild for its newest scan (also done at login) |

### Watchlist and alerts
| Command | What it does |
|---|---|
| `/goon watch <item>` | Add an item to your watchlist |
| `/goon unwatch <item>` | Remove it |
| `/goon alert <item> below <price>` | Alert when the lowest price drops below a price, e.g. `/goon alert Black Lotus below 9g50s` |
| `/goon alert <item> above <price>` | Alert when it rises above a price |
| `/goon alert <item> clear` | Remove an item's alerts |

Prices can be written `3g50s`, `3g 50s 20c`, `75s`, `20c` or just `3.5` (gold).

### Deals
| Command | What it does |
|---|---|
| `/goon deals` | Open the deals tab |
| `/goon deals alert 10` | Pop up when new deals add up to 10g or more (any amount in gold) |
| `/goon deals alert off` / `on` | Turn deal pop-ups off or back on |
| `/goon deals guildalerts on` / `off` | Also pop up after a guildmate's scan, not just your own |

### Rare finds
| Command | What it does |
|---|---|
| `/goon rare` | Show rare finds (and the current rules) |
| `/goon rare 30` | How far under the usual price a rare find must be (percent; default 20) |
| `/goon rare min 10` | Minimum usual price in gold (default 5) |
| `/goon rare days 4` | Minimum separate days seen (default 3) |
| `/goon rare off` / `on` | Turn rare find pop-ups off or on |

### Sharing
| Command | What it does |
|---|---|
| `/goon share` | Share your price history so new players on your market start with charts: copies **only prices** into the small GoonbergShare addon's own file. Log out, zip `WTF\Account\<account>\SavedVariables\GoonbergShare.lua` and drop it into the [Share price history](https://github.com/gusnino123/goonberg/issues/new?template=price-history.yml) form |
| `/goon post <item>` | Post an item's price, weekly change and wall to guild chat |
| `/goon post <item> party` | Same, to `party`, `raid` or `say` |
| `/goon share on` / `off` | Show or hide your P&L totals on your guild's leaderboard (off by default) |
| `/goon partner <guildmate>` | Ask a guildmate to link ledgers: you both see each other's AH purchases and sales on the Ledger tab |
| `/goon partner accept` / `decline` | Answer a guildmate who asked you |
| `/goon partner` | Who you're linked with and how fresh their trades are |
| `/goon partner sync` | Exchange your newest trades now (you both have to be online) |
| `/goon partner split 60` | Your share, in percent, for the "Settling Up" line (50 by default; only on your side) |
| `/goon partner only <item>` | Count only the items you pick in the Ledger totals and Settling Up (again to take one out; `only clear` counts every item; only on your side) |
| `/goon partner pause` / `resume` | Stop counting trades while you aren't working together (from the moment you pause, for both of you), and start again |
| `/goon partner paid 500g` / `got 500g` | Note gold that passed between you outside a trade or mail (those are noted by themselves) |
| `/goon partner payments` | The gold between you two; `payments undo` takes back the last one |
| `/goon partner unlink` | End the link (or take back a question nobody answered) |

### Selling
| Command | What it does |
|---|---|
| `/goon sell Linen Cloth 25s` | Post it now at that price each (`x5` for how many, `short` / `medium` / `long` for the duration). Put it in a macro for one key |
| `/goon sell save` | Save the item in the AH's Sell view, with the price, quantity and duration you set there, to the Quick sell panel |
| `/goon sell save Linen Cloth 25s x5` | Save a preset by name: 25s each, in stacks of 5 |
| `/goon sell Linen Cloth` | Post its saved preset (works in a macro too) |
| `/goon sell list` / `remove <item>` | Your presets; take one off |
| `/goon sell panel on` / `off` / `reset` | Show, hide or re-place the Quick sell panel |
| `/goon ladder` | How to trade from the price ladder (`/goon ladder debug` shows what this client allows) |
| `/goon sales on` / `off` | Chat line when one of your auctions sells |
| `/goon search Rugged Leather` | Search the open AH for it |
| `/goon search add` / `add Rugged Leather` | Keep the AH's search box (or a name you type) on the Quick search panel |
| `/goon search list` / `remove <item>` / `panel on` / `off` / `reset` | Your quick searches; take one off; show, hide or re-place the panel |

### Quick buy
| Command | What it does |
|---|---|
| `/goon quickbuy` | How to set up the quick-buy macro (`/click GoonBuy`) |
| `/goon buycap 1g50s` / `off` | The most you'll pay each for the item open at the AH (or Ctrl-click a deal) |
| `/goon quantity 20` | Skip listings smaller than 20 (`1` takes any size; also `/goon quant`) |
| `/goon quickbuy mode direct` / `popup` | Buy with no popup (default), or through the game's Buy popup |
| `/goon quickbuy sweep on` / `off` | Buy everything at or under your cap in one press (default), or only the cheapest listing |
| `/goon quickbuy debug` | What the key sees right now |
| `/goon log` / `log clear` / `log live` | Diagnostic log of quick buy and auction reads, ready to copy |
| `/goon buypopup move` / `reset` | Choose where the AH's buy popup opens, or put it back |

### Disenchanting
| Command | What it does |
|---|---|
| `/goon de <item>` | What an item disenchants into, the chance of each and what it's worth |
| `/goon de watch` | Add every disenchant material to your watchlist so values stay priced |
| `/goon price <item>` | Every source behind an item's price (scan, guild, Goonberg Data, vendor, TSM), to trace a wrong number. Add `forget vendor` to drop a wrong vendor price |

### Settings
Every on/off option below (and the alert, panel, quick buy, data, casino and diagnostics switches) is also on the **Settings** tab at the bottom of the sidebar. Each one there is the same setting as its command.

| Command | What it does |
|---|---|
| `/goon autoscan on` / `off` | Scan automatically when the AH opens and every 15 minutes while it's open |
| `/goon dock on` / `off` | Open the terminal at the AH when you visit it: beside it, or wherever you last moved it there |
| `/goon sound on` / `off` | Sound when an alert fires |
| `/goon tooltip on` / `off` | Goonberg lines in item tooltips |
| `/goon options` | The Settings tab: every on/off option in one place, with what each does on hover (also Settings in the sidebar) |
| `/goon minimap on` / `off` / `reset` | Show, hide or re-center the minimap button |
| `/goon bank` / `bank on` / `off` / `reset` | Your bank at market prices; show, hide or re-place the bank worth panel on the bank window (Alt + drag moves it) |
| `/goon gold` / `gold forget <name>` | Your gold on every character on the account and the total (also in the window's title bar and the minimap tooltip); forget drops a deleted character |
| `/goon bags` / `bags on` / `off` / `reset` | Your bags at market prices; show, hide or re-place the bags worth panel beside the backpack (Alt + drag moves it) |
| `/goon scale 0.9` | Shrink or grow the whole window (0.5 to 1.5). You can also drag its bottom-right corner |
| `/goon scale reset` | Put the window's size, scale and position back to default |
| `/goon help` | List the commands in game |

---

## Good to know

- **Charts start empty.** Each scan adds a point, so charts fill in over your first days. Guild sync and the Auctionator import fill them much faster.
- **Changes need real history.** A "24h %" is only shown when there's a price from 24 to 48 hours earlier (the same for every timeframe). With shorter history you see "-" rather than a number measured over the wrong period.
- **Troll prices are skipped in history:** a scan that saw 3 or fewer listed at 4x off the scans around it, or a day 4x off the item's median, doesn't count toward charts, market value or usual price. What's listed now always shows.
- **Guildmates' scans that look like another AH's** (far less listed, priced higher) are ignored.
- **Est. sold per day** only counts time actually covered by scans (yours or your guild's) no more than 12 hours apart, so gaps don't drag it down.
- **Alerts only fire on live scans** (yours or a guildmate's), never on catch-up or imported data, which can be out of date.
- **Auctionator is optional.** Goonberg does its own scanning; Auctionator only adds history you already have.
- **TSM is optional too.** TSM keeps one current price per item, not a history, so it fills gaps but doesn't add to charts. Its auction prices come from the TSM desktop app; without it, TSM only knows vendor prices and its own scans.
- Prices are saved per market (region, ruleset and faction; the neutral AH apart), and the P&L per character.

## Feedback

Found a bug or have an idea? [Open an issue](https://github.com/gusnino123/goonberg/issues). If something errors in game, type `/console scriptErrors 1` and include the error text.

## Checking the code (for maintainers)

Two checkers, both run from the repo root (`brew install luacheck lua-language-server`):

```
luacheck .
lua-language-server --check=. --checklevel=Warning
```

- **luacheck** (`.luacheckrc`) catches typos in variable and global names. When you start using a
  WoW function it doesn't know yet, add it to `read_globals` in `.luacheckrc`.
- **Lua language server** (`.luarc.json`) checks the `---@` type annotations: the shared types
  (`GoonbergTerminal`, `GT.Item`, `GT.Deal`, saved data) are described in `Core.lua`, `History.lua`
  and `Deals.lua`. In VS Code, the Lua extension (sumneko.lua) uses the same config; add the
  WoW API extension (ketho.wow-api) for the whole game API.

Neither file ships in the release zip (dotfiles are left out).

## Goonberg Data (daily prices)

**Goonberg Data** is a separate free download with daily prices for every item on every WoW Forever auction house (each ruleset's Alliance, Horde and neutral AH, US and EU), so prices are there without scanning first.

- **Get it** on CurseForge, or as `GoonbergData-<date>.zip` from the [data release](https://github.com/gusnino123/goonberg/releases/tag/data): unzip it into `Interface/AddOns` and restart the game. Update it daily; it stops being used after 28 days.
- **Only your own market is loaded**, the neutral AH's when you first look at it. `/goon data` shows what you have.
- **Only your own ruleset's prices.** The game says which one you're on. If it ever doesn't, set it once for that character: `/goon data normal`, `pvp`, `rp` or `rppvp`.

The prices come from Blizzard Entertainment's Game Data API. They belong to Blizzard and are provided as is, without any warranty, for your own use with Goonberg Terminal; the addon's GPL license covers its code, not this data. Not affiliated with or endorsed by Blizzard Entertainment. [Privacy](PRIVACY.md).

### How it's made (for maintainers)

The "Goonberg Data" workflow (`.github/workflows/prices.yml`) runs `tools/prices.py` every hour: one snapshot of each auction house, boiled down to a price and a quantity per item, with a day's price being the median of its snapshots. Once a day it publishes the zip to the `data` release and to the Goonberg Data CurseForge project, one load-on-demand folder per market. `Pack.lua` reads it in game.

It needs, in the repository's Settings > Secrets and variables > Actions:

| Name | Kind | What |
|---|---|---|
| `BLIZZARD_CLIENT_ID`, `BLIZZARD_CLIENT_SECRET` | secrets | a free API client from https://develop.battle.net/access/clients (without them the workflow does nothing) |
| `CF_API_KEY` | secret | the CurseForge API token (already used for the addon) |
| `CF_DATA_PROJECT_ID` | variable | the Goonberg Data CurseForge project's id (listing text: `tools/curseforge/data-listing.md`) |
| `CF_SLUG`, `CF_DATA_SLUG` | variables | the two projects' CurseForge slugs, so each lists the other (optional) |
| `GOONBERG_REGIONS` | variable | regions to read, default `us,eu`; `kr` and `tw` work too (optional) |

- **Try it first:** run the workflow by hand with **keep_zip** ticked and unzip the result from the run's page into `Interface/AddOns`.
- **Publish straight away:** run it by hand with **publish** ticked.
- **Hourly for real:** GitHub's own schedule runs late. An outside timer can start the workflow instead, with a token that can only run this repository's workflows (`POST /repos/<owner>/<repo>/actions/workflows/prices.yml/dispatches` with `{"ref":"main"}`).

### The goonberg.io feed (for maintainers)

Every hour the workflow also runs `tools/prices.py site`, which writes a small JSON feed for the goonberg.io website, and uploads it to a public Cloudflare R2 bucket:

- `v1/markets.json`: every market with fresh data (key such as `us-normal-horde` or `us-pvp-neutral`, label, last update) and the Blizzard credit line.
- `v1/market/<key>.json`: that market's top 300 items by gold listed (price x quantity), plus up to 50 big 24-hour movers. Price, lowest price, quantity and the 1-hour, 24-hour and 7-day change. `usual` is the item's usual price (the median of its last week of 6-hour prices that had 5 or more listed) and `outlier` is true when the price now is over 10x away from it: a troll auction, or a few cheap stragglers selling out under a wall. No change is worked out from or to an outlier, and it ranks by its usual price. The once-a-day prices kept until 2 December 2026 (an older rule, often far under the 6-hour prices since) aren't used for changes or the usual price. A change is only given when it measures the market: 5 or more listed then and now (one troll auction would otherwise read as +80,000%). There is no cap on the size of a move: most moves over threefold hold at the new price. Anything that can't be worked out honestly is `null`: names, categories, sales and gold traded (Blizzard's auction data has no names, item classes or sales).
- The **Goonberg Index**, worked out the way the addon does: from 100, each 6-hour step moves it by the weighted geometric mean of the price changes of the 25 busiest items (20+ listed in both slots, each move capped at -20%/+25%). The addon weighs by gold sold; Blizzard's data has no sales, so the feed weighs by gold listed in both slots (at most 10% each). It needs 8 slots of history.
- **Backfill:** for the days before Blizzard's data starts, a market's history comes from the addon's seed (`Addons/GoonbergTerminal_Seed/Data.lua`, players' own scans, one price a day), so its 7-day changes and index work from day one. It's only used in the feed's files, never saved with Blizzard's history, and the market file says so in `backfill` (`source`, and `until`: when Blizzard's data takes over). Markets without seed data have `backfill: null`.

The market files go up first and `markets.json` last; files of markets that are gone are deleted. Without the settings below the step does nothing.

| Name | Kind | What |
|---|---|---|
| `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY` | secrets | an R2 API token with **Object Read & Write** on the bucket only (R2 > Manage API tokens) |
| `R2_ACCOUNT_ID` | variable | your Cloudflare account id (R2's overview page) |
| `R2_BUCKET` | variable | the bucket's name, default `goonberg-data` (optional) |

Setting up the bucket in the Cloudflare dashboard (R2 > the bucket > Settings):

1. **Make it public through a custom domain:** Custom Domains > Connect Domain > `data.goonberg.io` (the zone must be on the same Cloudflare account). Leave the `r2.dev` address off.
2. **CORS policy**, so the site can read it:
   ```json
   [{"AllowedOrigins": ["https://goonberg.io", "https://www.goonberg.io", "http://localhost:8792"], "AllowedMethods": ["GET", "HEAD"], "AllowedHeaders": ["*"], "MaxAgeSeconds": 3600}]
   ```
3. **Lifecycle rules:** delete objects 7 days after upload, and abort unfinished multipart uploads after 1 day. Every live file is uploaded again each hour, so this only removes a feed that stopped being updated, well inside Blizzard's 30 days.

The site then reads `https://data.goonberg.io/v1/markets.json` and the market files it lists. Each file is cached for at most a minute.

### Blizzard's rules (for maintainers)

Read the [API terms](https://www.blizzard.com/en-us/legal/a2989b50-5f16-43b1-abec-2ae17cc09dd6) before turning it on. What the code does about them:

- **Kept 30 days at most:** 21 days are collected and shipped, 28 is the addon's own limit. The history sits in the Actions cache (gone a week after its last use), never in the repository. A `data` release that isn't replaced for a week is deleted. The site feed holds only the latest snapshot and price changes from up to 7 days back, and the bucket's lifecycle rule deletes any file not replaced for a week.
- **Only passed to players, for free, through the addon and the goonberg.io website:** nothing from Blizzard goes into SavedVariables, the ledger, guild sync or chat. The website shows it to anyone, with no sign-in, ads or paid tier, and offers no bulk download beyond the feed it reads.
- **Credited:** in the download, its notes, the listings, `/goon data` and the feed's `credit` field.
- **Well under the request limit:** about 50 requests an hour of 36,000.

What you have to do:

- **Register the API client truthfully** (a free price addon; privacy policy: `PRIVACY.md`). Keep the secret out of files, chat and issues. If it leaks, replace it and tell Blizzard within 24 hours.
- **Keep it free:** no CurseForge reward points, ads, donations or paid tiers on Goonberg Data or on the website's price pages.
- **The website must show the credit line** wherever it shows these prices: "Auction data from Blizzard Entertainment's Game Data API" (the feed's `credit` field), plus "Not affiliated with or endorsed by Blizzard Entertainment."
- **On CurseForge, archive data files as they get old** (30 days at most). The upload API can't do that.
- **No Blizzard names or logos** in the project's name, address or logo.
- **When you stop, or Blizzard ends your access:** delete the two Blizzard secrets, the `data` release, the `prices-` caches (Actions > Caches), the CurseForge files and everything in the R2 bucket. GitHub also turns off schedules after 60 days without a commit, and then nothing above happens by itself.

## Shared price history (for maintainers)

New installs can start with price history that ships with the addon in `Addons/GoonbergTerminal_Seed/Data.lua`.
To build it, log out of WoW and run:

```
python tools/build_seed.py "C:/Program Files (x86)/World of Warcraft/_forever_/WTF/Account/<ACCOUNT>/SavedVariables/GoonbergTerminal.lua"
```

Pass everyone's files at once to combine them. They're matched by market (region, ruleset and
faction), so rulesets never mix; days imported from Auctionator and prices far off the usual are
left out, and a scan several people share counts once. Only daily prices and quantities are written;
character names, P&L, alerts and settings are never copied. Commit `Addons/GoonbergTerminal_Seed/Data.lua`, never the
SavedVariables file itself.

## Gear and Consumes tabs

- **Gear** (`/goon gear`): items your character can wear that are priced on the Auction House or drop in a dungeon, grouped by slot. With [Pawn](https://www.curseforge.com/wow/addons/pawn) installed each slot is ordered by Pawn's upgrade %; without it, by a rough stat score for your class. Look up to 10 levels ahead, or search by name, slot or boss. Prices are the last seen (their age is shown), not live. The first open loads item details from the game and can take a while; they're saved after that.
- **Consumes** (`/goon consumes`): a hand-ranked list per role (Classic's consumables), with what's in your bags and the AH price.

## Loot tab

Dungeon drops you can sell on the AH (Bind on Equip and unbound items only): where they drop,
how often and what they're worth, plus what a full dungeon run is worth on average.

The loot tables ship with the addon (`Loot/Data.lua`): 29 dungeons with their bosses, rare spawns,
chests and trash drops, and their drop chances (trash chances are per mob), from Dungeon Codex and the
foreverchanges.pro data it carries (see Credits). Goonberg keeps refining the chances from real kills:
every boss corpse looted in a dungeon is one kill and its green-or-better drops are counted, and a
listed chance weighs as much as 20 kills, so your own data takes over as it builds up. With guild sync on, guildmates' kills are shared (one short message per boss
kill), and each kill counts once however many people looted it. Dungeons, bosses and any loot
listed in the in-game Adventure Guide appear before anyone has seen them drop.

- **Twink gear:** Bind on Equip gear for the 19/29/39/49 brackets that sells for at least 5g / 10g / 15g / 25g
  (or is among the priciest drops for its bracket).
- **Rare drops:** 5% or less over 20+ kills and worth 5g+, or any epic with an AH price.

## Credits and license

Goonberg Terminal is free software under the **GNU General Public License v2** (see `LICENSE`).

Dungeon loot tables (`Loot/Data.lua`, built by `tools/build_loot.py`) come from
[Dungeon Codex](https://github.com/dldvlpr-addons-wow/dungeonCodex) (GPL-2.0), whose boss loot
lists come from [AtlasLootClassic](https://github.com/Hoizame/AtlasLootClassic) (GPL-2.0) and whose
WoW Forever drop chances and new items come from [foreverchanges.pro](https://foreverchanges.pro).
Thank you to all of them. To refresh the tables, fetch the full Dungeon Codex commit already pinned
by the generator. It verifies the checkout revision and parses the Lua tables without executing
supplier code:

```
export DUNGEON_CODEX_COMMIT="8118ef220e7e9dbb4fd3aa923a579ae3bec81d67"
export DUNGEON_CODEX_DIR="$(mktemp -d)"
git init "$DUNGEON_CODEX_DIR"
git -C "$DUNGEON_CODEX_DIR" remote add origin https://github.com/dldvlpr-addons-wow/dungeonCodex
git -C "$DUNGEON_CODEX_DIR" fetch --depth 1 origin "$DUNGEON_CODEX_COMMIT"
git -C "$DUNGEON_CODEX_DIR" checkout --detach FETCH_HEAD
python tools/build_loot.py "$DUNGEON_CODEX_DIR"
```

To update the data source, review another full commit ID and pass it as the optional second argument.
