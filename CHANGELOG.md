# Changelog

## 0.13.2

- **Mount training** is listed on its own on the **Spending** page, apart from **Training**.

## 0.13.1

- With Auctioneer, the lowest buyout from its latest scan counts, not its market value, and its age is shown.
- Auction prices now count however old they are. The setting that ignored old prices is gone.
- With Daylight UI, the last price seen counts, not its usual price.

## 0.13.0

- The panel shows **This dungeon**: your gain or loss while in a dungeon. For 5 minutes after, it reads **Last dungeon**.
- Clicking a zone on the **Zones** page opens the **Mobs** page showing that zone.
- The **Mobs** page has a zone dropdown with a search.
- Bosses and rares are marked on the **Mobs** page and in **Best mobs here**.
- A **Logs** page in the menu: value changes and problems Milk Money noticed, with a report to copy.
- Auction prices now come from one price addon: by default the one that saved auction prices most recently. It can be set in the settings.
- An item's tooltip in the sell and sort window now shows its auction price, how old it is, and why the item is where it is.
- The bottom left of the sell and sort window shows the price addon in use and when it last scanned, marked **outdated** in red after 3 hours.
- A bound item's tooltip in the sell and sort window now says **Soulbound** in red.
- The old prices reminder now goes by when your price addon last scanned, so it works with Auctioneer too.
- The reminder that no price addon is installed now shows once every login, not once a day.
- Fixed moving an item to **Keep** showing as a loss. Past figures stay as they were, today and this session don't count it, and the net worth chart marks it.
- Fixed dungeon mobs missing from the **Mobs** page and **Best mobs here**. One whose name the game doesn't give is listed by its number.
- Fixed opening the auction house putting off the price reminder, even without a scan.

## 0.12.4

- A **Discord** button at the top of the window, with the invite link ready to copy.
- A **Support** page, at the bottom left of the window: where to report bugs and send requests and ideas.
- **This character** and **All** are now at the top of the menu.
- The server and faction are now named on the **Characters** page.

## 0.12.3

- Fixed an error saying Milk Money had been blocked from an action when using an item from your bags, such as a recipe to learn it.
- At a vendor, selling now takes two clicks, as quick as you like.
- **Sell all** under **To vendor** chooses the stacks listed there, up to 12, and sells them once confirmed.

## 0.12.2

- Fixed mail being counted twice: what you took from the mailbox could stay counted as **In mail** until you opened it again, if the mailbox closed before it reported the change.

## 0.12.1

- At the mailbox, **Attach all** in the sell and sort window puts the **To auction** stacks on your letter, up to the 12 a letter holds.
- Fixed prices from **Daylight UI** for items with a random ending, such as "of the Tiger": they got the price of the cheapest ending, which could sort a valuable one to vendor.
- With more than one price addon, the automatic price source now takes the latest scan even when two are from the same day, for Auctionator prices saved from this version on.

## 0.12.0

