# Goonberg Terminal

## Unreleased

- **New on the Chart: a buys and listings bar.** Under the stats, for whatever window the chart shows: Volume (gold bought plus gold newly listed), Buys in green (units bought and their gold, each at the price before it sold) and Listings in red (units newly listed and their gold), with a bar split by the two, and the change. Buys are Est. sold. Listings are what a scan found on top of what was left, so an expiry at the same scan hides as many: read them as a floor. Hover a column for what it counts.
- **New: several named watchlists, and codes to share them** (by Shep). The Chart tab's side panel has a picker for the list you're viewing, with **New**, **Rename**, **Delete**, **Share** and **Import** under it. The watchlist you had becomes a list called "Watchlist".
  - The add box, the **Watch** button and `/goon watch <item>` add to the list you're viewing. Right-click a row (or Watch off) takes the item off that list only; it stops being watched, with its alerts, when it's on no other list, and chat says so. `/goon unwatch <item>` takes it off every list.
  - **Share** shows a list as a code to copy (up to 1,000 items); **Import** adds a pasted code as a new list (a name you already use gets " (2)"). A code that's cut off, changed or from a newer version is refused and adds nothing.
  - `/goon watch export [<list>]` opens the Share box with the code selected, since chat text can't be copied. `/goon watch import <code>` works for short codes; a chat line holds 255 characters (about 55 items), so longer ones go in the Import box.
  - A list's name is up to 32 letters. Two saved copies of your data merged at login join their lists by name; a copy from before named lists keeps its items on "Watchlist".

## 0.70.0 - GoonbergLooter, classic disenchant tables, a faster Goon Jackpot

