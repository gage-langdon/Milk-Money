# Milk Money

![Milk Money: see what you're worth at a glance](listing/out/banner.png)

A small panel for World of Warcraft that always shows what you are worth:

![Your net worth: gold, bag items to vendor and to auction, pending auctions, mail and your other characters](listing/out/networth.png)

Along its foot are shortcuts to every page of the menu. The one for **Items** shows how many stacks are waiting to be sold.

- **Gold:** what this character carries.
- **To vendor** and **To auction:** the items in your bags. Each counts at its vendor price or its auction price, whichever is higher, under the place it sells best. Auction prices are first reduced by a percentage you choose (5% by default, for the auction house cut).
- **Auction pending:** your listed auctions as if all of them sell, after the same reduction, plus sales on their way and auction gold in your mailbox. The game shows these only at the auction house and the mailbox, so the panel remembers what it last saw there.

- **In mail:** gold and items in the mailbox when it was last opened, and letters on their way between your characters.

Any part can be left out. The button at the top right of the panel collapses it to its heading and the total, or opens it again.

![The panel as a list or as a single line](listing/out/layouts.png)

## Auction or vendor, and what you keep

Two choices most people want to make:

- **Only auction when a stack earns at least** a set amount more than a vendor pays, from 1 silver to 10 gold, in the settings. Below that, the stack counts as *To vendor*: an auction isn't worth the trouble for a few copper.
- **Keep for yourself:** items you use, such as leather for leatherworking. They are left out of every total. Press **Keep** beside it on the menu's Items page, drop it on the Items shortcut along the panel's foot or on the Items page, or type `/milk keep` and shift-click it. Quest items never count.

## Selling at a vendor

![The Sell button at a vendor: sell your loot in one click](listing/out/sell.png)

While a vendor is open, a **Sell** button shows how many stacks are best sold there and what they bring. One click sells them, one at a time; kept items, items worth more at auction and quest items stay. Hover it to see the list. The vendor buys back only the last 12 sales. It sits on top of the game's vendor window; with another addon's vendor window it stands on its own. Shift-drag it to put it elsewhere, shift-right-click to put it back; a setting hides it.

## What's new

After an update with new features, a short card shows the highlights once, with buttons to the pages; a first install gets a welcome. **What's new** at the top of the menu, or `/milk news`, shows it again. A setting turns it off.

## Alerts

- **Nice find!** A short pop-up when you loot an item or gold worth at least an amount you choose (1 gold by default). Not for things bought, traded, crafted or taken from the bank or mail.
- **No price addon:** once a day, a note that auction values need Auctionator, TradeSkillMaster, Auctioneer or Daylight UI. Until then items count at vendor prices.
- **No scan yet:** when your price addon knows almost none of what you carry, a reminder to run a full scan at the auction house.
- **Old prices:** a reminder to scan the auction house when the prices of what you carry are older than a few days (one by default, at most every two hours). It needs Auctionator or Daylight UI, which remember when they saw each price.

Click a pop-up to close it, or shift-drag it to move them.

## All your characters

Characters are added up only with those they can share gold and items with: the same ruleset or realm, and the same faction, such as *US PvE Horde*.

The **Characters** page of the menu lists a group's characters, with a tick for who counts. Every page of the menu can show this character or all the ticked ones. A button switches between groups. The panel adds up all your ticked characters, so a bank alt counts: gold, auctions pending, mail and the total are everyone's, and so are **Today** and **This session**: how your net worth (gold and everything unsold) has moved since the day began and since you logged in (a `/reload` carries on). Loot counts as soon as it is in your bags; a change in auction prices or keeping an item moves them too. **To vendor** and **To auction** are the character you are on, so they say what to do here. Hover the panel to see every ticked character with what each holds where. A setting adds up everyone's To vendor and To auction too, if you prefer. Others count as they were when last played. Letters you send to another of your characters in the group count for that character right away, so nothing goes missing while it is in the mail.

## Overview

![The Overview page: watch your net worth grow](listing/out/overview.png)

The menu opens on the **Overview**: what you are worth and how it moved, your gold, today's gain or loss and gold per hour, a chart of each day (gold in and out, net or gold per hour, with a bar for each day; or, first, your net worth as a line: hourly for a day or a week, daily for 30 days or everything, monthly after a year; hover it to see what it was made of), today in detail, your best zones and mobs, where your gold goes, and your records: best day, most gold an hour, best mob, best seller, biggest pickup and biggest cost.

## Last loot

The panel's **Last loot** line shows what your latest loot was worth: everything taken from one loot window (a kill or several corpses, a chest, a herb or vein, a catch), or a quest's gold and rewards. Skinning is a loot of its own, named for what you skinned. Items count at what they would sell for. Hover the panel to see where it came from and what was in it. A setting hides it. Items won from a group roll later are not part of it.

## RestedXP guides

With RestedXP running, Milk Money holds back what the loaded guide still needs: items its steps from here on tell you to collect, use, equip or put in the bank, and things already gathered for a quest you have not handed in. Only the amount needed is held, as whole stacks; the rest can be sold. Held stacks are not counted in your totals, sorted to vendor or auction, or sold by the Sell button, and the Items page shows the step that needs them. **Sell** beside one releases that item. Only the loaded guide is seen, and quest steps that name no item can't be. A setting turns this off.

## Searching, sorting and filtering

The **Items**, **Zones**, **Mobs**, **Best sellers** and **Characters** pages share the same tools. Type in **Search** to find rows by name (Items also by type, Mobs also by zone). Click a column's heading to sort by it and click again to turn it round: the arrow shows the column and the way. The small three-line button beside a heading filters that column, by one of its values (type, zone) or by a least amount. Filtered headings turn gold, and **Clear** takes the search and every filter off. The sorting is saved; searches and filters last until you reload.

## Items

![The Items page: what to sell where, and what you keep](listing/out/items.png)

The **Items** page of the menu lists every stack in your bags, most valuable first: to vendor, to auction, or kept, with its type and value. Hover a row for the item's tooltip. **Keep** leaves an item out of every total; **Sell** on a kept one counts it again. Filter by All, To vendor, To auction or Kept; Kept also lists kept items that are not in your bags.

## The menu

Open the menu with a click on the panel or one of its shortcuts, the minimap button, or `/milk menu`. The pages are listed down its left side, with **This character** or **All** at the foot of the list; the time range is at the top of each page.

## Spending

![The Spending page: where your gold goes](listing/out/spending.png)

The menu's **Spending** page shows where your gold went, or where it came from, as a ring: repairs, vendors, the auction house, deposits and postage, training, flights, mail and the rest. Beside it are your earnings, spending and net for the chosen time, with gold and experience per hour played. Gold moved between your own characters is not counted as either.

Each change of gold is sorted by what caused it: a quest reward, a flight, a letter, or what was open at the time. Some can only be guessed and land in *Other*.

## Zones and Mobs

![The Zones page: gold an hour by zone](listing/out/zones.png)

![The Mobs page: what each kill or node is worth](listing/out/mobs.png)

Two pages of the menu show where you make your gold. **Zones** lists up to 20 zones with the coin you looted there, what the looted items would sell for (by your price settings), quest gold, the time you spent and the total for each hour played; click one to see it day by day, with its best mobs. **Mobs** lists up to 50 mobs and gathered nodes (herbs, ore, chests, fishing) with the zone or dungeon where you looted them, how many you looted, what they dropped and what one is worth. Mobs whose name the game never told are left out. A corpse you skin counts its leather and adds no kill. Each day keeps its 20 best zones and 50 best mobs. Counting starts when you install this version, and only while history is recorded.

## Best sellers

![The Best sellers page: what you sold and what it earned](listing/out/sellers.png)

The menu's second page lists what you sold, for the same time range. Sort by units sold, gold earned, **spread** (how much more one earned at auction than a vendor pays) or **extra** (the spread times the units sold). Filter by auction or vendor, and by crafting materials.

Auction sales are read from your mail, so open your mailbox with the letters still in it. Vendor sales are noticed as you make them; a few, such as damaged gear, are missed. The list shows what you received, not what the items cost you.

## Prices

Auction prices come from [Auctionator](https://www.curseforge.com/wow/addons/auctionator), [TradeSkillMaster](https://www.curseforge.com/wow/addons/tradeskill-master), Auctioneer or Daylight UI's Auction House module. With more than one installed, each item takes the price that was updated most recently. Scan the auction house with that addon now and then, because Milk Money can only be as right as its prices. With none of them installed, it shows vendor prices.

The total is an estimate. A price does not mean somebody will buy, and selling a lot at once lowers it.

## Settings

Open them with `/milkmoney`, a right-click on the panel, or Options > AddOns.

- **Prices:** higher of auction and vendor, auction first, or vendor only. Which addon to ask. Percentage taken off auction prices. Ignore old prices or joke listings.
- **What counts:** soulbound, quest and damaged items, the smallest stack worth counting, and item qualities.
- **Display:** which parts to include, a list or one line, coin icons or letters, Normal or Compact size, hide in combat, lock, the page shortcuts and the minimap button.

Hover the panel to see each ticked character's total. If another addon provides LibDataBroker, Milk Money also appears in info bars.

## Commands

| Command | Does |
|---|---|
| `/milkmoney` | Settings |
| `/milkmoney show`, `hide`, `toggle` | Show or hide the panel |
| `/milkmoney lock`, `unlock`, `center` | Panel position |
| `/milkmoney menu`, `chart`, `sales` | The menu, the overview, the best sellers |
| `/milkmoney total` | Print the amounts |
| `/milkmoney keep [item]`, `count [item]` | Keep an item out of the totals, or count it again |

Milk Money only reads your bags, auctions and auction mail. It sells only when you press **Sell** at a vendor, and never buys, posts or deletes anything.

## Install

Copy this folder to `World of Warcraft/_forever_/Interface/AddOns/MilkMoney` and restart the game.

## Tests

`python tests/run.py` runs the addon against an imitation of the game. It needs Lua 5.1, or `LUA51_DLL` set to a lua51 library.

## License

MIT
