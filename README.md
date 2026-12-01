![Milk Money](listing/out/banner.png)

**Milk Money** tells you what to sell where, what you're worth, and what's making you gold.

1.  **Sorts your loot for you:** what to vendor, and what to auction.
2.  **Sells and mails it fast:** one click for a stack to a vendor or onto a letter to your bank alt.
3.  **Adds up your net worth:** your gold plus everything unsold, across your characters.
4.  **Follows your money:** where it comes from, and where it goes.
5.  **Shows what pays best:** so you farm the right things.

***

### 1. Sorted into vendor or auction, automatically

![Sorted for you, right when you need it](listing/out/sorting.png)

Each stack counts at its auction price or its vendor price, whichever pays more. Grey junk always counts to vendor. An auction has to be worth the trouble: set the minimum a stack must earn over the vendor price, from 1 silver to 10 gold. Auction prices are reduced by the auction house cut.

At a vendor, the auction house, a mailbox, a trade or with your bags open, a window beside your bags shows three sections: **Keep**, **To vendor** and **To auction**. Switch off any of these in the settings.

*   **Drag items** between the sections to sort them your way. Milk Money remembers.
*   **Keep what you use**, such as leather for leatherworking.
*   Levelling with **RestedXP**? Items the loaded guide's steps still ask for are held back.

![Sell smart. Keep what matters.](listing/out/items.png)

The menu's **Items** page has the same three sections: search by name, and sort by last added, A to Z or value.

***

### 2. Sell to a vendor or mail your bank alt, fast

*   **Right-click a stack** in that window: at a vendor it sells, and at a mailbox it goes on your letter.
*   **Sell all** chooses the stacks listed under **To vendor**, up to 12, and sells them once you confirm. You can also pick your own and sell them with two clicks.
*   **Attach all** puts the **To auction** stacks on your letter in one click, up to the 12 a letter holds. Address it to your bank alt and send.

**Nothing sells or sends by itself.** Milk Money never buys, posts or deletes anything.

***

### 3. Your net worth, unsold items and all

![How much gold are you sitting on?](listing/out/networth.png)

The game only shows your coin. **Net worth = gold + bag items to vendor + bag items to auction + pending auctions + mail.**

*   **Gold, Auction pending and In mail** are added up across every character that can trade with the one you're on (same server and faction), so a bank alt counts.
*   **To vendor** and **To auction** on the panel are the character you're playing.
*   **Total** is everything, including items waiting in your other characters' bags.
*   **Today** and **This session** show how your net worth has changed, including loot you haven't sold yet.
*   **Last loot** shows what your latest kill, chest, node, catch or quest was worth.

![Watch what you own grow](listing/out/overview.png)

Values are estimates, built from vendor prices and the auction prices your price addon has recorded.

***

### 4. Where your money comes from, and where it goes

![Find where your gold leaks](listing/out/spending.png)

**Spending** is sorted by its cause: repairs, vendor and auction purchases, training, flights, postage and more, with a table of where your money went. Gold moved between your own characters is neither earned nor spent.

![Everything you've done, counted](listing/out/stats.png)

**Stats** shows where your gold came from, charts it over time, and counts what you have looted, quested and gathered.

***

### 5. Farm what actually pays

![Find your gold mine](listing/out/zones.png)

**Zones** shows the coin and loot value of each zone, and what you make there for each hour played.

![Know what every kill is worth](listing/out/mobs.png)

**Mobs** shows what each mob, herb or vein is worth, and where you looted it.

![Farm what actually pays](listing/out/sellers.png)

**Best sellers** shows what you sold, where, what it earned, and how much more the auction house paid than a vendor would have.

For each of these, and for spending, choose a day, a week, 30 days or all time, for one character or all of them.

***

![Your gold, your way](listing/out/layouts.png)

### Your gold, your way

The panel can be shown as a **list** or as a **single line**, such as along the top or bottom of your screen. Switch in the settings under **Display**, with **Layout**.

***

### Requirements

Milk Money works on its own using vendor prices. For auction values, install one of these and scan the auction house now and then:

*   [Auctionator](https://www.curseforge.com/wow/addons/auctionator)
*   [TradeSkillMaster](https://www.curseforge.com/wow/addons/tradeskill-master)
*   [Auctioneer](https://www.curseforge.com/wow/addons/auctioneer-forever)
*   [Daylight UI](https://www.curseforge.com/wow/addons/daylightui), with its Auction House module on

### Commands

| Command                                                                            | Action                                             |
| ---------------------------------------------------------------------------------- | -------------------------------------------------- |
| <code>/milk</code>, <code>/milkmoney</code>                                        | Settings                                           |
| <code>/milk menu</code>                                                            | Open the menu                                      |
| <code>/milk sort</code>                                                            | Open the sorting window                                      |
| <code>/milk show</code>, <code>hide</code>, <code>lock</code>, <code>unlock</code> | The panel                                          |
| <code>/milk total</code>                                                           | Print the amounts in chat                          |
| <code>/milk keep [item]</code>, <code>/milk count [item]</code>                    | Leave an item out of the totals, or count it again |

### For addon authors

Other addons can ask where a stack sells best with `MilkMoney.Where(link, itemID, count, bound)`, which returns `"auction"`, `"vendor"` or `nil`, plus the value and item type. `MilkMoney.OnChange(func)` calls `func` after every recount.