- **New: GoonbergLooter.** A built-in farming overlay (like MoneyLooter) powered by Goonberg's own Auction House prices (usual worth, current market price, random-suffix prices, or vendor fallback). Tracks raw gold, looted items, session duration, and gold per hour across reloads, with a collapsible item list and a safe **Sell Greys** vendor button (12 stacks per click). Off by default: toggle with `/goon looter` or under **Settings > Panels > GoonbergLooter**.
- **GoonbergLooter: count gear at the higher of its disenchant value and vendor price.** A new setting, **Least an item is worth** (Settings > Panels > GoonbergLooter, or `/goon looter floor vendor|disenchant`), picks what gear is never valued below: its vendor price (as before, the default), or the higher of that and what it's expected to disenchant into at Goonberg's prices (less the AH cut when that's on). That's what soulbound greens and blues, and gear with no AH price yet, are counted at. Hover an item to see which one it got.
- **Disenchant values use the game's own disenchant tables for classic gear.** Which materials a classic weapon or piece of armor gives, how often and how many now come from the classic disenchant tables (the cMaNGOS classic-db, 6,648 items). These go by item level, not required level, and treat shields and off-hand items as weapons (more essence, less dust). Epics of item level 40-55 give 2-4 shards, not 1. WoW Forever's own new items keep the WoW Forever guide's table. What you learn from your own disenchants still moves the numbers. Disenchants recorded before this update count only for WoW Forever's own items.
- **The Goon Jackpot grows three times as fast: 3% of every bet goes into the pot (was 1%).** To pay for it the line pays come down a little: three Copper Ore pay 4 (was 5), Thorium Ore 8 (was 9), Arcanite Bar 13 (was 15) and Black Lotus 25 (was 30) times the bet per line. Goon Slots pays back about 98% in the long run (95% from the reels, the rest through the jackpot), down from about 99%.
- **The Goon Jackpot pays against your own average bet, not a fixed 100.** Five Black Lotus win the pot times your bet divided by your average bet since the pot was last won (counting that spin, and never less than 100). Bet what you usually bet and you win the pot; bet ten times that and you win ten pots; a 10 bet still wins a tenth. Before, someone always betting 10,000 won the pot their own bets had grown a hundred times over.
  Everyone on your realm needs this version to see the same pot: older versions don't believe a share growing this fast.
- **Goon Slots: the most you can bet is 10,000.** A typed bet over 10,000 becomes 10,000, and Max bets 10,000 (or every chip you have, if that's less).
- **New: Darkmoon ticket prizes.** On the Darkmoon tab, **Tickets** switches the bottom table to what Gelvas Grimegate gives for prize tickets (the Darkmoon Flower to the Orb and Amulet of the Darkmoon, 10 in all): the tickets each takes, the cheapest set of turn-ins that earns them at AH prices (the level 40 turn-ins as often as it takes, the others once a visit, worked out exactly, not just tickets times the best rate), the prize's own AH price, and the cheaper of the two. Hover a prize for the turn-ins and what each costs.
- **Goblin Market admins can be a two-word character name.** An admin entry like "Claude Sub" has to match both words (WoW Forever writes it "Claude Sub" or "Claude-Sub"), so a different Claude can't hand out Goon Chips; one-word admins still match on any realm.

## 0.69.1 - Looking for Group filters can be closed

- **The Looking for Group filters can be closed.** The filters window beside Looking for Group has an X now. Closed, it leaves a small Filters button against the window's edge that opens it again, and it stays closed the next time you open Looking for Group until you do. Filters you ticked still narrow the list while it's closed: the button says "Filters (on)" then.

## 0.69.0 - P&L and money math fixes, mail between your characters

Fixes from a full audit of the money math and of what the addon costs your frame rate.

- **Fixed: the P&L writing off things you still have.** Four ways a purchase became a loss while it was still yours: gear with a random suffix ("of the Owl") in your bags, bank or on the AH; the rest of a stack that sold in part while you were away from the AH; auctions that ended while you were offline more than 3 days; and anything put in the bank just as you closed it (when that happens, nothing is written off until you open the bank again). Write-offs already in your ledger stay as they are.
- **Fixed: things you bought and mailed to another of your characters were a loss.** The sender wrote them off at full cost and the recipient's sale counted as Farming, so a bank alt that buys for your main showed a huge Flipping loss. Now they move to the recipient with what they cost: the sender shows "Sent to <name>" (no loss, no gold), and a sale on the recipient is a flip against that cost. The Flipping panel adds "sent to your characters" when it fits (always in its tooltip), and Positions show Sent and Received steps. Type the character's whole name, or its first name when only one of your other characters has it. For an hour after the mail, the P&L check won't write those goods off on the recipient. Mails sent before this update stay as they were.
- **P&L card: "Written off" comes first on the Flipping panel and is never cut off.** The panel's tooltip lists written off, used yourself and holding.
- **Fixed in the P&L:** a second identical AH mail more than 30 seconds after one already collected is booked (within 30 seconds it can still be missed); the deposit of an auction that runs out counts as lost, like a cancelled one's; Positions' realized P&L takes off lost deposits, so it matches the Summary's Flipping.
- **Fixed: identical AH sales or purchases counted more than once.** Several identical stacks that sold minutes apart, collected from the top of the mailbox, added phantom sales (6 sales gave up to 13 entries) or phantom purchases. Each mail is counted once now, however the mailbox is read and collected. Entries already in your P&L are not changed: a duplicate can't be told from a real identical sale.
- **Fixed: invoices collected the moment the mailbox opens were missed.** The mailbox is read as soon as it loads and each time a mail's money or items are taken, so Open All or a mail addon can't take an invoice before it is counted.
- **Fixed: an auction that ended or sold while you were away was written off** when you visited the AH before the mailbox, and its sale then counted as Farming. It waits as on its way back by mail until a mailbox is opened, and a deposit the AH kept counts once.
- **Fixed: writing off something crafted from your own materials** counted their market value as gold lost. Their value goes back to Farming, as it does when the craft sells, so the total is the gold really lost.
- **Fixed in the P&L:** lots mailed to your other characters keep each lot's own cost; a deposit lost on something farmed counts against Farming; Positions show lost deposits, don't count write-offs as sales, show "?" instead of 0c for holdings with no price, and price gear with a random suffix; disenchanting something farmed no longer books the next bought item used as disenchanted; saved craft, disenchant and trade prices come from your faction's AH, not the market on screen; a part bought, part farmed sale counts once on the guild board, and a guildmate's out-of-range totals are ignored.
- **Fixed: trades.** Someone sharing your partner's first name is no longer taken for your partner; two identical gold mails from your partner both count; a trade's tooltip shows its items at their price when you traded (trades from before this update say they show today's).
- **Income:** gold that lands a moment after the AH, a trainer or a vendor closes is filed under it instead of Other. Days are numbered by their date; if your clock is east of UTC+12, days already saved show one day earlier.
- **Fixed in Net Worth:** a position with no price shows as unpriced, with its cost, instead of as a loss of all it cost; the chart keeps a point about every hour you play, not one per session; Holdings values auctions at their own auction house's price and cut, like Characters. An item's tooltip matches its Worth column, and crafts from free materials count as farmed in the gains breakdown.
- **Fixed: Est. sold missed small sales.** A small drop followed within 3 hours by another scan at the lower stock counted as a scan that missed listings, so deep, steady markets showed next to nothing sold. It counts as a sale now; a dip only doesn't count when the units that left came back. Expect higher Volume on herbs, ore and cloth.
- **Fixed: Est. sold changing after the fact.** Thinning history older than 2 days turned dips that had come back into sales, and a guildmate's catch-up worked every scan's sales out again from bare quantities. Old points keep the sales they had. A sold-out moment or a troll listing no longer becomes that hour's or day's price.
- **Fixed: with Goonberg Data, sold a day was up to 28 times too low** on the tooltip, Resets, Lab, Crafting and Disenchant (the pack's daily points counted as time you watched the market). Every screen agrees with Deals now.
- **Changed: an item that sells out all at once counts only its cheapest price level as sold**, and a flip's buyers check ignores sell-outs, so posting and cancelling can't fake buyers.
- **Fixed: the Goonberg Index.** A guildmate's scan only carries what changed, so two items up 20% moved the index 20%; the rest now count as unchanged. Its change over a timeframe shows "-" until it has a level from that long ago (a 2-day-old index showed its whole move as the 7-day change).
- **Fixed: market value from troll listings.** Two troll prices around one real one made a market value out of that one. An Auctionator price newer than your last scan is now what changes and "stale" are measured from.
- **Deals: a flip's or rare find's relist price goes under every cheaper listing you don't buy** (those left by Min margin or the sales cap too), and profit, margin and units come from that price. When a scan's 10 kept price levels don't hold everything listed, a flip no longer assumes nothing is listed above them, which removes some flips; "Listed in total" counts everything listed.
- **Deals: rare finds** no longer hide a vendor or disenchant deal that pays more, follow Min margin, need 1s of profit, need buyers when the item is listed most days, and are flagged when none sold in a week. Their pop-up shows the relist price and margin, once.
- **Deals: gear flips judged per suffix** need buyers, use that suffix's recent price when it's lower, take their risk flags from that suffix's own days, count only that suffix's share of sales, and pop up once per suffix.
- **Resets:** buying stops before listings that lose money after the cut; a crash at the last scan or over the last day is no reset; Unusual price can flag a reset; measured zero sales reads "none sold in 7 days".
- **Lab:** a strategy that lost gold on average isn't ranked, and switching market mid-test drops the test.
- **Guild sync:** a guildmate's line whose lowest price is far off its market price is skipped (a 1-copper "lowest" made a 949,900% flip), and catch-up or history points far off your own prices for those days are dropped.
- **Fixed: the 15-minute heat map** halved real moves and showed items with no recent scan as +0.0%.
- **Fixed: the Overview's order.** Moves a hair apart could swap (10.0% above 10.1%), and three near-equal values could drop a row. Rows sort exactly by the column, then item number.
- **Arbitrage:** no route where none are listed on the buying side or where buyers aren't confirmed on the selling side; buyers are counted like sales elsewhere; Units, Net and Capital count only units that earn your Min margin; Capital includes the deposit.
- **Fixed: Arbitrage showed routes to markets where nothing sold.** A seller posting and pulling stock, or one seller selling out, read as buyers. A route needs measured sales there, or listings going in Goonberg Data where sales can't be measured; and there is none from a market Goonberg Data's newer count says has none listed.
- **Darkmoon and Crates:** an AH price counts for a week, and what you'd buy only while some are listed; the tooltip says why a price is missing.
- **Fixed: Crates and Darkmoon turn-ins priced a bundle at the market price times the quantity.** They cost what buying that many off the latest scan's listings costs (45 Gold Power Cores over 2 at 10s and 50 at 50s: 21g 70s, not 4g 50s). A fill with fewer listed than it takes says "not enough listed" and is never the crate's cheapest fill. A Darkmoon deck sells for no more than its usual price, so one deck listed at ten times that isn't profit. An imported price a full scan since didn't see counts as none listed.
- **Loot:** a drop with no listed chance starts from 5% and needs 5 kills before it counts; rare spawns get their own line, out of the per-run worth; drops are valued at their usual price; prices over two weeks old are greyed and left out.
- **Fixed in Loot:** an item counts once per corpse and a chance is never over 100% (a guildmate's kill could list one item 64 times); prices over two weeks old set no "Most valuable drop", Twink or Rare drop tag; bosses of the same name in different dungeons keep their own kills.
- **Tooltip:** the green "pays the most" line can't be won by one troll listing; "Lowest now: none listed" shows only on a real sell-out; imported prices name their source; sold a day under 10 shows a decimal.
- **Profile:** the crafting margin matches the Crafting tab, Worth is the usual price, and a losing weekly flip isn't shown as the best.
- **Alerts** set while the neutral AH is on screen watch your faction's AH (and say so) instead of going off at the next scan. `/goon post` names a wall only from the latest scan.
- **Crafting:** a reagent's cost walks listings only from the scan its price came from. The overview's "7 days ago" skips troll prices, and Profit Now is the same market-price profit Change is measured from (the cheapest-listings profit is in the row's tooltip). Sorted by cost, recipes and decks with unpriced reagents or cards go last, and Volume shows 0.4 a day as 0.4.
- **Quick buy** never confirms a purchase that comes to more than the total it showed you, ignores a price quote that can't be for its purchase, shows READY only when the key would buy, and waits while the Ladder is buying (and the Ladder while quick buy is).
- **Fixed: Quick Sell read only the last part of a spaced price after an item link.** `/goon sell [Dreamfoil] 12g 50s` posted at 50s; it posts at 12g 50s. A link with other words next to it is refused and nothing is posted. `/goon sell save` and `/goon buycap` read prices the same way, and `x0` is refused.
- **Fixed: Quick Sell and the Ladder's right-click could post the wrong random suffix.** They posted whichever copy came first in your bags. A linked item, or the Ladder's gear view, posts that suffix; with two suffixes in your bags and nothing saying which, nothing is posted.
- **Fixed: Quick buy could confirm a quote that arrived long after your press.** A quote more than 3.5 seconds after the press, or while a Buy window is open, is never confirmed by the key. A lowered cap counts at once, `/goon buycap` drops a purchase in flight, and in popup mode only a popup the key set up is confirmed. An old purchase no longer blocks the Ladder.
- **Quick buy and sell:** presets posted at the neutral AH get the low-price check; chat lines show gold, silver and copper in full; the Ladder's Buy box shows the average price each; the setting and the "blocked" message say that gear is bought on the press in both modes.
- **Deposit estimates** are remembered per auction house and duration, and read "unknown" until the item's vendor price loads.
- **Faster, with the same numbers.** The heat map values a few hundred items once per scan instead of every item on every draw and resize. Guild sync (answering a login, sending and saving scans) and the end of a scan run over several frames and no longer unpack every price history. Asking a price with Goonberg Data doesn't unpack the item's history. The first open of the window draws the Overview once and builds only the list rows it shows. Nothing redraws while the window is closed. Bags, Quick sell, the Ledger tab, Crafting's overview, Arbitrage, Resets, the Lab's coverage, gear ladders with many pages, the Auctionator import and the Adventure Guide read all do less at once, and less in combat. The AH popup watcher sleeps away from the AH.
- **Fixed: logging out saved held items' price histories unpacked**, and valued items first seen that session without their history.

## 0.68.1 - Net Worth gold fixed, Volume filter

- **New: a Volume filter on the Overview.** Sorted by % move, the top of the list used to fill with items nobody buys: one odd listing puts something up 4,000% with nothing sold. Pick 1+, 5+, 20+ or 50+ beside the price range and only items with at least that many estimated sales a day (over the last 7 days) stay, in the table, the heat map and the Top Gainer and Top Loser cards. Items whose sales haven't been measured yet are left out too. Your pick is kept between sessions. It's the filter the Deals tab had as Sold/day: that one is called Volume now too, and so is the Sold/Day column on Deals, Resets, Crafting and the Lab (still est. sales a day).
- **Fixed: Net Worth showing 0 gold for your other characters.** Logging out saved the character you were on with no gold (the game already says 0 at that moment), so after switching, every other character showed 0 with "gold last seen" a minute ago. A character's gold is now kept through logout, and characters already left at 0 get their gold back at your next login. Net worth points saved while it was wrong stay as they are on the chart.
- **Fixed: Net Worth missing the gold of characters you haven't played lately.** A character Net Worth hadn't saved gold for (last played before Net Worth came in, or only known from its bank or auctions) showed no gold, and characters you haven't logged into since then weren't listed at all. Both now take the gold from your gold list, matched to this realm and faction, so an alt with the same name on another realm isn't mixed in. Log into a character once and its own figure takes over.

## 0.68.0 - Looking for Group filters, Settings in categories

- **Looking for Group filters.** A small window beside the game's Looking for Group window (Browse): tick any roles (Tank, Healer, DPS) and classes, several at once, and the list shows only the listings that fit. Roles: players listed alone who'll play one of them, and groups that still have room for one. Classes: players of those classes, and groups with one in them. Tick both and a listing has to fit both. Players or groups can be hidden too. Your own listing always shows. The picks are kept between sessions; Clear resets them. Settings > Extras turns it off. (The game doesn't say which spec anyone plays, so there's no spec filter.)
- **Live listings for gear** (#28, by Tox616). The Chart's Market Depth now loads live listings for gear and other non-stackable items, where it used to sit on "Loading live listings...". Buying from the list is still for stackable goods only: gear says to buy at the Auction House. Its searches follow the same rule as the rest: none while another addon is searching.
- **Fixed: windows jumping when restored on ultrawide screens** (#37, by jakobdylanc). With a centred or scaled UI, the main window, the bank and bag value panels and the casino no longer shift each time they are reopened or rescaled.
- **New: keep something you bought.** Bought gear to wear, or goods to use, and it sits under Positions as if it were waiting to be sold? Right-click it there (or `/goon pnl use <item> [count]`) and it leaves your open positions without counting as a loss. Right-click its "kept for yourself" line to undo. Bought gear you put on while the mailbox or Auction House is still open is now noticed too.
- **Recipes know what vendors charge.** Materials a vendor sells (threads, vials, flux, coal, dyes, bleach, salt, spices and the like, 36 of them) are priced at the vendor when that is cheaper than the Auction House, even before you have opened that vendor. Open the vendor once and Goonberg uses the price you really pay. Hover a material to see both prices. `/goon price <item> forget vendor` drops the vendor price for an item.
- **The dealings panel under the target frame can be moved or turned off.** Alt + drag it anywhere; it stays there, away from other unit frame add-ons. Settings > Panels has a switch for it, and one for the dealings altogether. `/goon player target off`, `on` or `reset` (back under the target frame) do the same.
- **Settings, in categories.** The Settings tab is now a row of categories across the top (General, Tooltips, Auction House, Alerts, Panels, Data, Extras), each one a page that fits without scrolling, so it stays easy to find things as options are added. A search box at the end of the row looks through all of them: type "popup", "guild" or a slash command and the options that match are listed under their category, ready to set. It opens on the category you last had open, and on a narrow window the categories that don't fit go into a "More" menu. An option that does nothing while another is off is dimmed (the tooltip lines with tooltips off, buying everything under the cap outside direct mode, pop-ups after a guildmate's scan with Deal pop-ups off), and an option for an add-on you don't have says "Not installed" beside it. Two new buttons: **Reset panel positions** (General) puts everything of Goonberg's you've dragged back where it started (worth panels, Quick sell and Quick search, the panel under the target frame, AH popups, the casino, the minimap button), and **Move the AH buy popup** (Auction House) opens the box you drag to where the Buy popup should open. A button says what it did beside it for a moment.
- **Fixed:** Rare find pop-ups went quiet when Deal pop-ups were switched off, though each has its own switch; the bank worth panel now shows at once when switched on with the bank open.
- **Less lag at login and in crowded places.** Guild sharing no longer opens every item's saved price history fifteen seconds after login and each time a guildmate asks what you have (since 0.66.0). Auctionator's history is read again only for items it has new days for. The Adventure Guide's loot is read once a week, and after a game patch, rather than at every login. Open positions are recounted at login only, not after every loading screen. Goonberg no longer reads every line of the combat log window.
- **Fixed: gear listings.** A piece of gear that sold out kept showing its old listings, Goonberg's own gear searches could be taken for another add-on's and hold its searches back, and another add-on refreshing a gear search went unnoticed.
- **Fixed:** the casino window shifting after being dragged on a centred or scaled UI; the Loot tab breaking on a guildmate's kill that came without a boss or instance name; a guildmate's scan with a price or amount of zero being taken in; a scan not updating an item while an old Auctionator import sat ahead of it (players east of UTC); and deal pop-ups for the market you had just left after switching markets.

## 0.67.1 - Overview opens smoother

- **Overview opens without a hitch.** Its first build looked up the name of every item (ten thousand of them) in one frame; names are now looked up only for the rows on screen, or to search. The worst frame opening it about halves, and its rows are sorted on the frame after the build finishes rather than in the same one.
- Removed a leftover unused helper (Arbitrage).

## 0.67.0 - Waylaid Crates, slots at 99%

- **Market prices ignore bait listings.** A few units posted far under an item's usual price (to be sniped, or to drag the price down) no longer set its market price when the market goes on at the usual price above them: the price comes from the listings above. Bait: fewer units than the cheapest 15% the price is made from, more than 1.5x under the item's price over the last 3 days, with the listings above near that price. A wall of overpriced listings still can't push a price up, and a real drop (most of the market at the new price) still shows. Takes effect from each item's next scan.
- **New: sealed crates turn themselves in.** Talk to a Durotar Supply and Logistics or Azeroth Commerce Authority officer and every sealed crate you carry is handed in for its Merchant's Favor, one after another: the "A Sealed Crate" quest is picked, accepted, completed and its reward taken. Hold Shift while you talk to do it yourself; Settings > Waylaid Crates turns it off.
- **New: Crates tab under Opportunities.** Every Waylaid Crate (30 of them, Apprentice to Artisan): what the crate costs on the AH, the cheapest bundle that fills it, the two together, and what that comes to for each Merchant's Favor the sealed crate turns in for (5, 10, 15 or 20 by tier; crafted-goods crates, the green Fabrics, Ingots and Parts ones, double). Cheapest Favor first. Click any row (a crate or a fill) to find it on the AH. The +/- (or a right-click) opens a crate: a row for each bundle that fills it (how many, the price each and for all of them), the crate with that bundle, and the cost per Favor that way, the cheapest marked; Expand all opens them all. **Show** picks a profession instead (Alchemy, Blacksmithing, Cooking, Enchanting, Engineering, Leatherworking, Tailoring, or the other merchant goods): every recipe and item the Waylaid merchants sell for it (334 in all), its skill and price in Favor, that Favor at what it costs through the cheapest crate right now, its AH price, and the expected cost of getting it, the cheaper of the two.
- **Goon Slots pays back more: about 99%, up from 95%.** Three in a row of Copper Ore now pays 5 (was 4), Linen Cloth 6 (was 5) and Black Lotus 30 (was 25), times the bet per line, and free spins double them as before. The reels return 98.8% of bets (worked out over every stop of the reels), and the jackpot adds the rest, more as the pot grows.
- **The Goon Jackpot is in proportion to your bet.** The pot is what a 100-chip bet wins; a 500 bet wins five times the pot, a 10 bet a tenth of it. The jackpot over the machine shows what your bet would win, and SPIN's pay table shows the pot itself. Everyone's bets still fill one shared pot, and it starts over when it's won.
- **Goon Slots: bet what you like.** A box by the bet chips takes any bet, and Max bets every chip you have (on the Slots tab; the other games go back to a preset chip).
- **New: chat at the blackjack tables.** A chat panel beside the casino window while you're at a table: type to everyone sitting there. Only players at your table can chat, one line a second, up to 120 letters, with no colour codes or links; anyone on your ignore list stays hidden. Older versions just don't see it.

## 0.66.2 - Chinese text fixed

- **Fixed: Chinese showed as boxes.** Goonberg picked a font by measuring how wide it drew Chinese characters, but a missing character draws as a box, which is wide too. It now asks the game which font it uses for Chinese characters itself, so it's the one your client really has.
- **Fixed: some translated lines stayed in English.** Lines with a number and a plural ("3 characters", "2 days", "12 flips sold") were never matched to their translation.
- A language you picked that can't be shown (its add-on is missing or off, or the client has no Chinese font) now says so in chat at login, instead of quietly staying English.

## 0.66.1 - Language menu fixed

- **Fixed: the Language menu in Settings did nothing, and showed no choice.** Its options were passed the wrong way round, so picking one saved nothing. It now saves the pick (then /reload), and shows it.
- The menu names each language in English too ("Chinese (简体中文)"): a game client without a Chinese font draws Chinese characters as nothing.
- Chinese uses the first of the game's fonts that actually draws Chinese characters. If the client has none, Goonberg says so and stays in English rather than showing blanks.
- `/goon language` says which language is in use, which one is picked, how many phrases loaded, and why it's English if something's in the way (a missing or turned-off language add-on, or no Chinese font).

## 0.66.0 - Chinese, German and Spanish; faster loading

- **Goonberg Terminal speaks Simplified Chinese, German and Spanish.** It shows in your game's language when it's one of those, or pick one in Settings > Appearance > Language (or `/goon language zh`, `de`, `es`, `en` or `auto`), then /reload. Item names come from the game as before. Chinese uses the game's Chinese font, since the Goonberg and Windows 95 skins' fonts don't have its characters. Anything not translated yet shows in English.
- **Loads faster and uses half the memory.**
  - Price history is saved in a compact form: the saved file shrinks by about 40%, the game reads it at login in about a fifth of the time, and it takes about half the memory. Each item's history is unpacked only when something first looks at it. (The first login after updating still reads the old form; the logout after it saves the new one.)
  - The shipped price history and the three languages are now small add-ons of their own next to Goonberg Terminal (GoonbergTerminal_Seed, GoonbergTerminal_zhCN, _deDE, _esES), loaded only when they're needed. Most logins load none of them.

## 0.65.1 - Settings fixed, no more stutters, Net Worth by character

- **Fixed: Settings didn't load in 0.65.0.** One line of its text (the Flight Path Casino description) broke across two lines, which the game can't read: the whole Settings file failed to load, with a Lua error at login.
- **Arbitrage shows only routes between your faction's auction house and the neutral one.** The Horde <> Alliance routes are gone: the only way to carry goods between factions is to hand them to your own character of the other faction through the neutral AH, and Blizzard treats trading goods or gold across factions as an unsupported transaction (prohibited in Classic since 2025). Goonberg won't point anyone at it. The other faction's Goonberg Data isn't loaded any more either.
- **Fixed: Net Worth showed every character's line when you picked one.** Picking a character now charts that character's own net worth, and the change next to the headline is theirs too. Each character's line starts with this update (Goonberg only saved the account's total before), so it fills in as you play; with a single character, its line goes back as far as the account's.
- **Fixed: stutters after logging in and in crowded places.**
  - Nothing is worked out in the background after login any more: P&L for every character, the busiest tabs, the Overview's rows and the neutral AH's prices were all made ready in the first 30 seconds, each a long frame while the game was still loading everyone around you. Each is now worked out the first time you open it, and kept.
  - P&L isn't worked out again behind your back after every guildmate's scan or trade.
  - Spell casts by other players no longer reach the addon. It only cares about your own disenchants, but every cast of every player nearby was passed to it to be ignored: hundreds a second in a city or a raid.
  - Hovering a player no longer reads through every trade you've ever made to fill in their tooltip lines; the per-player totals are kept and redone only when you trade. The tooltip also stopped laying itself out twice.
  - Sharing your P&L with the guild leaderboard works it out a little at a time, out of combat.

## 0.65.0 - Goon Slots, Roulette, a real blackjack table and the Darkmoon tab

- **Flight Path Casino: Roulette.** A single-zero wheel (0 to 36) drawn from the game's own art: a Golden Pearl for the ball and an engineer's gear turning in the middle. Every pocket shows its number. The ball races round the rim against the wheel, slows and comes off the rim a different way each spin: straight in with three bounces, a rattle back and forth over the pockets, a near miss that sits next door and then hops into its number, a slow spiral that drops at the last moment, or a skate along the pocket edges. How long it runs and how many turns it makes change too, all with the game's own sounds.
  - Put chips on as many spots as you like: click a spot to put down a chip of the size picked at the top, right-click to take it off. A number pays 35 to 1, a dozen 2 to 1, and red/black, odd/even, 1-18/19-36 1 to 1. The zero loses the outside bets, so about 97% of bets come back over time.
  - Your bets stay on the board for the next spin. The winning number, and your bets that won, light up; the last 12 numbers are listed under the wheel. A straight-up win gets coins and a big word.
  - Like the slots, a spin is paid the moment you spin: landing mid-spin keeps the casino open until the ball drops. Play chips only, never gold.
- **Loot tab: one list, and the dungeon rows line up.** The Items and Dungeons views are merged. Each dungeon's row now puts its numbers under the columns: its level range under Req, its best drop under AH Value, what a run is worth under Per Kill and runs counted under Kills, so the gold amounts line up down the page instead of trailing off the right edge as a sentence. "Drops from" shows how many drops and bosses it has.
  - **Sort by Req, Per Kill or Kills to reorder the dungeons** (by level, a run's worth, runs): what the Dungeons view was for. The other columns sort the drops inside each dungeon and keep the dungeons lowest level first.
  - The toolbar is one row (Show, Expand all, search), so the list is taller.
- **Blackjack: split any two 10-value cards.** A 10, J, Q or K can be split with any other of them (K and Q, J and 10), not just a matching rank. At a table, the host and everyone seated need this version to see it.
- **Fixed: a stranger could fake a "new version" message.** Version replies are now only taken from guildmates, and only as plain digits, so nobody outside your guild can make the "update available" reminder show at every login.
- **Quick buy on gear waits for the game.** A gear buyout said "Bought" before the game answered, and searched again straight away, which can make the server fail the purchase. It now says "Buying...", waits for the game, then says whether it went through.
- **Quick buy only confirms its own Buy window.** The key used to confirm any open Buy window under your cap, even one you opened yourself for a big stack. Now it only confirms the window it opened, and only if the total is within your cap for that amount and your gold.
- **Fixed: two characters with the same first name sharing one gold total.** Gold is now kept under the full name (first name and surname). Old entries move over at each character's next login.
- **Fixed: a Rare find pop-up hiding the other new deals.** The other deals from that scan now get their pop-up after the next scan instead of being lost.
- **P&L: 7D and 30D no longer go through the whole ledger on every redraw.**
- **Ledger partner: sales made in person (player trades) are no longer shared**, as the README says: only Auction House purchases and sales are.
- **Fixed: a Lua error from `/goon rare min 1..2` or `/goon deals alert 1.2.3`.** A bad number now shows the usage instead.
- **Goblin cases can't be closed by one player any more.** A count of someone else's goblins now needs two players who agree, and a minter's own count is capped (200 the first time it's heard, then one more per case's worth of time), so one made-up message no longer sells out the cases for everyone. Counts saved before this start over and come back from the players online.
- **Goblin counts are per character.** Your mint number counted every character on your account, which made each alt look like it had minted the others' goblins.
- **A goblin you're buying isn't lost when you land or close the casino.** The market stays connected out of sight until the seller answers, and a seller's answer that comes after the wait still hands you the card (and takes the chips).
- **Blackjack tables: your bet is the one you put down.** Your game settles your hand by your own bet, not the amount the host reports. A hand that's already bust stays lost if the host leaves before the dealer plays; live hands still get their chips back.
- **The Flight Path Casino only opens on a flight path.** `/goon casino` (and `/goon goblins`) open it mid-flight, and it folds away when you land, however it was opened. On the ground it stays shut.
- **Goon Slots is a 5-reel video slot.** Five reels, three rows and nine lines (your bet covers all nine), with reels that roll and stop one after another, the winning lines drawn across them and the winning symbols lit. New:
  - **Goblin Wild** on reels 2-4 stands in for every symbol but Black Lotus.
  - **Gold coins:** 3, 4 or 5 anywhere pay 2x, 5x or 20x the bet and start 8, 12 or 20 free spins with every win doubled (more coins add more spins). SKIP plays the rest at once.
  - **Lockbox bonus:** a lockbox on reels 1, 3 and 5 opens nine lockboxes: pick three, each worth 2x to 25x the bet.
  - **Wilds, coins and lockboxes stand out:** each sits on a coloured tile marked WILD, FREE or BONUS.
  - **Goon Jackpot, shared:** 1% of every bet goes into one pot for everyone on your realm who has the casino open (it starts at 5,000 chips); five Black Lotus on a line wins all of it, and everyone's pot starts over. Pots meet over the casino channel when you open the casino. A player's own bets are their word; anyone else's share needs two players who agree, no share can grow faster than real bets could add, and a pot only starts over on its winner's word (or two players').
  - **A pull handle** on the side of the machine: pull it down (click it) and the reels go when it hits the bottom. SPIN swings it too.
  - **Big wins** count up, shower coins and shake the machine; STOP brings the reels to rest at once. Hover SPIN for the pay table.
  - About 95% of chips come back from the reels over time, plus the 1% that goes to the jackpot (worked out exactly, and checked over 400,000 spins in `tools/tests/test_slots.lua`).
- **Blackjack: a /reload or a disconnect mid-hand no longer loses the bet.** The solo hand is saved with your chips and is still there to finish.
- **Blackjack tables move faster.** Sit down while betting's open and you're in that hand (no waiting out a round), and once everyone sitting has bet the cards come straight away instead of when the clock runs out.
- **Blackjack tables free up seats.** A player who sits out 5 hands in a row (gone AFK, crashed, disconnected) gives the seat back, and is told so.
- **Leaving a table always says so.** "Got up" and "table closed" used to be thrown away if the table was busy as you left, leaving the others waiting 30 seconds for it to time out.
- **Blackjack looks like a card table.** Cards have real suit symbols and a patterned back, on green felt. They're dealt out of a shoe one after another, the dealer's hidden card flips over, and the dealer's draws come one by one before the result (and your winnings) show. Your bet sits by your cards as a stack of chips, and each seat shows a chip in the bet's colour.
- **Blackjack takes turns.** The card that ends your hand (the one that busts you, a double's card, a split hand's last card) now comes down before the dealer's hidden card turns over, at a solo game and at a table, so you see how you finished before the dealer plays.
- **Reactions at the table:** GG, Nice!, Ouch! and Come on! show on your seat for everyone at the table for a few seconds.
- **Opening a goblin case is a show.** A lockbox comes up glowing, shakes harder and harder as the lock clicks, and bursts open in a flash; then the reel appears and rolls (much smoother: it no longer reloads every goblin's model as each card goes by) between gold pointers, fading out at the ends; and your goblin rises out of it, bigger, turning on rays in its rarity's colour, as the reel goes. Between cases there's only the lockbox, glowing; click your goblin to bring it back.
- **Sell a goblin to the house for 100 chips, at once.** "Sell now" on a card in your Collection, or "Sell" next to the goblin you just pulled. Rare and better ask you to click again first, since it can't be undone; a goblin you had listed comes off the Market for everyone.
- **New: Darkmoon tab under Opportunities.** The four Darkmoon card decks (Beasts, Portals, Elementals, Warlords): what the eight cards cost on the AH against what the finished deck sells for, after the AH cut, with the profit and margin. Hover a deck for every card's price and the trinket it turns in for. Below it, every prize-ticket turn-in at the Faire: the item and how many it takes, the tickets, the level, what it costs at AH prices and the cost per ticket, cheapest first. Click to find it on the AH.

## 0.64.0 - P&L, scan and ledger fixes, safer guild data

Fixes from ngabler's pull requests, thirteen merged and five more taken in part.

- **Fixed: a 20-unit auction invoice showing up as 21** (#5).
- **Fixed: daily imports counting as auction sales** (#4). A daily import is no longer read as a sale, and a scan replaces it.
- **Fixed: a stack that sells in parts losing its posting time** (#14).
- **Fixed: the Lab replaying a day with prices from later that day** (#7), and it runs again when its price pack changes (#15).
- **Fixed: stock counts using the wrong time** (#12). A pack's stock count goes by the pack's own snapshot time.
- **Live listings load again when the Auction House drops a search** (#27), still with no automatic searches while another addon is searching.
- **Overview: empty rows stay hidden while the market list loads** (#26).
- **Dungeon loot is built in the background** (#32) from the pinned Dungeon Codex tables (#19), and the tab no longer jumps while it loads.
- **Smoother scans.** Finishing an auction scan is spread across frames, and it keeps listings newer than the scan (#29).
- **Faster ledger with a long sales history** (#17).
- **P&L: a cancelled auction no longer shows as a loss** (#25). The stack stays in your holdings as mail on the way until its return is seen in the mailbox, and the deposit you lost shows once as a **Deposit** line. **AH Cut** is now **AH Fees**, since it holds both. Only new cancellations: old write-offs can't be told apart from real losses.
- **Fixed: deals mixed up when you switch market mid-search.** A search still running when you change market is dropped and started again for the market you're looking at, and disenchant values no longer use the other market's sales pace for up to 10 minutes (from #30).
- **Fixed: a deal pop-up lost after your own scan** when another search (opening the Deals tab, or learning an item can't be disenchanted) took the place of the one that would have shown it (from #30).
- **Guild data is checked before it's saved.** Prices, quantities and item IDs from guildmates and ledger partners must be whole numbers in a sane range, and boss and dungeon names from guild kills can't carry markup; names saved earlier are shown as plain text (from #20, #21, #22).
- **A login import that adds nothing no longer rebuilds everything** (from #31).

## 0.63.0 - Windows 95 skins, blackjack splitting, tighter arbitrage

- **Two new skins: Windows 95, light and dark.** The window as a Windows 95 program: a navy title bar with a close box, silver buttons with 3D edges that push in when you click them, sunken white lists with black text, combo boxes, real checkboxes and navy title bars on every panel. **Windows 95, dark** is the same in charcoal, with light text on near-black lists. `/goon skin win95` or `/goon skin win95dark`, then `/reload`.
- **Settings: an Appearance section.** The skin is now one dropdown (The game's own, Goonberg terminal, Windows 95, Windows 95 dark) in its own section at the top of Settings, instead of a checkbox per skin.
- **The Options button is gone from the title bar.** Settings in the sidebar (and `/goon options`) opens the same page.
- **Blackjack: split your pairs.** Up to 4 hands, solo and at tables. Split aces get one card each, you can double after a split, and 21 after a split pays 1:1.
- **Fixed: flickering item tooltips.**
- **Arbitrage: tighter numbers, checked on a real save with today's Goonberg Data.**
  - **Units and Net no longer count sales nobody measured.** Where no sales have been seen at the auction house you'd sell at (only listings going between snapshots, which also counts expired and cancelled ones), a route counts no more units than are listed there now: Tasty Lion Steak no longer "sold" 795 at the neutral AH in 3 days.
  - **A spread of 5x or more needs sales seen there**, not just listings going: five listings at a price that never sells looked like a market.
  - **Snipes aren't arbitrage:** a buying price under a fifth of the item's usual price where you'd buy it (a mistake or bait, gone within minutes, and shown by Deals) is left out; it made a 12s item "sell" for 49g.
  - **Pumps don't count:** a selling price is never more than 1.25x what the item went for there before the last day and a half. A jump since then (4g for days, then 21g since yesterday with a handful listed) is usually someone buying out the cheap stock and relisting high.
  - **Across factions, a 5x spread needs sales on the buying side too:** the other faction's prices come from daily snapshots, where 1c listings of a 2g item can sit for days.
  - The hover says when a route's pace is estimated from listings going. A backtest on real prices still had 90-93% of routes paying the next day.

## 0.62.0 - Settings, quick buy without the popup, a blackjack lobby

- **Lighter on your frame rate, chat and the guild channel.**
  - **Scans:** working out each item's usual price now reads only the days it needs (the last 1, 3, 14 or 60) instead of its whole 90-day history, and skips a second pass when the first already settles it. Saving a scan and the Deals run after it do several times less work.
  - **Background work follows your frame rate:** about a third of a frame (4 to 10 ms), and 3 ms in combat, instead of a fixed 10 ms that cost a 144 Hz screen half its smoothness during a scan.
  - **Chat:** every line in every chat window (combat log included) was run through a dozen text patterns looking for "your auction sold". A plain-text check now lets the other lines go at once.
  - **Idle:** the P&L of every character is no longer redone every few seconds while you loot, vendor or receive guild scans unless you've opened the window this session. Net Worth records once a minute with the window closed (it keeps one point an hour). Gold is no longer re-saved on every bag change, the bags panel redraws once per burst of loot, and the AH's watchers only run while the AH is open.
  - **Guild sync:** scans of the neutral AH send only what changed (they sent the busiest 600 items every time). A scan that arrives with messages missing is kept but asked for again at the next login. When two guildmates both start answering the same request, only one sends it. Hello replies at login are spread over a few seconds, and the leaderboard doesn't re-send totals that haven't changed. All of it works with older versions.
  - **Casino channel:** messages are now paced (a burst, then about one a second per kind) instead of all at once, where the server silently dropped what was over its limit: a goblin seller's listings and the market's answers no longer go missing. The market window redraws once per burst, and a host sitting alone at a table no longer announces a new round every 15 seconds.
  - **Fixed:** if you had minted goblins, opening the market never got you the realm's minted counts (your own count was taken for someone's answer).
- **A Settings tab.** Every on/off option now sits in one place: **Settings**, at the bottom of the sidebar, in sections (Window, Item Tooltip, Price Data and Sharing, Alerts, Auction House, Worth Panels, Disenchanting, Flight Path Casino, Income, Diagnostics). Hover any option for what it does and its slash command; the commands still work and change the same settings. The Options button in the title bar and `/goon options` open it, instead of the old drop-down panel.
- **Quick buy without the popup.** The key is now one line, `/click GoonBuy`, and a press buys outright: for trade goods, everything listed at or under your cap in one go (as much as your gold covers); for gear, recipes and other single items, the cheapest buyout at or under your cap. No Buy popup to confirm. If the game's price comes back over your cap (someone bought first), it buys nothing and refreshes. `/goon quickbuy sweep off` takes only the cheapest listing; `/goon quickbuy mode popup` goes back to the popup and the 4-line macro. If the game won't allow a direct buy, it says so and nothing is bought.
- **Quick buy works on gear too,** not only trade goods.
- **Ctrl-click a deal** to open it at the AH with its quick buy cap set to the deal's price (not for gear with a random suffix: a cap covers every suffix). A plain click now opens the item's buy view straight away instead of searching for it.
- **`/goon log`:** a copyable log of what quick buy and your auction reads did, with the game's errors, for tracking down a missed buy.
- **Blackjack has a lobby.** Table now opens a list of every table going: who's hosting, seats taken out of 5, whether it's betting or playing, and who's sitting there. Join one, or **Host a table** of your own. **Leave table** takes you back to the lobby, and so does a table closing or filling up. (Players on older versions can't see these tables.)
- **Landing doesn't cut your hand short.** If your flight ends mid-hand (solo, or with a bet in at a table), the casino stays open until the hand is over, then closes. The same goes for a host dealing a hand and a goblin case still turning.
- **Click a player's name to whisper them:** at a table, or a host's name in the lobby.
- **Fixed: you only saw your own goblin mints.** Opening a case didn't tell anyone, and the case view didn't listen. Every mint now goes out on the casino channel as the case lands: everyone's minted count goes up, and a chat line says who minted what.
- **Your gold on every character.** Goonberg now keeps each character's gold (saved whenever it changes) and adds it up across your whole account, every realm and faction. The total sits in the window's title bar beside Options, and the minimap button's tooltip lists it too; hover either for each character, coloured by class. `/goon gold` prints the list, and `/goon gold forget <name>` drops a character you deleted. Log in on each character once and it's counted from then on.
- **Fixed: loot rolls showed the wrong stack size.** Hovering an item in a Need/Greed roll could read a count left over from an earlier roll ("x200" on a single Living Essence), so Vendor and Market showed that many. It now asks the game how many are in the roll, and ignores a hidden count on any button.
- **Quick search.** A new panel under Quick sell keeps the searches you run all the time. Type a search in the AH's search box (or open an item) and press **Add**; from then on one click on its row searches the AH for it. `/goon search add Rugged Leather` saves one by name, `/goon search Rugged Leather` runs a search, `/goon search list` and `remove` manage them, and Shift + right-click a row removes it.
- **Fewer "Internal auction error"s.** Quick buy never cancels a purchase you confirmed, or sends a search while it goes through: the stuck-popup check below took a confirmed purchase (buttons greyed out again while it completes) for a stuck popup, cancelled it and refreshed, and the server failed the purchase.
- **No more stuck buy popup.** When the AH never answers with a price, the popup sat there with Buy Now and Cancel both greyed out. After 3 seconds Goonberg now closes it (nothing is bought) and refreshes the list, so your next press can buy again.
- **"Internal auction error" explained.** That's the game's message when someone else bought the listing before your purchase went through: nothing was bought. The quick buy status line now says so.
- **Plays nicely with Auctionator and disenchant scanners (Disenchantry).**
  - Goonberg's automatic AH searches (the live ladder on the Chart while the AH is open) now wait while another addon is searching the AH. The AH answers one search at a time, and Disenchantry pauses its scan whenever someone else's search cuts in, so its results stalled.
  - The tooltip's Disenchant value prices each dust, essence or shard at no more than its usual price (spikes and troll listings left out), like Net Worth: one odd listing of a material made every item that disenchants into it look far more valuable than Auctionator said. (It's Goonberg's own line, under the Goonberg header; Options can hide it.)
- **Faster everywhere: the window and every tab open without a hitch.** Measured on a real save (7,500 items, 2,200 trades), every tab and view, opened and re-opened, sorted and filtered:
  - **Tabs are built the first time you open them,** and the slower ones (Net Worth, P&L, Crafting, Loot, Lab, Ledger, Deals) are made ready out of sight after login, one a second, never in combat. The Overview's rows are ready and sorted before you first open the window. Opening the window: ~1 ms (was ~30 ms, plus a 35-45 ms hitch).
  - **The P&L is worked out once, not on every look:** P&L, Positions, the Leaderboard and Net Worth reuse it until your trades or prices change, and it's worked out again out of sight a few seconds after they do. Net Worth: ~1 ms (was ~40 ms and 5 MB of garbage each time); the Leaderboard: <1 ms (was ~27 ms).
  - **Sorting long tables is several times faster** (plain numbers sorted without a comparison function), and the Overview and Ledger keep their filtered and sorted rows until something changes. Changing a sort or time frame on the Overview: ~8 ms (was ~17).
  - **Fewer throwaway tables:** a value's 3-day price, the Lab's history coverage and money columns' widths are worked out once instead of over and over.
  - **The neutral AH's and the other faction's Goonberg Data load a little after login** instead of on the first click that needs them.

## 0.61.1 - Honest sales counts

- **Fixed: listings that expired were counted as sold.** At the end of a full scan Goonberg cleared its count of auctions about to run out just before saving it, so listings that simply expired before the next scan were taken for sales. Est. sold (and everything built on it: Deals' sell-through, Resets, the heat map's sizes, Arbitrage's pace) counted them. Now they're left out, as intended.
- **Fixed: the neutral AH could use your faction's prices for up to 3 hours.** Deals kept each item's usual price for 3 hours whatever the market, so switching to the neutral AH judged its deals by Orgrimmar's prices (a false "Rare" find, for one). Kept per market now; so is the list of deals already popped up, so scanning both auction houses doesn't pop up the same deals twice.
- **Arbitrage opens without a hitch:** its search runs in the background a few milliseconds a frame (with Goonberg Data for three auction houses it's over 13,000 items); "Finding routes..." shows meanwhile.

## 0.61.0 - Arbitrage, heat map, income

- **Sold by trade.** Items you hand over in the trade window for gold now count as a sale in the P&L (no AH cut), instead of vanishing from your bags and being written off as a loss. It counts when you give items and get gold and no items back (a swap isn't a sale; trades with your ledger partner aren't either). Several items for one sum are split by what each is usually worth, never by a troll price up right now; a price over 3x or under a third of its usual one is still counted but marked. Shows in P&L > Positions as "Sold by trade" (to whom, at what), in the Ledger as "Traded", and in chat. Trades never touch market prices.
- **Income: your gold, your trades and the players you deal with** (new tab under Portfolio, `/goon income`). Kept per character, on your computer only; nothing is sent to anyone.
  - **Income:** gold in and out by where it came from: quests, loot, vendors, the Auction House, mail, player trades, repairs, training, flights. Pick Today, This week, Last week, 30 days or All time. Anything the addon couldn't place goes under Other. It counts from the day you install this version.
  - **Trades:** every trade with another player: who, the gold and items each way, what each side was worth at AH prices, and a rating. **Fair**, **Check** (you gave 20%+ more than you got, or an item had no price to compare) or **Lopsided** (you gave 50%+ more, 10g or over). Hover a row for the items and the reason. Giving a friend gold shows as Lopsided too: the rating is arithmetic for your own eyes, not a verdict on anyone.
  - **Players:** your own watchlist of players, each with a note. When a trade window opens with one of them you get a warning in chat and on screen. Add one on the tab, by right-clicking a trade, or with `/goon player add Name: why`. The list is private.
  - **Week:** this week and last week side by side (weeks start Tuesday): in, out, net, the biggest sources and how many trades to look at. Last week's report prints once at your first login of a new week; `/goon report off` stops it, `/goon report` prints it any time.
- **Your dealings with a player, when you hover or target them:** how many trades you've made, the gold and the worth each way, whether you're ahead or behind, how many were rated Check or Lopsided, and your watchlist note. On their tooltip and in a small panel under the target frame; only for players you've traded with or put on your watchlist. An addon can't see anyone else's gold, so this is only what passed between the two of you. `/goon player stats off` hides it.
- **Heat map on the Overview** (Table | Heat map, above the search box): the market as tiles grouped by category, sized by the gold each item traded in the last 7 days and coloured by its move over the time frame you pick (green up, red down; the scale is at the bottom right). Hover a tile for the numbers, click it for the chart. Built to be hard to fool: sizes count est. sold (fake volume left out) at the usual price, never a troll price up right now; a move is the median of the latest scans against the median of the scans at the start of the time frame, counting only scans with 5+ listed and leaving spikes out. Too thin or a spike to trust: grey.
- **Deals you can trade off: every number explains itself.**
  - **Hover a column header** on Deals or Resets for what it means and how it's worked out (Buy at, Sell for, Profit Each, 7d Price, Units, Total Profit, Sold/Day; Buy, Up to, Cost, Relist at, Est. profit, Sells back).
  - **Hover a flip or rare find** for how its price was reached, step by step: its 14-day market value, the lower price used instead when it's falling (its last 3 days' price, or the scan before this one), the cheapest listing you'd leave when you have to go just under it, the relist price, the AH cut, and what you keep, with its 60-day price beside the 14-day one. The step that lowered the price is in amber.
  - The same hover shows **how long the units take to sell**, how many days of prices back the value (with a warning under 6), how many are listed in total, and the deposit.
- **Flip and rare-find totals no longer assume every unit sells.** Units and Total Profit count at most what the AH buys in **3 days** at the item's est. sales a day: 200 cheap units of something that sells 2 a day count 6, shown as `6/200` in orange. Items with no sales measured yet still count every unit, and the hover says so; items with none seen selling count one. Deal pop-ups use the same totals.
- **Risk flags on flips, rare finds and resets.** An amber **!** after an item's name means it has one or more (red for an unusual price); hover the row for each flag and the numbers behind it:
  - **Unusual price:** a lone price 4x off the scans around it in the last 14 days, up 100%+ in 7 days, or a 14-day price twice its 60-day one. One or two listings can set a price like that, so look at the chart first. It's a caution, not proof of anything.
  - **Falling:** down 15%+ in 7 days.
  - **Volatile:** its price moves 25%+ from one day to the next.
  - **Low volume:** under 1 sold a day, or fewer than 3 listed in all (not flagged on rare finds, which seldom sell by nature).
  - **Thin history:** under 6 days of prices in the last 60.
  - **Old scan** (resets): the listings are from a scan over 6 hours old.
  - **Hide flagged** (under the table, on Deals and Resets) leaves out every flagged row; it's remembered between sessions. Hover the Item header for the list of flags.
- **Resets:** the hover shows the usual price the reset is judged by, and what you keep per unit after the cut.
- **New Arbitrage tab** (under Opportunities): items cheaper in one auction house than they sell for in the other, your faction's or the neutral one (Booty Bay, Gadgetzan, Everlook), both ways. Each route shows:
  - **Nominal** spread: what it sells for there minus what it costs here
  - **Actual** spread: the same after that AH's cut: 15% when you sell at the neutral AH, 5% at your faction's (the deposit comes back when it sells; the hover shows it, lost only on what expires)
  - **Net**: every unit still worth buying, cheapest first, up to what the other AH buys in 3 days
  - **Data**: how old the older side's price is. Filter by route, margin and how fresh the prices must be (from your scans, your guildmates' or Goonberg Data). Hover a row for the full breakdown.
  - **Across factions** (Horde > Alliance and back, through the neutral AH): your character lists the items at the neutral AH and an alt of the other faction buys them back. That handoff is priced 10% over the best anyone could get for it, so nobody snipes it, and the neutral AH's 15% is taken on that price (the leakage), not on the floor. **Capital** shows what a route ties up: the items plus the handoff your alt must hold. The other faction's prices come from Goonberg Data (and an alt's scans). Cross-faction routes need 3+ listed where you sell and a 40%+ margin: slimmer ones didn't hold in the backtest (with them: 90-94% still paid the next day).
  - **Harder to fool**, checked against real prices (routes found at three times on Dec 3, each checked against the next day's prices at both auction houses): a price nobody pays is left out (one or two listings sitting for days with none going), a thin market is priced at its lowest listing of the last 3 days, and a 5x spread needs at least 5 listed to show. On that test, 92% of routes still paid the next day, and 88% even at the day's lowest price.
- **Fixed: "Grab the popup by its background" spam in chat.** Every Alt + click at the Auction House (quick buy, other addons' shortcuts) was taken as a try at moving a popup. Now only an Alt + drag moves one, and a click never prints anything.
- **Fixed: two characters with the same first name shared one P&L.** WoW Forever names have a surname ("Bob Smith", "Bob Jones"), but Goonberg kept your trades, net worth, bank, auctions, recipes and ledger partner under the first name alone, so the two got mixed together. Everything is now kept under the whole name. What was saved under your first name moves to the first of them to log in (what was already mixed can't be split back).
- **Linking a ledger partner by first name** no longer guesses when two guildmates share it: it lists them and asks for the whole name. Typing your own name is caught too.
- **Leaderboard:** you're matched by your whole name, so you can't show up twice.

## 0.60.1 - The whole table

- **Fixed: the table's host could see the dealer's face-down card** (and its total) while hands were being played. Now everyone sees one card up and one face down until the dealer plays.
- **See the whole table:** every player has a seat with their cards, total and bet, and what they just did (Hit, Stand, Double, Bust, Blackjack!), with a gold outline on whoever's turn it is. When the dealer's done, each seat shows WIN, LOSE, PUSH, BUST or BLACKJACK and what they won or lost.

## 0.60.0 - Honest bag value, a bigger casino

- **Net Worth > Holdings: hover an item** to see what it adds to your net worth (how many x the price, less the cut), and when that's its usual price rather than today's odd listing.
- **Fixed: bags (and bank, mail and unrealized gains) worth far more than they are.** Net Worth and the bag total priced each item at its market price right now, and on a thin market that can be one listing at many times what the item ever sells for: one player's bags showed 335g. Items you own are now valued at no more than their usual price (the median of their last 3 days' averages, troll prices left out); a price that just dropped still counts at once.
- **Tooltips show what it's worth** when the market price right now is far above its usual price: a "Worth (usual price)" line under Market. It's the value Net Worth uses (Options can turn it off).
- **Resize the casino:** drag the grip in its bottom-right corner to make the whole casino bigger or smaller (75% to 180%); double-click it for the normal size. Everything scales together, so nothing overlaps at any size.
- **More fun when you win:** big wins, huge wins and jackpots get a banner and a burst of gold coins; so does a blackjack, and every Epic, Legendary and Foil goblin pull. "So close!" when the first two reels match. A line under the game tracks this sitting: chips up or down, your best win and your winning streak.
- Tidier text: the goblin odds sit on two lines instead of wrapping one rarity onto its own.
- **Goblin cases cost 2,000 chips** (were 5,000).

## 0.59.3 - Names without the realm

- **Fixed: admins, goblin purchases and the Blackjack table with WoW Forever's names.** Players show as "Name Realm" ("Lou Bert" is Lou of Bert), but your own game calls you just "Lou". Goonberg compared the two as different players: the admin was told they weren't one, a goblin bought from someone could fail to arrive, and the table could lose track of your seat. Names are now compared without the realm everywhere in the casino. `/goon admin give Lou Bert 500` and `/goon admin give Lou 500` both work.

## 0.59.2 - Mail on the way, slots wins, one currency

- **One currency: Goon Chips.** Goblin cases, the goblin market and admin grants now use Goon Chips, the same as the slots and blackjack; Goon Points are gone. A case costs **5,000 chips**. Any points you had became chips, 10 each (the rate they were earned at). Admins: `/goon admin chips <n>` (`points` still works) and `/goon admin give <player> <n>` now give chips.
- **Fixed: a slots win didn't show when the reels stopped.** The payout went onto your balance the moment you spun (so the number jumped before the reels showed anything, and nothing changed when you won). The balance now holds the win back until the reels stop, then shows it with a green "+amount" for a few seconds. Checked every way chips move: spins, solo and table blackjack, the reset, closing mid-spin, and goblin points.
- **Fixed: Mail on the way growing with every look at your auctions.** A stack of commodities that sells in parts (x20, then x46, then x85) lists every sold part under the stack's one auction number. Since 0.57.1 Goonberg matched auctions by number alone, so those parts looked like new sales on every read and were added again: one player's 32g on the way showed as 198g. Auctions now match by number and line, and the next visit to the AH removes the doubled mail (each sold line in the list is one mail).

## 0.59.1 - Harder to fool, part three

Harder to fool, part three (ArtudSharp's latest):

- **Fake volume no longer counts as sales.** Est. sold now reads both scans' order books: buyers take the cheapest listings first, so only units gone from the cheap end count as sold. A seller posting stock above the market and cancelling it, scan after scan, used to look like hundreds sold a day; now it's none.
- **No "deals" on prices nobody pays.** A seller can set an item's usual price just by keeping listings up, then list a few cheaper as bait. Flips now need buyers: an item with no sales in the last week (seen across enough scans to be sure) isn't offered as a flip.
- **A warning before you dump.** Posting well under an item's usual price while its market price has just crashed asks for a second press first: that crash can be one seller's cheap listing, there to get you to sell yours low.

## 0.59.0 - The Goonberg skin

- **The Goonberg skin.** `/goon skin goonberg` (or Options > Look) dresses the window like the site: black, IBM Plex Mono at one size, amber labels, numbered blue panel bands, an amber block on the sorted column, a green Scan key, dark-red selected rows, square everything. `/goon skin classic` puts the game's own look back, and it stays the default. The change shows after a `/reload`. IBM Plex Mono ships in `Fonts/` under the SIL Open Font License.

## 0.58.1 - Goblin market fix, admin points

- **Fixed: the goblin market ignored two-part names.** WoW Forever names like "Lou Bert" have a space, which 0.58.0 didn't allow: those players' listings, sales and minted counts were dropped. They work now.
- **Admin test points:** admin characters can give Goon Points for testing. `/goon admin points <n>` gives yourself points, `/goon admin give <player> <n>` sends them to a player online with Goonberg, and `/goon admin log` lists every grant. Only admin characters can do this: WoW stamps every addon message with the sender's real name, so it can't be faked.

## 0.58.0 - Goblin cards

- **Goblin cards in the Flight Path Casino.** A new **Goblins** tab: every bet earns **Goon Points** (1 per 10 chips, +25 for a slots jackpot, +5 for a blackjack). 500 points opens a case: a strip of cards spins and lands on one of **20 goblins** in six rarities (Basic, Uncommon, Rare, Epic, Legendary and a shining **Foil**). Cards show the game's own 3D goblin models.
  - **Collection:** every goblin you own with its mint ID, sorted by rarity, newest or name; click one to see it up close and list it for sale.
  - **Market:** buy and sell goblins for points with everyone with Goonberg on your market (ruleset and faction), while you're both online. The card changes hands only when the seller's game confirms; your points are held until then and come back if it doesn't.
  - **Supply:** only 10,000 goblins can be minted per market (ruleset and faction). Games share their counts on the casino channel (a best-known total); when it's full, cases close and the Market is the only way to get one.
  - `/goon goblins` shows all 20 at once.
  - Points, cards and the market are play items only: no gold and no real money.

- **Says ruleset and market, not realm.** WoW Forever has no realms you pick, so `/goon data` and its messages now talk about your ruleset (Normal, PvP, RP, RP-PvP) and your market.

## 0.57.2 - No more doubled sales in Mail on the way

- **Fixed: one sale showing twice in Mail on the way.** Three ways it happened, all fixed:
  - **Visiting a mailbox before the money arrived.** A sale Goonberg hadn't seen the notice for (you were offline) was dropped from its copy of your auctions at any mailbox, though the AH still lists it until the money comes; the next AH visit counted it again. Sold auctions now stay until their mail is due.
  - **A sale notice for an auction Goonberg never saw** (posted before it could) added one entry, and the next AH visit added a second. The AH visit now fills in the first: how many sold and for how much.
  - **Identical stacks.** Several stacks of the same item at the same price were matched to Goonberg's copy by position, so a sold one could pair with one still up: that stack showed as sold and the sale was counted twice. Sold stacks now match sold ones first.

## 0.57.1 - Data fixes

- **A scan is saved only to the auction house it was asked at.** Walk from Orgrimmar's AH to Booty Bay's (or close it) while a full scan is on its way and it was saved as the wrong market's prices. A scan the AH refused no longer starts the 15-minute wait either.
- **Your auctions are never wiped by a bad read.** When the game hadn't loaded an item or didn't answer, the list Goonberg kept of your auctions could be replaced by a partial (or empty) one, so auctions looked sold or gone. It now keeps what it had and reads again later. On the modern AH each auction is matched by its own number, so a stack that sold in part keeps when it was posted and its deposit.
- **Goonberg Data's prices follow the addon's rule:** the cheapest 15% stops at a jump over 1.5x, so one cheap listing under a wall no longer averages the wall into the pack's price.
- **A sold-out item shows as sold out** when your scan that found none is newer than Goonberg Data's last count.
- **The Strategy Lab can't see the future.** An odd day was judged against the whole period's median, so a crash later on decided which earlier days counted. Each day is now judged only against the two weeks before it. The Lab also tests items that only Goonberg Data has prices for.
- **Auctionator imports are noted per market**, so a market you haven't imported into still gets its days, and a day is only marked done once it's actually added.
- **Positions value what you hold at the market's own cut** (15% at Booty Bay, not always 5%).
- Deposit estimates are worked out once instead of for every row (faster Deals, Resets and Lab).

## 0.57.0 - The Flight Path Casino

- **The Flight Path Casino.** Take a flight path and a small banner offers the casino (Play opens it, X closes the banner): **Goon Slots** (three reels of AH icons; three Black Lotus pays 400x) and **Blackjack**, played for **Goon Chips**: play money only, never gold, nothing to buy or trade. 1,000 chips to start, saved between flights and logins; under 10 chips, reset to 1,000. The banner and the casino fold away when you land (a hand still on stands on what you have). Blackjack has **Solo** and a public **Table**: up to 5 Goonberg players at one table, wherever they are, each betting their own chips. Sounds from the game itself: the reels spin and clunk to a stop, wins jingle, big wins and blackjacks get the epic loot sound, and three Black Lotus plays the legendary one while the reels flash gold ("Casino sounds" in Options mutes them). Turn the casino off in Options or with `/goon casino off`; `/goon casino` opens it any time.

## 0.56.1 - Positions tab fix

- **Fixed: the Positions tab's Show dropdown covered the Leaderboard button.** It now sits right of the Summary / Positions / Leaderboard buttons.

## 0.56.0 - Net Worth, and a P&L that matches what you have

- **Net Worth:** a new tab at the top of Portfolio. What you own across all your characters on this faction: gold, plus what your bags, bank, auctions up and mail on the way would bring at market price, less the AH cut. Auctions count at the market price of the AH they're on, not your asking price.
  - **Every character:** a table of each one's gold, bags, bank, auctions and mail, or pick one from the dropdown. An alt's gold and bags are saved as you play them, so log in on each once after updating; their bank, when you open it.
  - **Unrealized gains:** what you've bought or crafted and not sold yet, at today's price against what it cost you (from the P&L). What you hold with no purchase behind it (looted, gathered, from before Goonberg) shows apart as farmed value.
  - **Net worth over time:** a line of your total, one point an hour you play (one a day after two weeks), with your change this week. It starts today.
  - **Holdings:** every item you own, where it is (bags, bank, AH, mail) and what it's worth.
- **Fixed: the P&L missed most disenchants.** Buying greens to disenchant left them "held" forever: their cost never came off your profit (the dust you sold counted as free farming), and unrealized gains counted gear you no longer had. Now:
  - **Disenchants are logged as you cast them**, from the item the cast locks, even with the AH or mailbox open. The dust is added as you loot it.
  - **The P&L checks what you really have** (bags, what you wear, bank, mailbox, auctions) after you close the mailbox or bank. Anything it held beyond that is **written off**: its cost is a loss, shown as "Gone" in the trades list and "Written off" in Positions. Open your bank and mailbox once so it can count them.
  - **Old disenchants are repaired once:** for an enchanter, gear "used" before this version was disenchanted, so its cost counts as a loss too.
  - Expect your P&L to drop to what you really made: dust sold after undetected disenchants stays under Farming, and the greens' cost now shows under Flipping.
- **Filter deals by category:** a **Category** dropdown on the Deals tab (Herb, Cooking, Cloth, Metal & Stone, Consumable, Armor...), named in your game's language. It lists only the categories today's deals are in, with how many, and remembers your pick. Disenchant deals sit under their gear's category, not their mats.
- **Fixed: Goonberg blamed when you use items.** Placing WoW Forever's sleeping bag could fail with "Goonberg Terminal has been blocked from an action only available to the Blizzard UI". Goonberg no longer replaces the chat windows' message function or watches the game's bag item-use functions. On clients that print the sold notice straight to chat, Goonberg's sale line now comes right after the game's instead of replacing it.
- **Fixed: errors at the start of a battleground.** The burst of "has joined the battle" lines (and other chat the game won't let addons read in battlegrounds and instances) no longer trips Goonberg's chat handling: those lines pass through untouched, and if Goonberg ever fails to read a chat line, the game's line still shows.

## 0.55.0 - Honest deals, readable charts, import your history

- **Deals no longer chase falling prices.** A flip's resale price was its 14-day value, so an item that lost 70-90% this week (much of the AH right now) showed up as a huge "deal" at three times what it sells for. Now it's never above the last 3 days', the last day's, or the previous scan's price, whichever is lowest. Rare finds use the recent price too when the item has been listed most days lately. On a real save: 2,818 "deals" down to 382 real ones.
- **Candles where the data is thin:** the candle size now grows to the usual gap between prices in view. A week of daily prices (Goonberg Data, Auctionator) draws 7 daily candles instead of one lone candle among empty hours. Dense scans keep their fine candles.
- **Zoom prices separately from time:** scroll on the price axis (or Ctrl-scroll on the chart) to zoom prices, drag the axis up or down to move them, double-click it to fit the candles again. A double-click on the chart resets both.
- **Price History in Options:** the Auctionator import at login has a switch, an **Import from Auctionator now** button, and **Import a shared history file**: put someone's `GoonbergShare.lua` (from `/goon share`) in your SavedVariables folder, log in and click it (`/goon import file`). Only prices for your markets are read; your own scans and current prices are kept.

- **The window remembers where you put it at the AH.** Move or resize it while the Auction House is open and it opens there on your next visit, instead of jumping beside the AH. Away from the AH it keeps its own spot, as before. `/goon scale reset` puts both back.
- **`/goon data` says how much history the daily prices have.** Goonberg Data began collecting on December 1 and Blizzard's API only gives today's prices, so its history grows a day at a time, to 21 days around December 22. Until then charts show mostly your own scans.

## 0.54.0 - Draw on the chart, harder to fool (part two)

- **Draw on the chart:** a **Draw** toggle on the chart's toolbar. Drag to draw trend lines (Shift extends them right), each with its % change. Right-click deletes one, Shift-right-click clears them. Saved per item.

Harder to fool, part two: the five points from the critique that 0.52.0 left open.

- **Est. sold counts expiries less:** scans read how long each auction has left. Units that were about to run out and are gone by the next scan are taken as expired, not sold. (Cancelled listings still count; it's still an upper bound.)
- **Resets show an expected profit:** what sells back in 7 days at its est. sales a day, after the AH cut, minus deposits lost relisting the rest. The old "if every unit sells" number is the best case in the hover.
- **A wall can't lift the price in one scan:** a market price over 25% above the last must show in two scans in a row before it counts. A wall priced just under the 1.5x jump, posted and pulled, no longer moves it. Drops count at once.
- **The Lab is stricter:** a result needs 3+ trades (5+ to be firm). Every sale is counted 3% under the day's price and less one deposit.
- **Guild sync fails closed:** whispered price data before the roster loads is refused unless the sender was heard on the guild channel. One item in a guildmate's scan priced over 3x (or under a third of) yours from the last 2 days, or listed 5x as much, is skipped.

- **The right AH cut on every label:** Crafting, the tooltip's vendor/disenchant note and the P&L said "5%" even at the neutral AH, where the math already used 15%. They now name the cut of the market you're looking at.
- **`/goon help`** lists `/goon ladder` and `/goon price`.
- **`/goon share on|off` works again** for the guild leaderboard: 0.53.0's `/goon share` (price history) had taken the whole command. Plain `/goon share` still shares price history.

## 0.53.0 - Fuller charts from day one

- **Goonberg Data keeps 4 prices a day** (every 6 hours) instead of 1: a week's chart from it has 28 candles, not 7. Older one-a-day packs still work.
- **Goonberg Data now actually runs every hour.** GitHub's own timer had started it only twice in a day, so the pack had two days of prices. Each run now starts the next one itself (the timer stays as a backup). It grows a day at a time from here, up to 21 days: Blizzard's data has no history before it.
- **`/goon share`: give your market its price history.** It copies only prices (market names, item numbers, times, prices, quantities) into a small separate addon, GoonbergShare, whose saved file holds nothing else of yours. Zip `GoonbergShare.lua` and drop it into the **Share price history** form on GitHub: it's checked, and once merged it ships with Goonberg, so new players on your market start with charts. So far only US PvP Horde has shipped history.
- The download now has two folders, **GoonbergTerminal** and **GoonbergShare** (only loaded when you share).

## 0.52.0 - Harder to fool

A player's critique, checked claim by claim against the code. What was true is fixed:

- **Walls can't spoof the market price.** It averaged the cheapest 15% of units listed, so 10,000 posted at 50g over 100 at 1g made "the market price" ~47g without a sale, and the Deals tab would then call the 1g listings bargains. It now stops at a jump: a listing over 1.5x the one before it, and everything above, isn't counted (as TSM does).
- **Booty Bay's 15% cut.** Deals, Resets, crafting, the Lab and tooltips used 5% everywhere; they now use the cut of the market you're looking at, and say which.
- **Candles after a gap** open at their own first price, not at a close from days before (that drew a body nobody traded).
- **Market Depth says when it's older than the price** (your last full scan vs. a guildmate's newer price). WoW has no buy orders, so it's listings only.
- **Quick buy finds the row by its listing** (price and quantity), not by its place in the list: the AH reuses row frames as the list scrolls, so the 3rd frame wasn't always the 3rd listing. No matching row: nothing is clicked.
- **Guild sync takes whispered data only from guildmates.** While Goonberg waited for an answer, anyone could whisper made-up prices in.
- **The Strategy Lab tests walk-forward.** "Best day" picks each week's days from the weeks before it only, then trades that week; picking days on all the weeks and grading them on the same weeks made luck look like a pattern. Dips still held are counted at today's price, losses included.
- **The Goonberg Index** moves by the geometric average of price changes: +25% then -20% is back where it was, where the arithmetic average drifted up on noise. Every index starts again from 100.
- **Deposits** are shown in Deals and Resets (learned from your own posts): back when it sells, lost if it expires.

What can't change, because WoW doesn't give addons the data: there's no record of actual sales and no buy orders. "Est. sold" counts listings that disappeared between scans (cancelled and expired ones too; a dip that's back within 3 hours isn't counted), so it's an upper bound, and depth shows sellers only.
## 0.51.1 - Lua errors on WoW Forever

- **Errors at every vendor** (`Crafting.lua:108`): WoW Forever is a modern client without `GetMerchantItemInfo`. Vendor prices now come from `C_MerchantFrame.GetItemInfo`, so they're recorded again.
- **Errors hovering other addons' buttons** (`Tooltip.lua:23`, e.g. NaowhForever_Professions' recipe list): the stack count only reads real numbers and labels now, and can't throw whatever another addon's buttons look like. Should anything in the tooltip ever fail, it's reported once a session instead of on every hover.
- **Profile showed 0 held:** item counts use `C_Item.GetItemCount` on WoW Forever.
- Disenchants are recognised by spell name with `C_Spell` too.
- Checked every game function Goonberg calls against Blizzard's own WoW Forever 1.60.1 interface code: the rest exist there or are only used when they do.
## 0.51.0 - Resets, deal trends and the Arcane Salvager

- **Resets** (Deals tab, second view): thin markets you could buy out and relist higher. Each full scan checks every item's listings: buy everything under 80% of its usual price (or its last 3 days' price, if lower), relist at that price or just under the cheapest listing left. Shows the cost, the profit if every unit sells, and how many days they'd take to sell back; limit what you spend and how long you'd wait.
- **Deals show where prices and sales are heading.** A **7d Price** column replaces Margin (still in the hover), in orange on a flip whose price fell 15%+ this week. **Sold/Day** turns green when sales are picking up and red when they're slowing. **Sold/day 1+, 5+, 20+, 50+** replaces "Sells daily".
- **Arcane Salvager:** its disenchanting boost is measured from your own disenchants there (kept apart from normal ones), shown with `/goon salvager` after 20, and used for disenchant values when you turn on **I disenchant at an Arcane Salvager** in Options.
- **Price ladder:** with the Auction House open, the Chart tab's Market Depth goes live and tradable for commodities. **Click a price** to buy everything up to it (the game quotes first, and only your **Buy** click buys), **right-click** to post yours 1c under it. Your own listings are marked in gold. `/goon ladder` explains it; `/goon ladder debug` shows what your client allows.
- The Chart tab's Chart | Profile switch and the Deals | Resets switch look like Crafting's.

## 0.50.2 - Fits narrow windows

- **Fits narrow windows:** the P&L side panel ("Your own mats count as", Share and Screenshot, "Mail read") stays inside its box, Crafting's By Profession headers no longer run into the title, and on the Chart tab the how-to line under the chart no longer runs into "daily candles" or out of the box, "Est. Sold" fits its card, and the watchlist's "Add item" box stays on one line.
- **P&L:** the note about trades from before 0.25 is gone (it covered the Leaderboard button, and those trades are long past). They always count now; hover one in the trade list, or see Positions, for "quantity may be wrong".

## 0.50.1 - More accurate data

A check of every tab against your real data, recomputed independently. Prices, changes, depth, crafting costs and the P&L all matched; these didn't:

- **Est. sold was 2-4x too high.** A scan that missed listings (cut short, or a guildmate's that didn't see everything) looked like hundreds sold when the next scan had them all back. A dip that's back within 3 hours no longer counts. Est. sold still counts cancelled and expired listings, so it's an upper bound.
- **Troll prices in the history.** 1 item in 6 had a scan where one leftover listing at 10-400x its price became "the market price", spiking its chart, inflating its market value and making ordinary listings look like deals. A scan with 3 or fewer listed that's 4x off the scans around it is now skipped, and so is a day 4x off the item's median (a new item listed only at 400,000g for its first days). Listings you can buy now are never skipped. Suspicious flip deals went from 89 to 8.
- **Another AH's scans from guildmates.** A few guild scans of Booty Bay had been saved as the Horde AH's (a tenth of the quantity, priced higher). A guildmate's scan that looks like another auction house's is now ignored, with a note in chat.
- **Lab profit a week** counts a tenth of a day's estimated sales at a time, not all of them.
## 0.50.0 - Item profiles and the Strategy Lab

- **Profile:** the Chart tab now flips between **Chart** and **Profile**. A profile is one page per item: price, trading, its weekly pattern, what it's made from and into, and what you hold. `/goon des <item>` opens it.
- **Lab** (Opportunities): test trading ideas on past prices and rank the items they worked on.
  - **Weekly flip:** buy on one day, sell on another (mats on Monday, sell on raid night), on your days or each item's own best days.
  - **Buy the dip:** buy 10-30% under the 14-day median, list it back there or sell after a few days.
  - **Baskets:** categories, your watchlist, or your guild's crafting materials.
  - Results show how often a strategy won, its average and worst return after the 5% AH cut, and profit a week selling about a day's worth. Hover for every trade.
  - Luck is kept out: 60%+ wins over 2+ trades, a 3%+ average, steadily listed items only, odd one-listing days left out. Patterns seen only twice are amber and listed after the firm ones.
## 0.49.1 - Price history from day one

- **US PvP Horde starts with price history:** 7,309 items over 18 days (Nov 13 to Dec 2), from players' scans. It's added to your own history at login, never over days you already have.

## 0.49.0 - Random suffixes

- **Gear with random suffixes is priced suffix by suffix.** "Bloodwoven Wraps of the Owl" and "...of the Monkey" are one item to the game, but the suffix decides what it's worth, and Goonberg used to mix every suffix into one price. Now each full scan also keeps every suffix's own listings and daily price, and:
  - **Deals** judge suffixed gear only against that suffix's usual price (its 14-day median, once listed on 3+ days), name the suffix, and count only its listings. A suffix seen too little gets no flip, and suffixed gear gets no rare finds or pop-ups, so a cheap bad suffix no longer looks like a bargain.
  - **Tooltips** show the hovered suffix's own price ("Market of the Owl"; Shift: lowest now and its usual price), or "(any suffix)" until that suffix has been seen.
  - Only your own full scans record suffixes (guild sync doesn't carry them yet). Suffixes not listed for 45 days are dropped.

## 0.48.0 - TradeSkillMaster prices

- **TradeSkillMaster prices.** With TSM installed, tooltips show its market value beside Goonberg's, and crafting uses it for any material or crafted item Goonberg has no recent price for. Recipes using it say "TSM price", and the material shows "TSM". Your own and your guild's scans always come first. TSM's prices are only read in game: never saved or sent to anyone. `/goon tsm` picks which TSM price (DBMarket by default) or turns it off, and the TSM line can be hidden in Options.
- **Goonberg knows your ruleset again.** The Nov 20 patch hid realm names from addons; it now reads the game's own rules instead, so Goonberg Data works without `/goon data pvp`.
- **History from before Nov 20 is back**, with your P&L, recipes and watchlist. Prices are now saved by region, ruleset and faction, so realms that share an Auction House share their history.
- **Cancelled and expired listings go away.** Your full scan now clears every listing it doesn't find. Before, one could stay if a guildmate's scan arrived since your last. Guild sync passes on what's gone too, once both of you update.
- **Cancelling an auction takes it off the Auctions tab at once.**
- **Rulesets no longer share saved prices.** Since Nov 20, characters of one faction on different rulesets did. What was saved then comes along when every character in it is known to play on one ruleset. Otherwise it's set aside: log in on the others, or type `/goon data claim` if they all are.

## 0.47.0 - Daily prices, kept separate

- **Goonberg Data's prices sit beside yours now, instead of being saved into your history.** Every price comes from whichever is newest: your scan, a guildmate's, or Blizzard's auction house data. Tooltips and the chart say which.
- **Nothing from Blizzard is kept or passed on.** Blizzard allows its data to be kept for 30 days, so Goonberg stops using it after 28. It's never written to your saved data, your ledger, guild sync or chat. Prices 0.46.0 saved are removed at the next login (days from Auctionator come back by themselves; older days from guildmates can go with them).
- **Only your own ruleset's prices.** Your realm's name decides. If it doesn't say, set it once for that realm with `/goon data pvp` (`normal`, `rp`, `rppvp`); without it you get none instead of the wrong ones.
- **The neutral AH's prices load when you first look at it**, so they cost nothing until then.
- **`/goon data`** shows how old they are; `/goon data off` goes back to scans only. `/goon market` still works and does the same.
- Goonberg Data is read every hour and goes back 21 days (it was every 3 hours and 14 days).

## 0.46.0 - Goonberg Data

- Daily prices for every item on the AH, like Goldwright Data: a separate
  "Goonberg Data" download, rebuilt every day from Blizzard's own auction data.
  It covers all three auction houses (Alliance, Horde and Booty Bay) and keeps
  14 days.
- The terminal loads only your faction's market and Booty Bay, and only when
  Goonberg Data is installed. Your own scans still win over it; prices that come
  from it are labelled "Goonberg Data".
- `/goon market` shows what's loaded. If your realm's ruleset isn't recognised,
  set it with `/goon market normal|pvp|rp|rppvp`.
- This brings back the daily price job that was taken out earlier today, now
  sampling every 3 hours and keeping each day's median, and with Booty Bay kept
  separate.

## 0.45.0 - A sidebar

- **The tabs moved to a sidebar** down the left of the window, styled like the Auction House's category list and in three groups: Market (Overview, Chart), Opportunities (Deals, Crafting, Loot) and Portfolio (Auctions, P&L, Ledger).
- **The window is a little wider** (and its smallest size too), to make room for it. Your saved size stays, unless it's under the new smallest one.
- **Removed: daily Blizzard prices** and `/goon market`. Prices come from your own scans and your guildmates', as before; guild sync is unchanged.

## 0.44.1 - A new icon

- **The minimap button has its own icon:** a gold coin with rising candles, instead of the goblin's face. Click, right-click and drag work as before.
- **The same icon shows in the AddOns list.**

## 0.44.0 - Quick sell

- **Sell your usual items in one click.** A new Quick sell panel beside the Auction House keeps a price and stack size per item. Set an item up once in the AH's Sell view (price each, how many per post, duration) and press **Save** on the panel. From then on, a click on its row posts it: no splitting stacks, no typing the price. Each click posts one auction; the game splits a bigger stack for you.
- **Or by command.** `/goon sell save Linen Cloth 25s x5` saves a preset without the Sell view, `/goon sell Linen Cloth` posts it (so it works in a macro too), `/goon sell list` shows them and `/goon sell remove Linen Cloth` takes one off. Shift + right-click a row also removes it.
- **`/goon sell ... x5` picks the right stack.** With a quantity, it posts from the smallest bag stack that has enough, instead of whichever comes first.
- Alt + drag moves the panel; `/goon sell panel off` hides it and `panel reset` puts it back.
- **Fixed: the reagent bag was left out.** Selling now finds items in your reagent bag, and the bags worth panel counts it. The bank worth panel read the reagent bag as your first bank bag and missed your last bank bag; it now reads the right bags (open the bank once to refresh it).

## 0.43.4 - Bags worth on the Combined Backpack

- **Fixed: the bags worth panel didn't show with the Combined Backpack** (all your bags in one window). It now sits just above it. Alt + drag still moves it anywhere.

## 0.43.3 - Ledgers that agree, and what your bags are worth

- **Fixed: partners' Ledger tabs could disagree on who owes whom.** If the game closed without saving (a crash, or closing it mid-session), your ledger went back to an older save, but your partner kept the trades you lost and never got the ones you made afterwards. Goonberg now notices this and sends your partner your whole ledger again, so both Ledger tabs show the same trades. You both need 0.43.3 for it to repair; press **Sync now** once while you're both online.
- **Bags worth beside your backpack.** With the game's own bags, a small panel next to the backpack shows what your bags would fetch at AH prices (only things you could sell). `/goon bags` prints it; `/goon bags off` hides the panel.
- **Move the bank and bags panels with Alt + drag.** They stay where you put them. `/goon bank reset` and `/goon bags reset` put them back.

## 0.43.2 - Pause means paused

- **Pause takes effect at once.** Trades from the moment you pause are left out, instead of an hour later. If your partner is still on 0.43.0 or 0.43.1, their pauses keep the old hour until they update.

## 0.43.1 - No more errors on the Ledger tab

- **Fixed: a flood of Lua errors on the Ledger tab.** Moving the mouse over the Trades list raised an error for every row since 0.42.0. Hovering now shows the trade's details again.

## 0.43.0 - Pause, and gold you pay each other

- **Pause for when you aren't working together.** Press Pause on the Ledger tab twice (the second press makes sure it wasn't a slip), or `/goon partner pause`, and trades from an hour later on are left out for both of you, until either of you presses Resume. The hour lets the mail for trades you made before the pause still arrive and count. Your partner needs this version to see the pause.
- **Gold you pay each other settles up.** Gold you trade or mail your partner, and gold they give you, is noted by itself and taken off what Settling Up says is owed. Note one the addon didn't see with `/goon partner paid 500g` or `got 500g`; `/goon partner payments` lists them, and `payments undo` takes back the last one.

## 0.42.0 - Settle up on the items you pick

- **Count only certain items.** Click items on the Ledger tab's By item view (or `/goon partner only <item>`) and the You, Partner, Together cards and Settling Up count just those. Other trades stay in the lists, faded. Click again to take one out; `/goon partner only clear` counts every item again.
- **Only on your side.** Like your split, your pick isn't sent to your partner, so agree on the items if you both settle from the Ledger tab.

## 0.41.1 - Buy quantity on the tooltip

- **The tooltip shows your quick-buy quantity.** An item with a buy cap now has a Buy quantity line under it: "20 or more" when you've set a minimum, "any" when you haven't. Turn it off under Options like the other lines.
- **`/goon quantity` is in the help.** It has always done the same as `/goon quant`; the command list now says so.

## 0.41.0 - A ledger you share with a partner

- **New Ledger tab.** Link up with one guildmate you trade with and you both see each other's Auction House purchases and sales in one list: who bought or sold what, how many, at what price each and in total. Not linked, it shows your own.
- **By item.** The same trades added up per item: what you paid, what your partner paid, what you paid together, what it sold for (after the AH cut) and the net. Hover an item for each player's quantities and average price.
- **Summed, and settled.** Cards for you, your partner and the two of you together (bought, sold, net) for Today, 7 days, 30 days, since you linked or all time, and a Settling Up line that says who owes whom for an even split. `/goon partner split 60` changes your share.
- **Linking up takes two.** Type a guildmate's name on the Ledger tab (or `/goon partner <name>`); it starts when they accept. Either of you can unlink at any time, which removes the other's trades from your saved data.
- **Only your partner gets your trades.** They go by addon whisper to that one player: AH purchases and sales, nothing else, and nothing to the guild. They are exchanged when you're both online, at login, after a mailbox visit, or with Sync now.
- **The window is a little wider** (and its smallest size too), to make room for the new tab.

## 0.40.6 - Mail on the way adds up

- **Fixed: wildly inflated gold in Mail on the way.** For a sold stack the game gives the whole amount coming, and Goonberg counted it as a price each, so a sold x32 was counted 32 times over. Sold auctions now show the same amount as "Incoming Amount" on the game's own Auctions tab.
- **The wrong numbers are cleared once when you update.** Mail on the way and Your auctions start empty and rebuild at your next Auction House visit. Listings you have up at that moment lose their recorded deposit.
- **Exact arrival times.** For a sale read from your auction list, "Arrives" now uses the game's own timer instead of an estimate.

## 0.40.5 - Partial sales

- **Fixed: a partial sale was reported as the whole stack.** When 3 of your 30 sold, the chat line said "Sold x30" with the whole stack's total, because the game's sale message only names the item. At the Auction House the line now waits a moment for your auction list and shows what really went, like "Sold x3 at 17s each, 51s total".
- **Away from the Auction House the line says what is known.** The game gives no quantity there, so a stack's line reads "part or all of your x30 at 17s each" instead of guessing.
- **Mail on the way is corrected.** A partial sale no longer counts the unsold part. The amount is put right the next time your auction list is read: straight away at the Auction House, otherwise on your next visit.
- **What's left of a stack keeps its times.** The remainder of a partly sold stack keeps when it was posted and when it ends, instead of showing as a new listing.

## 0.40.4 - No more stuck "Searching..."

- **A stuck search un-sticks itself.** When a commodity's list sits on "Searching..." for 3 seconds with no answer, Goonberg sends the search again for you, up to 3 times. It works for any commodity, with or without a buy cap, and the quick buy status line says when it has asked again.
- **The quick buy key un-sticks it too.** A press used to do nothing while the list was stuck on "Searching...", even though the status line said to press. Now it sends the search again.
- **Listing no longer gets in the way of your next search.** Goonberg used to ask the Auction House for your auction list right after every listing, and that could swallow the search you made next. It no longer does. Sale messages and deposits are unchanged; on the Auctions tab, a new listing's exact time left now fills in when you open the game's Auctions tab or come back to the Auction House.

## 0.40.3 - Quick buy confirms a readjusted price

- **The quick buy key clicks Buy Now after the price readjusts.** When the game changed the price while the buy popup was open, the key stopped and left the click to you, even for a tiny change. Now it confirms whatever the game quotes, as long as that is at or under your buy cap. Over your cap, the press still does nothing and the status line says the price is now over your cap.

## 0.40.2 - Buy caps need g, s or c

- **`/goon buycap` no longer guesses the unit.** A bare number like `/goon buycap 25` used to be read as 25 gold. Now it sets nothing and asks you to type `25g`, `25s` or `25c`, so a missed letter can't leave you with a cap 100 times too high. The cap you had stays as it was.

## 0.40.1 - Quick buy clears a dead popup

- **The quick buy key closes the "Okay" popup.** When the item sold before your buy went through, the game leaves a popup with only an Okay button, and the key used to stop there. Now the next press clicks Okay for you and the list refreshes by itself, so you can keep pressing. It works with the three-line and the four-line macro, and the status line says "no longer available" while the popup is up.

## 0.40.0 - Faster quick buy

- **The quick buy key can confirm the popup.** Add a fourth line to your macro, `/click GoonBuyOk LeftButton 1`, and a press while the buy popup is open clicks Buy Now for you: press to open the popup, press again to buy. One press never does both. `/goon quickbuy` shows the full macro. Leave the line out and confirming stays a mouse click, as before.
- **It won't confirm a worse price.** The key only confirms when the price the game quotes in the popup is no higher than the list showed. If it went up, the press does nothing and the status line asks you to confirm or cancel in the popup yourself.
- **The list refreshes by itself after a purchase,** so your next press can go straight to buying instead of refreshing first.
- **Minimum quantity.** `/goon quant 20` makes quick buy skip listings smaller than 20 and take the cheapest one of 20 or more, still only at or under your buy cap. It is one number for every item. `/goon quant 1` takes any size again, and the status line shows the minimum while one is set.

## 0.39.0 - Tooltip options

- **Choose what Goonberg adds to item tooltips.** A new Options button at the top left of the Goonberg window (or `/goon options`) turns the tooltip prices on or off as a whole, or line by line: Vendor, Vendor (ea), Market, Market (ea), Disenchant and Buy cap. With every line off, Goonberg adds nothing to the tooltip.
- **Price of one on a stack.** Hovering a stack now shows Vendor (ea) and Market (ea) under the whole-stack prices, so you don't need to hold Shift or do the maths.
- **Your buy cap is on the tooltip.** An item with a quick-buy cap shows it as a Buy cap line.
- **Coin icons in the sale line.** "Sold ..." in chat shows gold, silver and copper icons instead of the letters g, s and c.
- **Shorter sale line.** It now says what sold and for how much. What you get after the AH cut and when the mail lands are still on the Auctions tab under Mail on the way.

## 0.38.0 - One-press selling

- **Sell from a macro.** `/goon sell Linen Cloth 25s` posts that item from your bags at that price each while the Auction House is open. Add `x40` to post that many: without it, Goonberg posts all you have of a commodity, or one stack of anything else. Add `short`, `medium` or `long` for the duration (medium if you leave it out). Each press posts once.
- **A typo can't dump your stack.** A price far under Goonberg's market price isn't posted on the first press. Press again within 5 seconds to post it anyway.
- **Quick buy waits for a busy AH for you.** When the AH can't take a refresh yet, your press is held and sent the moment the AH allows, instead of asking you to press again. The status line says "refresh queued" while it waits.
- **Set a buy cap by name, or from the Sell view.** `/goon buycap Mageweave Cloth 2s50c` works from anywhere, and `/goon buycap 2s50c` now also picks up the item in the AH's sell slot.
- **The quick buy status line moved to the right** under the AH window, out from under the Buy, Sell and Auctions tabs.

## 0.37.0 - Overview filters and fixes

- **Fixed: wildly inflated gold on the Auctions tab.** 0.36.0 counted each auction's quantity twice, so Mail on the way and sale messages could show hundreds of times the real amount. Goonberg reads your auctions the way 0.35.0 did again. The wrong numbers are cleared once when you update: Mail on the way and Your auctions rebuild at your next Auction House visit.
- **Hide categories on Overview.** Tick any categories in the new Hide dropdown to leave them out of the list and the Top Gainer and Top Loser cards. Your choice is kept between sessions.
- **New Ammo category.** Arrows and bullets have their own category instead of "Other", so they're easy to hide.
- **Price filter on Overview.** Type a min, a max or both (per unit, like `1g50s`, `75s` or `1.5` for gold).
- **Filter names sit above their boxes,** so the whole filter row fits even in a narrow window.
- **Quick buy skips your own auctions.** Posting under your cap no longer leaves the key trying to buy your own stack instead of refreshing. If someone else's listing behind yours is under the cap, that's the one it opens.
- **Moving the Buy popup works on more clients.** Alt-drag now grabs a popup whose background is built as a button (Buy Now and Cancel are still never grabbed). If it still won't move, `/goon buypopup move` shows a box you drag to where the popup should open.

## 0.36.0 - Quick buy

- **Quick buy key (Auction House commodities).** Open an item and set its cap with `/goon buycap 1g50s` (each item has its own cap; `/goon buycap off` clears it). Then make a macro of these three lines and press it as often as you like:
  ```
  /click GoonBuy
  /click GoonBuyRow LeftButton 1
  /click GoonBuyBtn LeftButton 1
  ```
  Each press does one step: it refreshes the list, or, when the list is fresh and the cheapest price is at or under your cap, opens the game's buy popup for you to confirm. Presses while results are on the way or the popup is open do nothing, so mashing the key never keeps restarting the search. A line under the AH window says what it's doing. `/goon quickbuy` shows the macro in game.
- **Move any popup at the AH, including the Buy dialog.** Hold Alt and drag it by its background; it opens there from then on. It never starts on a button, so dragging can't press Buy. `/goon buypopup reset` puts them back.
- **Sale messages name quantity and price for new auctions.** Goonberg now records each auction the moment you post it, so a quick sale says how many sold, the price each and the total. The list is read again after each post and each sale while you're at the AH.

## 0.35.0

- **The game's sold message now says what you got.** "A buyer has been found for your auction of X" is replaced in chat with what sold, how many, for how much, and when the mail arrives. This now works on clients that print the notice straight to chat. Two identical sales at once count as two. `/goon sales off` shows the game's line instead; `/goon sales debug` shows auction chat lines raw, for reporting a line Goonberg misses.
- **Sold auctions move to Mail on the way.** They leave Your auctions the moment they sell.
- **Fee and Deposit columns** on Your auctions. Fee is the AH cut if it sells. Deposit is what you paid to post it: Goonberg notes it as you post, so auctions posted before this version show "-".
- **"You get" includes your deposit back** when it's known, and the neutral AH's cut is now 15% (it was counted as 5%).
- **Move the buy confirmation.** Drag the Auction House's buy, buyout or bid confirmation anywhere and it opens there from then on. Other popups still open where the game puts them. `/goon buypopup reset` puts it back.

## 0.34.0 - Your auctions

- **New Auctions tab.** See the auctions you have up: quantity, price each, buyout, current bid and when each one ends. Sort by any column; hover a row for details. Goonberg reads your auctions each time you visit the Auction House (or press Refresh while you're there), so the list stays useful after you walk away.
- **Mail on the way.** The same tab lists the gold and returned items heading to your mailbox: what sold, the amount before and after the AH cut, and when it should arrive. Entries clear when you open your mailbox.
- **A chat message when something sells.** When one of your auctions sells, a line in your chat says what sold, how many and for how much (and what you get after the AH cut). `/goon sales off` turns these off; `/goon sales on` brings them back.
- **Smoother play.** Less work when AH scans come in (yours and guildmates'), when guild sync data arrives, and at the end of every scan, so the game should hitch less while Goonberg is busy.
- The window shows the Goonberg version in its bottom left corner.

## 0.33.1

- **Your bank's worth is now on the bank window itself.** Open your bank and a small panel under the game's bank window shows what's in it at AH prices (the market picked in Goonberg). Hover it for item by item, unpriced and soulbound counts, and your other characters' banks with a total. With a bag addon that replaces the bank window, the panel shows at the top of the screen instead; drag it where you like. `/goon bank off` hides it (`on` brings it back); `/goon bank` still prints the breakdown in chat.
- The P&L card's Farming panel is back to "Bags worth ... at market".

## 0.33.0

- **Your bank's worth at AH prices.** The P&L card's Farming panel now reads "Bags X · Bank Y at market". The game only shows your bank at a banker, so Goonberg keeps a copy each time you open it (and when anything in it changes while it's open) and values that copy at today's prices, for the market you're viewing. Like bags, only things you could sell count (not soulbound items, not items without an AH price).
- Hover that line for your bank item by item (most valuable first), when it was last seen, and your other characters' banks on the realm with a total.
- `/goon bank` prints the same in chat.

## 0.32.0 - Booty Bay prices, kept apart

- **Your faction's AH and the neutral AH (Booty Bay, Gadgetzan, Everlook) are now separate markets.** Before, a scan at a neutral AH went into your faction's prices, so one Booty Bay scan could throw off Deals, Crafting and the charts. Now each keeps its own prices, scans and history.
- **Market selector** in the window's header: "Horde AH" / "Alliance AH" or "Neutral AH (Booty Bay)". Every tab (Overview, Deals, Loot, Chart, Crafting, P&L values, tooltips) shows the market you pick. At a neutral AH it switches by itself (the goblin auctioneers belong to no faction) and switches back when you leave.
- A scan stays with the auction house it was read at, even if it finishes after you've walked away or switched the view.
- **Guild sync:** neutral scans are shared on their own channel, so they reach guildmates' Booty Bay market and never their faction prices (versions before 0.32 don't listen to it, so they can't mix them in either). Price history, catch-ups and the login scan stay on your faction's market.
- Your P&L, recipes, watchlist and the leaderboard are the same whichever market you look at. Price alerts only fire on scans of your faction's AH.
- Neutral prices already mixed into your faction's history before this version can't be told apart; scans from now on are clean.

## 0.31.0 - Guild leaderboard

- **New: Leaderboard (P&L tab > Leaderboard).** Who in your guild makes the most on the AH: guildmates ranked by total made, with their flipping, farming and number of sales, for today, the last 7 days or the last 30 days. Gold, silver and bronze for the top three; sort by any column; hover a row for the breakdown.
- **Opt-in.** Nobody is on the board unless they choose to be: press "Share my totals" (or `/goon share on`). What's shared is only those totals, never your trades, your gold or your bags. "Stop sharing" (or `/goon share off`) takes your row off everyone's board. Your own row is always shown to you, marked private until you share.
- Totals refresh when you open the board ("Ask the guild" asks again) and at most every 5 minutes while you trade. A "today" from yesterday isn't ranked today.
- Guildmates need 0.31.0 or newer to share or see the board.

## 0.30.0

- **Goonberg tells you when there's a newer version.** When a guildmate runs a newer Goonberg than yours, you get a green line in chat saying which version is out and how to update (your addon manager, or the GitHub releases page). The main window shows "Update available" in its title bar (hover it for how to update), and every login reminds you until you've updated. `/goon sync` mentions it too. It learns about new versions from guildmates' hellos, since addons can't check the internet themselves.

## 0.29.4

- **Guild scans arrive in seconds, not 15–20 minutes.** Guildmates' scans were waiting behind hundreds of price-history messages:
  - **Goonberg recognizes its own messages again** on servers where addon chat names players with a surname ("Trenjamin Fentinyahoo" while your character is "Trenjamin"). It used to take its own messages for a guildmate's: it answered its own history requests with minutes of whispers to itself, and `/goon sync` listed you as a guildmate.
  - **Scans go first.** Your scans, the scan a guildmate gets at login and short notices go out ahead of any price history or catch-up you're sending.
  - **One guildmate answers each history request again.** The "I'm answering" notice now goes out right away instead of waiting in line, so the others hear it in time and stand down (three or four of them used to send the same history). A guildmate already busy sending leaves the answer to someone who isn't.
- Guildmates running Goonberg are remembered for a day across `/reload` and relogs, so your scans keep going out after a reload.

## 0.29.3

- **Fixed: a guildmate's scans sometimes never reached the guild.** Goonberg only sends a scan when it knows another guildmate runs Goonberg, and it learns that from the hello everyone says at login. Guildmates answered your hello only once a day, so after a `/reload` or relog your Goonberg could think nobody was listening and keep your scans to itself, with no message. Now every hello gets an answer. The guildmates who scan need this version for it to help.

## 0.29.2

- **Disenchant deals show how fast each mat sells.** Hover a Disenchant deal to see every material, its chance, and how many sell a day. The slowest one is in orange, since it limits how many of the deal are worth buying. The Sold/Day column on these rows was already about the mats: how many of these items' worth of mats sell a day.
- Sold/Day keeps a decimal under 10, so 0.4 no longer shows as 0.

## 0.29.1

- **"No player named ... is currently playing" spam: more safety nets.** That line appears in the chat of whoever is answering a guildmate who logged off, so a guildmate on an old version keeps seeing it even after you update. Now:
  - Goonberg tells you, once, which guildmates run a version that still spams (before 0.28.1), and `/goon sync` lists everyone's version, old ones in red. Ask them to update.
  - Before and during a long whispered answer it asks the server for a fresh guild roster, so someone who logged off is noticed within seconds even without guild online/offline notices.
  - Any system message naming the guildmate being answered stops the answer and is hidden, whatever its wording (the normal "has gone offline" notice still shows).

## 0.29.0

- **Deals fill in when you log in.** Goonberg asks your guild for its newest scan, and a guildmate who has one sends it to you automatically (nobody has to do anything). You no longer wait for someone to open the AH before Deals shows anything. Deals still only lists scans under an hour old, since older auctions are probably gone. Your guildmates need 0.29.0 too. `/goon sync scan` asks again.

## 0.28.1

- **Fixed: "No player named ... is currently playing" spam when a guildmate logs off.** When a guildmate asks for price history (or for what they missed while offline), Goonberg answers them directly with a few hundred small messages. If they logged off partway through, every message still waiting made the game print that line, for minutes. Now the rest of their answer is dropped the moment they go offline (from the guild's "has gone offline" message, the guild roster, or the first "No player named"), and that line is hidden when it's about Goonberg's own messages. Your own typed whispers still show it.

## 0.28.0

**Looks like part of the game.** Goonberg Terminal now uses WoW's own window pieces wherever the game has them, and is easier to read.

- **The game's own controls:** red buttons, dropdowns, search boxes, tabs on the window and small tabs for views (Summary / Positions, Overview / Recipes, Items / Dungeons), checkboxes for on/off options (MA 7/25, Usual price, Watch), and the game's scroll bars with arrows.
- **Panels have the tooltip's border.** The P&L share card has the gold dialog border.
- **Coin icons for money**, like your bags, so gold, silver and copper can't be mixed up. Chat messages and price boxes still use g/s/c. Money columns line up on the right, and only show copper when nothing in the column reaches 1 gold.
- **Easier to scan:** Title Case instead of ALL CAPS, numbers a size larger, stripes on every other row, and the AH's own highlight on the row under the mouse. The item on the chart and the open recipe get the game's selection glow. Gold is kept for headings and what's selected; each Deals row has one green number, its profit.
- **Plain colored text** for the chart's change and the P&L ROI, instead of colored boxes.
- **Loot and Positions** use the quest log's +/- to open and close groups. The Loot footer fits on one line; hover it for where drop chances come from.
- **P&L:** the trade types are explained in the Type header's tooltip. The old-trades notice is a warning icon with text.
- **Fixed: "Item 8156" instead of a name.** Names fill in as soon as the game loads the item (Deals, Overview, Crafting), and the P&L never saves a stand-in name for a craft or its materials.
- **Fixed:** the chart's "Back to now" button covered "Usual price". It now sits in the chart's corner.

## 0.27.1

- **No more deal pop-ups when a guildmate scans.** Their prices still update the Deals tab, quietly; the "new deals" pop-up (and its sound) only comes after your own scans. Want them back? `/goon deals guildalerts on` (`off` to undo). Price alerts you set on an item are unchanged.

## 0.27.0 - Smoother, tighter charts

- **Tighter candles.** Candle size now follows the chart's width (about 8 px per candle) instead of a fixed 48 at most: a week is 3-hour candles instead of 6-hour ones. Bodies are thinner with a gap between every candle, and lines and moving averages are thinner too.
- **Dragging is smooth.** The chart follows the mouse every frame instead of jumping a half candle at a time, and candles sit on fixed clock times (2:00, 4:00, ...) so they slide instead of regrouping while you move. Candles at the edges are cut cleanly.
- **Finer zoom.** Each scroll step zooms 15% (was 25-33%), around the cursor.
- **Faster.** Candles are built once per size and reused until new prices arrive; the crosshair does no work while the mouse is still.
- **Easier to use.** Double-click the chart to go back to the timeframe you picked, ending now. The controls are always shown under the chart, along with the candle size. Time labels sit on round times (midnight, 6:00...) and slide with the chart; moving averages start at the left edge.

## 0.26.2 - Imported prices no longer replace your scans

- **Fixed: crafting (and anything else using the current price) could show a price far below the AH.** Auctionator only keeps the lowest single listing it saw each day. When it had a day you hadn't scanned, that one listing (often a cheap auction bought right away) became the item's current price, so Heavy Hide could show 2s while the AH was at 12s. Imported days still go into the history and charts, but they only become the current price when you (or a guildmate) haven't scanned the item in the last 2 days. Prices already replaced this way are restored from your own scan the first time you log in.
- **New: `/goon price [item]`** shows every source behind an item's price: the current market price and where it came from (your scan, a guildmate, Auctionator), the cheapest listings, recent history, any recorded vendor price, and what crafting uses. `/goon price [item] forget vendor` drops a wrong vendor price.
- Crafting labels materials priced from Auctionator ("AUCTIONATOR" on the material line, and a note in the recipe tooltip).

## 0.26.1 - Crafting values match the AH

- **AH PRICE column shows what the AH shows**: the lowest listing for what one craft makes (before, "Sells for" was already minus the 5% AH cut, so it never matched the AH). Profit is still after the cut; hover a recipe for the full breakdown: AH price, AH cut, what you get, materials, profit.
- **Materials cost what buying them costs now.** The exact amount a recipe needs is priced from the listings in your latest scan, cheapest first (3 leather when 2 are listed at 50c and the rest at 80c = 1s 80c), instead of an average of the cheapest 15% of the whole market. Older data falls back to the market price; vendor materials are unchanged.
- **Old prices are labelled.** A recipe says "none listed now" when its item wasn't on the AH in your latest scan, "a material isn't listed now" for a material, or "prices 3 d old" when a price is over a day old. Material lines say "AH · 3 d old" / "AH · none now".
- Optional material slots, if the profession window reports any, no longer count toward a recipe's cost.

## 0.26.0 - More accurate disenchant deals

Disenchant deals now try harder to be money you can actually make, not just money on paper.

- **Won't count more than you can sell.** A disenchant deal only counts as many units as the AH buys the materials for in 2 days. Buying 50 pieces of gear can mean 55+ dust to sell; if the market takes 10 items' worth a day, only 20 count, and the Units column shows `20/50` in orange.
- **Sold/day means the materials.** For disenchant deals, Sold/day (and the Sells daily filter) is how many items' worth of materials the AH takes a day, not how fast the gear sells.
- **Fresh material prices only.** Disenchant deals use material prices from the last day (gear prices were already live).
- **Tooltips use last known prices.** A tooltip's disenchant value now uses each material's last known price however old it is (before, anything over 7 days showed as no price), and says how old when it's over a day: `Disenchant (mats 3 d ago)`. Hold Shift for each material's age.
- **Likely range.** Hover a disenchant deal for the profit you'd land in 8 times out of 10 (shards are luck). It turns orange when that range dips below zero.
- **Learns from your disenchants.** Every disenchant you do is recorded: what kind of gear went in, what came out. Those numbers blend into the table's odds and amounts: after 20 of one kind it's half yours, after 100 mostly yours. Tooltips and `/goon de` say how many back an item.
- **Safer defaults.** Disenchant deals need a 10%+ margin, even on the 5% setting. The shard chance on greens is 4% (the middle of the guide's 3-5%), down from 5%.
- A rare extra with no recent price (the 0.5% Nexus Crystal from high-level blues) no longer hides a disenchant value.

## 0.25.1

- **Disenchant deals only list items that can be disenchanted.** Some gear can't be disenchanted at all (Greater/Lesser Magic and Mystic Wands, the Twilight Cultist set, PvP rewards, ...). Goonberg Terminal now knows all 1,350 of them from the classic item data (Blizzard's "no disenchant" flag plus items with no disenchant loot), so they no longer show as Disenchant deals or get a disenchant value in tooltips. Checked against every one of the 10,540 weapons and armor pieces in the game: none that can't be disenchanted is listed.
- **Learns from WoW Forever.** If a disenchant works on an item, or the game says "Item cannot be disenchanted", Goonberg Terminal remembers it and the Deals tab updates. That covers anything Forever does differently.

## 0.25.0 - P&L accuracy fixes

**Fixed (these made P&L numbers wrong):**
- **Stack sizes.** The AH invoice's item count was read from the wrong field, so every stack was saved as 1 item and profit per sale could be far off. Now read correctly (with the attached item or the mail subject as a fallback).
- **Double counting.** Opening the mailbox before WoW had loaded it could make AH mail still in your inbox count again. Each mail is now recognised by what it's for and when it was sent, so it's counted exactly once.
- **Crafts.** One "You create" message is one craft; recipes that make 1-3 no longer use the wrong amount of materials.
- **Held forever.** Crafted and disenchanted items you equip, use or vendor now leave "holding".
- **Vendor sales.** Selling bought (or crafted-from-bought) items to a vendor is recorded at the vendor price (buying back undoes it).
- **Total made = real gold.** With your own mats at market price, their value was a cost on the Flipping side but never added back. It now counts as Farming income, so Flipping + Farming is exactly the gold you made.
- **Positions match Summary** for a period: only sales in the period count.
- **Deals tab tagging** only counts purchases made after you opened the deal.
- An item whose name hadn't loaded could break the P&L.

**Old data:** trades saved before 0.25 have the wrong quantity. Any whose mail is still in your mailbox are fixed automatically; the rest are flagged, and a notice lets you leave them out of every number.

**Easier to read:**
- Hover any trade for what happened in plain words: price each, AH cut, what those units cost, profit and return.
- Hover the Flipping / Farming panels for how they're worked out.
- "Mail read 2 h ago" shows how fresh the numbers are.
- Farming shows what your own mats earned through crafts you sold.

## 0.24.0

- **New: Positions (P&L tab → Positions).** Your AH trading as a broker's trade history. Each position is one chain from buying to selling: what you bought and at what price, what you crafted or disenchanted it into, what you sold it for, and the P&L. Click a position to see every step with its price per unit and the profit of each sale.
  - Stats up top: realized P&L, win rate, return, open positions (cost vs worth now, after the AH cut) and your best position.
  - Filter All / Open / Closed, pick the period, sort by any column.
  - Units from several purchases that go into the same craft or sale join one position, which closes once nothing is left (like a stock position going flat).
- **Disenchanting is tracked.** Disenchant something you bought on the AH and its cost moves onto the dust, essences and shards (split by what each is worth), so selling them closes the position with a real P&L. Shows as "DE'd" in Recent trades.
- The P&L card moved down a little to make room for the Summary / Positions switch.

## 0.23.0

- **Tracks what you buy on the AH and then use yourself.** Drink a potion, equip a piece of gear, burn mats on an enchant or disenchant something you bought, and the P&L logs it as **Used** (with what those units cost you) instead of leaving it in "holding" forever. Uses don't count against your flipping profit.
  - Only units you actually bought count: if you had 5 bought potions and 3 farmed ones, drinking all 8 logs 5.
  - Putting things in the bank, mailing, trading, vendoring or posting on the AH isn't "using". Neither is crafting (that's already a craft), holding an item on the cursor, or taking gear off and back on.
  - New **Used** filter in Recent trades; the Flipping panel shows "Used yourself" next to what you're still holding.

## 0.22.2

- **Crafting page updates properly.** Clicking a profession on the crafting overview now also moves the highlight on the profession buttons, so the buttons and the recipe list always agree. Newly learned recipes and professions show up without reopening the window.
- **Crafting page is faster.** Price-history lookups are much quicker, and the crafting overview is reused until new prices, recipes, sales or vendor prices come in, so switching tabs and re-sorting no longer stutter (about 120 ms down to 1–2 ms with 500 recipes).

## 0.22.1

- **Loot tab: every dungeon starts closed.** You see one line per dungeon (level range, item count, best drop, gold per run); click it to open its drops, click again to close. "Expand all" opens them all.
  - While you search, or after picking a dungeon in the Dungeons view, the matching dungeons open by themselves so the results aren't hidden.
  - Closed dungeons show a right arrow, open ones a down arrow.

## 0.22.0

- **Loot tab organised by dungeon, lowest level first.** The Items view is now one section per dungeon (Ragefire Chasm and Hall of Thanes at 13-18 first, up to Upper Blackrock Spire at 59-60), each with a header showing its level range, how many sellable drops it has, its best drop and what a run is worth. Its drops are listed underneath; the column headers sort the drops inside each dungeon.
  - Click a dungeon's header to fold it away (or open it again); **Collapse all / Expand all** does every dungeon at once.
  - Inside a section, "Drops from" shows just the boss (or trash, or chest).
  - Filters and search still work: dungeons with nothing matching are left out.
- **Dungeons view** has a Level column and is ordered by level (click any header to sort differently).

## 0.21.0

- **Crafting counts in the P&L.** When you craft ("You create: ..." in chat), Goonberg looks up the recipe and uses up the materials you bought on the AH (oldest first), moving their cost onto what you made. Selling it is then a **Crafted** flip with its real profit, not a "Farmed" sale, and the bought materials no longer sit in "holding".
  - Materials you gathered yourself count at **market price** (default: profit shows whether crafting beat selling the mats) or as **free**: switch it with "Own mats in crafts" on the P&L. Vendor materials always count at the vendor price.
  - The Flipping panel shows "Crafted: N sales +X (ROI)". Recent trades show **Made** (a craft, with what its materials cost) and **Crafted** (selling it); both appear under the Flips filter.
  - Works for crafts made from this version on, for recipes the Crafting tab knows (open each profession window once).

## 0.20.0

- **P&L split into Flipping and Farming.**
  - **Total made on the AH** on top: flipping profit plus farming income.
  - **Flipping** (bought and sold on the AH): profit, ROI, sold for / cost / AH cut, flips sold and your best one, and what you're still holding.
  - **Farming** (found, looted or crafted, then sold): income after the AH cut, sold for / AH cut / number of sales, your top seller, and what your bags are worth at market.
  - **Deals tab tracking:** clicking a deal to find it on the AH remembers it; buying it within 3 days tags the purchase, and when you sell it the card shows "Deals tab: N flips +X (ROI)". So you can see whether the Deals tab's picks really pay.
  - **Recent trades** are labelled Flip, Flip+ (partly bought), Farmed, Bought or Deal, with filter chips (All / Flips / Farmed / Bought).
  - "Share in chat" sends the total with both halves.
  - The "Flips only / All sales" switch is gone: both are always shown.

## 0.19.0

- **Scroll bars** on every list (Overview, Deals, Loot, Crafting recipes, P&L trades, Chart watchlist): the thumb shows where you are and how much of the list you see. Drag it, or click above/below it to jump a page. It hides when everything fits.
- **Click any column header to sort**, click it again to reverse, everywhere:
  - **Deals:** item, type, buy at, sell for, profit each, margin, units, total profit, sold/day (replaces the "Sort by" buttons).
  - **Loot:** item, drops from, req, chance, AH value, per kill, kills; and in Dungeons: dungeon, most valuable drop, bosses, runs, items to sell, gold per clear (replaces the "Sort by" buttons).
  - **Crafting:** recipe list (item, cost, sells for, profit, margin, sold/day; replaces the "Sort by" buttons), By profession, and both profitability lists.
  - **P&L:** recent trades now have a header row (date, type, item, amount).
  - **Chart:** the watchlist (item, price, 7-day change).
  - The sorted column is gold with an arrow; hover a header to see what a click does.
- The status line at the top is shorter ("Scanned 5m ago") and can no longer run into the tabs.

## 0.18.3

- **Fixed: the Loot list jumped back to the top while you scrolled.** It refreshes as the game loads item info in the background (and on new kills and scans), and every refresh reset the scroll. It now goes back to the top only when you change the view, a filter, the sort or the search.
- Same fix for the P&L trade list, which jumped to the top when new AH mail was read.

## 0.18.2

- **Loot tab now has every dungeon drop in the WoW Forever data, trash included.** The bundled tables only had bosses; most rare Bind on Equip drops come from trash. Added:
  - **Trash tables for 26 dungeons** (520 items) with their drop chance per trash mob, shown as "Trash (any mob)".
  - **Chests and other objects** (Dire Maul Tribute, Knot Thimblejack's Cache, Stratholme plans and more: 47 items), shown as "(chest)" and counted in gold per run.
  - Checked against the full Forever data: no item is missing now. 492 blue or epic drops at 5% or less are included, 291 of them from trash.
- Drop chances under 1% show two decimals (0.03%), so very rare drops don't read as 0.0%.
- Gold per run counts bosses and chests only; trash chances are per mob.

## 0.18.1

- **Loot tab comes pre-filled.** WoW Forever loot tables now ship with the addon: 29 dungeons (including Hall of Thanes, Ruins of Lordaeron, Excavation Site and City of Dalaran), 252 bosses, 1,426 items and 1,118 drop chances, from Dungeon Codex (AtlasLootClassic boss loot, foreverchanges.pro Forever drop chances). No need to re-run dungeons.
  - Your and your guild's kills keep refining them: a listed chance weighs as much as 20 kills, so real data takes over as it builds up. The tooltip shows both.
  - Bosses are now recognised by their creature, so kills count even without an encounter event. Kills recorded in 0.18.0 are merged in by boss name.
  - Rare spawns are marked in "Drops from".
- **Goonberg Terminal is now GPL-2.0** (as required by the loot data). See Credits in the README.
- Fixed: a boss in the loot tables could be filed under its encounter instead of its creature.

## 0.18.0

- **New Loot tab** (`/goon loot`): dungeon drops you can sell on the AH, where they drop, how often, and what they're worth.
  - **Items:** each drop with the boss and dungeon it comes from, required level, drop chance, AH value, average gold per kill, and how many kills the chance is based on. Filters for **Twink gear** (Bind on Equip gear that sells for real money in its 19/29/39/49 bracket), **Rare drops** (5% or less and 5g+, or any epic), and **Recipes & mats**.
  - **Dungeons:** what a full run is worth on average from sellable boss drops, and its most valuable drop. Click a dungeon to see its items.
  - Only Bind on Equip and unbound items are listed; Bind on Pickup and quest items never are.
  - **Drop chances are learned from real kills**, since WoW Forever reworked every loot table and none are published: each boss you loot in a dungeon is a kill, and its green-or-better drops are counted. Guildmates' kills arrive through guild sync, and a kill looted by several of you still counts once. Trash drops are listed per dungeon as "seen N times".
  - Dungeons, bosses and any loot the **Adventure Guide** lists show up before anyone has seen them drop.

## 0.17.1

- **P&L counts flips only (new default).** A sale only counts when you bought that item on the AH first: each sale is matched to your earlier purchases of the same item, oldest first, and its profit is what you got after the AH cut minus what those units cost. Items you farmed, crafted or looted and sold aren't counted (they show greyed as "Farmed" in Recent trades), and purchases you haven't sold yet show as "Holding". A sale this week can use stock you bought earlier.
  - **All sales** (the old view) is one click away, under the period buttons.
  - The card reads **Sold / Cost / AH cut**, ROI is profit on what the flips cost, and "Share in chat" says "flips".

## 0.17.0

- **Easier to read, everywhere.**
  - Money shows its units in coin colours (gold, silver, copper), the way the game does, and drops units that add nothing ("5s" instead of "5s 00c"). Prices in tables are white, so gold is left for what matters.
  - No text smaller than 11 points; numbers are sized to sit level with words.
  - **Deals:** the toolbar is now two tidy rows (what to show; minimum margin and sort), so the Disenchant filter no longer hides under the search box. Columns are evenly spaced, renamed Profit each / Total profit, and the type reads as a word (Flip, Vendor, Rare, Disenchant). "Sells daily" explains itself on hover.
  - **Chart:** on a narrow window the chart style and indicator buttons wrap onto a second row instead of running off the edge.
  - **Overview:** the sort arrow sits beside its own column, cards have more room, shorter notes.
  - **Crafting:** the summary cards no longer overlap their notes; a profession's best recipe moved into the row's tooltip.
  - Status lines use a "·" separator throughout.

## 0.16.0

- **Daily prices from Blizzard.** Blizzard's auction house API now covers WoW Forever, and a daily GitHub workflow turns it into 60 days of prices for every market (region, ruleset and faction). New installs and markets nobody in your guild scans start with full charts, fair values and deal checks. Your own scans and guild data always come first: Blizzard's days only fill the gaps.
  - Each market ships as a small load-on-demand addon (GoonbergData_...), and only yours is loaded, during the loading screen and only when it's newer.
  - **/goon market** shows your market. If Goonberg can't tell your ruleset from the realm name, set it once with /goon market normal | pvp | rp | rppvp.
  - The **Latest prices (daily)** release on GitHub always has the newest data.

## 0.15.4

- **Cleaner item tooltip.** Three lines: **Vendor**, **Market** and **Disenchant** (gear only), for the whole stack, with the one that pays the most in green (after the 5% AH cut). How fresh the price is shows next to "Goonberg". Hold **Shift** for the details: price each, lowest listing, 7-day change, sales per day and what the item disenchants into.

## 0.15.3

- **Fixed: scans that never finished.**
  - An error while reading the AH (for example one auction the client couldn't read) left the scan stuck on "processing" until a /reload. Bad auctions are now skipped, and any other error stops the scan cleanly with a message, so /goon scan works again straight away.
  - If the AH first answered with an empty list, the scan "finished" with 0 auctions, marked everything as sold out and then ignored the real data. It now waits for the real list.
  - On a slow realm the scan was asked for again after 90 seconds, though Blizzard's 15-minute limit had already started. It now waits up to 3 minutes, never re-asks within 15 minutes, and still reads a scan that arrives late.
  - A scan with far fewer items than the last one no longer counts the missing items as sold.
  - One broken event handler no longer stops the rest (deals, alerts, guild sync) from running after a scan.
- **Shared price history (groundwork).** The addon can now ship daily prices for the last 60 days in `Seed\Data.lua`, added to your history at login (never over days you already have). `tools/build_seed.py` builds that file from SavedVariables, keeping prices only. The file is empty in this version.

## 0.15.2

- **Much less lag after logging in and when opening the window.**
  - The overview now builds in the background, a little each frame, instead of all at once (on a 6,500-item realm opening the window went from about 0.5 s frozen to about 6 ms). Small realms still build instantly.
  - Item stats are worked out in one pass over the last two weeks instead of seven passes over the whole history (about 40% faster; tooltips too).
  - The Auctionator import at login skips items it already imported and stops after about 6 ms each frame (worst frame went from about 640 ms to about 35 ms).
  - The deal finder also limits itself to about 6 ms per frame.
  - Sorting and searching the overview are about twice as fast (item names and sort values are worked out once).

## 0.15.1

- **Fixed: items not on the AH showed big % changes.** Items with 0 listings now show "-" instead of a change between two old listings, and can't top the gainers/losers.
- **Fixed: the Goonberg Index could slide on noise** (it fell ~50% in an hour on real data). It now only uses deep, liquid trade goods (no gear; 20+ listed in both scans; 20+ sold in a week), and each item's move counts at most -20%/+25% per scan. The index restarts at 100 with the new method.
- **Thin markets** (1-2 listings) are shown with a grey %, sort after real markets when sorting by change, and are kept off the Gainers/Losers filters and the top gainer/loser cards (which now need 5+ listed).

## 0.15.0

- **Interactive charts (TradingView-style).**
  - Crosshair with price and time tags, and a live legend (O/H/L/C, change, est. sold).
  - Mouse wheel zooms around the cursor; click-drag pans back in time; **Back to now** returns.
  - Candles, Line or Area; **MA 7/25** moving averages; optional **usual price** and **typical low** lines.
  - **Right-click** the chart to set a price alert there; **drag** an alert line to move it.
  - The header's change, high, low and est. sold follow the window you're looking at.
- **Fixed: chart timeframes overlapping the item name.** With 8 timeframe buttons on the title row, names got squashed and, on narrow windows, covered. The timeframes now sit in the chart's own top bar.
- **Fixed: when looking at a past window, scans after its end were drawn into its last candle.**
- **Lighter guild sync** (Blizzard's addon policy asks addons not to burden realm performance):
  - Sends nothing at all unless a guildmate runs Goonberg (guildmates greet each other at login).
  - Sends only items whose price or quantity changed since the last broadcast (unchanged ones at most every 2 hours), capped at 600 per scan. A repeat scan with unchanged prices now sends nothing.
  - History for newcomers and catch-up send fewer items and points.

## 0.14.0

- **Rare finds.** Seldom-listed items worth 5g+ that show up at least 20% under their usual price (60-day median) **and** under the cheapest they typically go for (their 10th-percentile day). The second check means items that normally swing a lot don't trigger it. Needs 3+ separate days of history; labelled **RARE** (solid, 6+ days) or **RARE?** (thin), in orange when the whole item is trending down. A new **Rare** filter on the Deals tab and its own pop-up for each new find. `/goon rare` to view and change the rules.
- **Market value now works like TradeSkillMaster's**: a 14-day average of daily prices, counting the latest 3 days triple (was a 7-day median). Flips are judged against it.
- Rarity uses how many days anything was scanned, from your scans, guild scans and the Auctionator import.

## 0.13.1

**Disenchanting accuracy**
- **Uses the WoW Forever disenchanting table, by required level.** Forever's table goes by the item's "Requires Level", not its item level; using item level put a lot of gear in the wrong tier. The bands, materials and quantities now match the Forever table (e.g. required level 21-25 gives 1-2 Soul Dust, 56-60 gives 2-5 Illusion Dust and 1-3 Greater Eternal Essence).
- **Rare gear** gives its band's shard, with the ~0.5% Nexus Crystal chance from level 51. **Epic gear** gives a shard up to level 50 and Nexus Crystals above.
- **Low-level gear** (level 10 and below) has no shard; dust and essence share the chances.
- **Shirts, tabards, bags and quivers** are no longer shown as disenchantable.
- **Materials are valued at what they'd really sell for**: the lower of their market price and the cheapest listing now, and only if seen in the last 7 days.
- **Essences** count at the better of selling as-is or combining/splitting 3:1 (lesser and greater).
- **"Better than AH"** hints compare like with like: what the item would sell for vs. what its materials would sell for (both lose the same 5% AH cut). The vendor hint also uses the realistic sale price.

## 0.13.0

**Accuracy pass**
- **% changes are never measured over the wrong period.** "24h %" now needs a price from 24-48 hours earlier (likewise for every timeframe). Before, a new item could show a "24h" change that was really 3 hours, or a "7d" change that was really 1 day. Changes are also measured back from the item's latest price, so an item last seen yesterday isn't compared across a gap.
- **Est. sold per day is much more accurate.** It now divides by the time actually watched (scans no more than 12 hours apart) instead of calendar days, so imported Auctionator days and nights without scans no longer drag it down. This feeds tooltips, crafting, deals and the Goonberg Index weights.
- **Deals: realistic relist price.** If other sellers are already listed under the fair value, a flip is priced at what you'd actually relist for (just under them), not the fair value.
- **Crafting: realistic sale price.** A crafted item is valued at the lower of its market price and the cheapest listing right now, since that's what you'd have to match. Prices older than 7 days are no longer used (the recipe shows "?" until the item is seen again).
- **Crafting overview:** "getting more / less profitable" compares like with like, and historical prices must be from within 2 days of the date.
- **Overview "listings on AH"** only counts items from a recent scan, not leftovers from old ones.

**Other**
- Removed the 7-day trend line column from the overview; the other columns have more room.

## 0.12.2

- **Deals show profit per item.** New columns: **Buy at** (cheapest listing), **Sell for** (what you get per item: after the 5% AH cut when you relist, or the full vendor price), **Per item**, **Margin**, **Units** and **Total** (every unit under the deal price).
- **Deals are judged by real margin** (profit per item after the AH cut, divided by what you pay) instead of discount. Choose **5% · 10% · 20% · 50%**; the default 5% shows every deal worth doing and hides ones the AH cut would eat.
- Sort by **Total, Per item, Margin** or **Sold/day**. Hover a deal for the full math.
- Deal pop-ups count deals with at least a 10% margin and show the per-item profit.

## 0.12.1

- **Smoother deal alerts.** The deal search no longer freezes the game after a scan:
  - It runs in the background, a slice per frame, instead of all at once.
  - It waits 2 seconds after a scan so several guild scans arriving together cause one search, not several.
  - The alert and the Deals tab share one search per scan; changing filters only re-filters.
  - Fair values are cached for 3 hours, and vendor and disenchant values once per item.
  - On a 6,000-item test AH: the worst frame went from one ~45 ms stall to about 1.5 ms.

## 0.12.0

- **Deals tab** (`/goon deals`): listings in the latest scan priced well under what they're worth.
  - **Flip**: at least 20/30/50% under the item's fair value (its 7-day median price). Buy and relist.
  - **Vendor**: under what an NPC vendor pays. Buy and vendor it, guaranteed profit.
  - **Disenchant**: gear under its estimated disenchant value.
  - For each deal: lowest price, what it's worth, the discount, how many units are under the deal price, total profit after the 5% AH cut, and how fast it sells. Filter by type, discount and "Sells daily"; sort by profit, discount or sales.
  - Click a deal to search for it on the open Auction House; right-click for its chart.
- **Deal alerts**: after each live scan, a pop-up when new deals add up to 5g or more. Click it to open Deals. `/goon deals alert 10` sets the amount; `/goon deals alert off` turns it off.

## 0.11.1

- **15-minute timeframe** on the overview (15m) and charts (15M): what moved since the previous scan. Needs a scan from at least 15 minutes ago (yours or your guild's).

## 0.11.0

- **More timeframes.**
  - Overview: filter by **1h, 6h, 12h, 24h or 7d**. The change column, est. sold, gold traded, the Goonberg Index change, top gainer/loser and the Gainers/Losers filter all follow it. The 7D % column stays for comparison.
  - Charts: **1H, 6H, 12H**, 1D, 1W, 1M and All. The header change and est. sold follow the timeframe.
  - Short windows need a scan (yours or your guild's) at least that old, so a "-" means there isn't one yet.
- Chart header tidied: timeframes sit on the title row, the time info on its own line.

## 0.10.0

- **Disenchant value.** Uncommon, rare and epic armor and weapons show "Disenchant ~X" in their tooltip: the expected value of what they break into, priced at your AH prices. When disenchanting beats selling on the AH, the line turns green and says so. It shows even for gear that's never been on the AH. Hold Shift to see each possible material, its chance and its value.
- `/goon de <item>` prints the breakdown; `/goon de watch` adds every disenchant material to your watchlist so they stay priced.
- Estimates use the Classic disenchant tables (item level, quality, armor vs. weapon); Forever's custom gear may differ.

## 0.9.0

- **Cleaner look.**
  - Header tabs are plain text with a gold underline on the open tab, like a trading terminal.
  - Toggle groups (timeframes, views, sorting) sit in one dark track instead of loose buttons.
  - Tables have a header band and faint alternating row stripes, with a little more space per row.
  - A soft shadow lifts the window off the game world.
  - Crafting: the side panel is gone. Recipes expand in place, so the table uses the full width and names no longer get cut short.

## 0.8.1

- **Crafting: click a crafted item to expand it.** Right under it you see every reagent with how many you need, the price each, whether that price is from the AH or a vendor, and the cost of that line, then a total line with cost to craft, what it sells for, profit and margin. Click again to collapse. Click a reagent to open its chart; hover for its tooltip.

## 0.8.0

- **Catch-up at login.** If you were away for more than 20 minutes, Goonberg asks your guild for everything they scanned while you were gone. The guildmate with the freshest data whispers it (up to 24 points per item for the 400 busiest items), and your charts fill in with no gap. Est. sold is worked out across the filled-in time too. `/goon sync catchup` asks on demand.
- **Auto-rescan.** While the Auction House stays open, Goonberg scans again every 15 minutes (Blizzard's limit), so long AH sessions keep feeding you and your guild.
- Price alerts only fire on live scans (yours or a guildmate's), never on catch-up, history or Auctionator data, which can be out of date.

## 0.7.0

- **Guild sync.** When you scan, your prices go to guildmates running Goonberg; when they scan, theirs come to you, wherever you are. Charts, tooltips, the overview, crafting margins and price alerts all update from guild scans.
  - Busiest items go first (up to 2,000 per scan). Sending runs in the background at the game's message limits, so a full scan takes a few minutes to go out.
  - Only your own scans are sent; nothing is relayed, and the same scan is never counted twice.
  - The header shows "Last scan 3 min ago by Name (guild)".
- **History for newcomers.** A new install with little history asks the guild at login, and one guildmate whispers up to 21 days of daily prices for the 400 most-traded items.
- `/goon sync` shows who in your guild runs Goonberg; `/goon sync on|off`; `/goon sync history` asks again.

## 0.6.0

- **Imports Auctionator's price history.** If you use Auctionator, every day of prices it remembers is added to Goonberg's charts at login, so history starts weeks deep. Days Goonberg scanned itself are kept as they are and nothing is counted twice. `/goon import` runs it on demand; `/goon import off` stops the login import.
- **Reads Auctionator's Full Scans** (or any other addon's). Blizzard allows one full scan per 15 minutes per account, so when another addon takes it, Goonberg reads the same results instead of missing out.
- Tooltips and charts say "From Auctionator" when a price came from there.

## 0.5.1

- **Resizable window**: drag the bottom-right corner. Size and position are remembered. Never opens bigger than your screen.
- Every screen adapts: tables keep their columns aligned to the right edge, taller windows show more rows, the chart grows to fill the space.
- `/goon scale 0.9` (0.5 to 1.5) shrinks or grows everything; `/goon scale reset` puts size, scale and position back.
- Crafting: column headers no longer run into each other; profession buttons have their own row; costs with unpriced reagents show "?" instead of "0c?".

## 0.5.0

- **Crafting overview** (Crafting tab, Overview): how all your recipes are doing.
  - Cards: recipes known, profitable now, median margin (and your best recipe), daily profit pool, and what crafted items actually earned you on the AH in the last 7 days.
  - Median margin of your recipes for each of the last 14 days, rebuilt from price history.
  - By profession: recipes, profitable, median margin, profit pool and best recipe. Click one to see its recipes.
  - Recipes getting more and less profitable compared with 7 days ago. Click one to open it.

## 0.4.0

- **Crafting tab** (`/goon2` or `/goon craft`): every recipe you know, with cost to craft, what it sells for after the 5% AH cut, profit, margin and how fast it sells. Filter by profession, show profitable only, sort by profit, margin or sold/day.
- Click a recipe to see each reagent and where its price came from (AH or vendor). "Watch reagents" adds them and the crafted item to your watchlist.
- Recipes are learned when you open each profession window. Vendor prices are learned when you open any vendor, so vials and thread are priced at the NPC's price.

## 0.3.1

- **Minimap button**: the goblin sits in a round button under the minimap. Click to open the terminal, right-click for your P&L, drag to move it. Hover for the Goonberg Index and when you last scanned.
- `/goon minimap on|off|reset`.

## 0.3.0

- **New name: Goonberg Terminal** (was Forever Index). The command is now `/goon` (also `/goonberg`).
- The market number is now the **Goonberg Index**.
- The goblin now sits in the header as the logo.
- Saved data starts fresh under the new name; delete the old ForeverIndex folder from your AddOns.

## 0.2.0

- **P&L tab** (`/goon pnl`): a shareable profit card for Today, 7 days, 30 days or all time: net profit, ROI (when you flip), sold, bought, AH cut, best item and what your bags are worth at market. Features a goblin and his gold.
- Trades come from your AH mail invoices. Open the mailbox to update.
- "Share in chat" posts your P&L line to guild; "Screenshot" saves the screen.

## 0.1.0 (first test build)

- Full Auction House scans (one every 15 minutes, Blizzard's limit), automatic when the AH opens.
- Price history with candlestick charts (1D, 1W, 1M, All) and est. sales bars.
- Market depth with wall detection.
- Watchlist and price alerts (toast, sound, screen flash, chat).
- Market overview: the Goonberg Index, gold traded, top movers, sortable and filterable item table with 7-day trend lines.
- Item tooltips: market price, stack value, lowest buyout, 7-day change, est. sold per day, vendor price.
- `/goon post` to share a price in chat.