- A **Loot** page: your account's last 2,000 pickups with when, where, from what and what each was worth, or added up by item (all-time counts keep every pickup). Search, filter and sort all of them; a hundred show at a time.
- A **Stats** page: counts such as bodies looted, chests opened, skins, ore veins, herbs, lockboxes and quests, charts of your gold and of what you earned and spent over time, and where your gold and loot value came from. Loot and activity are counted from this version on.
- A new **sell and sort window** (also the menu's **Items** page): drag items between **Keep**, **To vendor** and **To auction**, search and sort them, and at a vendor select up to 12 stacks to sell and click **Sell** three times. Choose in the settings where it opens; `/milk sort` opens it any time, and it closes along with the vendor, auction house, mailbox or trade. Right-click works as in the bags: it sells to a vendor (never kept items), or moves an item to the bank, a letter or a trade.
- **Zones** now count only what you loot there, with an **Include quests** switch (off to begin with), and show gold an hour after 30 minutes in a zone.
- **Grey junk** is always sorted to vendor, even when an auction price was once seen for it.
- Fixed a **C stack overflow** error with the mailbox open and Auctionator installed: Milk Money could start reading the mail again from inside its own price lookup, over and over.
- **Overview** and **Stats** no longer count mail as earned, and take auction sales from your sale letters, past ones too. Gold mailed between your own characters is no longer mistaken for someone else's.
- **Spending** has a table of where your money went, newest first, with search, sorting and filters, a hundred rows at a time. Purchases are listed one by one from this version on; earlier spending shows as one total for each day and category.
- An auction that comes back by mail, expired or cancelled, stops counting as pending as soon as the mailbox shows it. Before, it could count twice until the auction house was opened again.
- **Spending** is about spending only, with its categories listed largest first. What you earned is on **Stats** and **Overview**.

## 0.11.0

- **Last loot** on the panel: what your last kill, chest, node, catch or quest was worth, coin and items together. Hover the panel to see where it came from and what was in it; skinning shows on its own, named for the mob. A setting hides it.
- **Today** and **This session** now follow your net worth: gold and everything unsold, in real time. Loot counts as soon as it is in your bags.
- The **Overview** matches the panel: **Today** is your change in net worth, with coin in and out under it, and today's box shows it as **Net worth**. With **Day** chosen, the change under your net worth is counted since midnight.
- A `/reload` no longer starts **This session** over.
- Works with **RestedXP**: items your loaded guide still needs are held back from your totals, To vendor, To auction and the Sell button. The Items page shows the step that needs each one, and **Sell** beside it releases it. A setting turns this off.
- **Search** in the menu's tables: Items, Zones, Mobs, Best sellers and Characters.
- **Sort** those tables by clicking a column's heading, and click again to reverse. An arrow shows the column and the way, and your choice is saved.
- **Filter** them from their column headings: by type or zone, or by a least amount, count or time. **Clear** takes the search and filters off.
- The **What's new** card shows this update.
- Fixed: sorting Zones or Mobs no longer changes which ones make the list.

## 0.10.0

- A new menu: the pages down the left, the time range at the top of each page, and pages that scroll. Choose **This character** or **All** at the foot of the list.
- An **Overview** page, the first one: your net worth, today, gold per hour and what you sold at a glance, today in detail, your best zones and mobs, where your gold goes, and your records. Its chart opens on **Net worth**: a line through the time chosen, with a point an hour for a day or a week, a day for 30 days or everything, and a month for everything after a year. Hover it to see what it was made of: gold, to vendor, to auction, auction pending and in mail. It can also show gold in and out, net, or gold per hour for each day.
- The panel has a new look: a heading with how many characters it adds up, and the total on a gold-edged band.
- Shortcuts to every page of the menu along the foot of the panel, with the number of stacks to sell. Drop an item on the Items shortcut to keep it. They replace the two buttons beside the panel.
- A **Sell** button at vendors: one click sells every stack counted as To vendor, one at a time. Kept items, items worth more at auction and quest items stay. It sits on the game's vendor window (or on its own beside another addon's). Hover it for the list; shift-drag to move it.
- Best sellers says where each item was sold: Auction, Vendor or Both.
- The menu opens on the last 30 days, and remembers the time you choose.
- A **What's new** card, once after an update (a welcome on a first install). Reopen it from the menu or with `/milk news`; a setting turns it off.
- Copper shows only on sums under 10 silver. Amounts show as coin icons; a setting switches to letters (1g 20s).
- Auction prices count as old after one day instead of two.
- A button at the top right of the panel collapses it to its heading and the total.
- The panel is narrower: as wide as its widest line.
- The panel's look is one choice, **Normal** or **Compact**, in place of the separate scale, text size, background, money style and copper settings.
- The one-line panel's background always reaches past its last amount.
- **To sell** is now called **Items**, and the old Items page is gone: the auction threshold is in the settings. Keep or sell any stack from the Items page: kept stacks stay listed, with a Sell button that counts them again, and a Kept filter.
- Items and Characters have no time range: they show what is there now.
- Removed: item types as a setting (quest items still never count; keep single items instead), the Item types and Kept items settings pages (the menu has them), the panel's item-type view, and the Value page (the Overview's net worth chart replaces it).
- **Zones** and **Mobs** pages: your best zones (loot, quest gold, time and gold per hour), and your best mobs and gathered nodes with the zone or dungeon where you looted them (loot, and what one kill or node is worth). Looted items count at what they would sell for. Each day keeps its 20 best zones and 50 best mobs.

## 0.9.1

- Auction prices from **Daylight UI**'s Auction House module too. It remembers when it saw each price, so the reminder to scan and the age limit work with it, and the totals update as soon as its prices change.
- Automatic now takes each item's most recently updated price from all your price addons, not the first addon's.

## 0.9.0

- Richy Rich is now **Milk Money**. Commands are `/milk` and `/milkmoney`.
- A **To sell** page lists the stacks counted as To vendor and To auction, each with a Keep button.
- A pop-up when no price addon is installed, and one when the price addon hasn't scanned yet (it used to say the prices were 21 days old).
- The panel's gold, auctions pending, mail and total are for all the ticked characters; To vendor and To auction stay this character's to-dos. Lines set apart the to-dos and Today.
- Today counts all the ticked characters, so mailing gold to a bank alt isn't a loss.
- The tooltip lists each character's amounts in aligned rows.
- A pop-up to celebrate valuable pickups, and a reminder to scan the auction house when prices grow old.
- A minimum gain before an auction is worth it: below it, a stack counts as To vendor.
- An Items page for that and for the items and item types you keep, and a spot beside the panel to drop an item on to keep it.

## 0.8.0

- Spending page: where gold goes and comes from, as a ring, with gold and experience per hour played.
- The panel can show the gain or loss of today and of this session, in green or red, white when even.

## 0.7.0

- Counts mailbox contents and letters on their way between your characters.
- The panel's tooltip now lists the ticked characters and their total only.

## 0.6.0

- Characters are added up by server and faction.
- The panel shows the ticked characters' total by default, and how many they are.
- Fixed: a character's gold was saved as 0 at logout.
- Fixed: characters could be mixed up when the game gives no realm name.

## 0.5.0

- Totals across characters, in the menu and optionally on each character's panel.

## 0.4.0

- Buttons beside the panel and on the minimap open the menu.

## 0.3.0

- Records liquid and predicted value over time, with a chart of both.
- Records auction and vendor sales, with a list of best sellers by units, gold and spread.

## 0.2.0

- The panel now adds up your gold, items to vendor, pending auctions and items to auction.
- Item types are a second view.

## 0.1.0

First version.
