![Milk Money](BANNER_URL)

**How much gold are you sitting on?** The game only shows your coin. Everything you haven't sold yet, the loot in your bags, your listed auctions, the gold and goods in your mail and what your other characters hold, is gold too, and nothing adds it up.

**Milk Money** does. Your **net worth** is your gold plus every asset you have yet to sell, across all your characters, always on screen. It also tells you where each item sells best, so more of that worth ends up as gold.

![How much gold are you sitting on?](NETWORTH_URL)

### New: know what you just made

**Last loot** sits right on the panel and shows what your latest **kill, chest, node, catch or quest** was worth, **coin and items together**. You don't have to open your bags or add anything up. **Hover the panel** to see where it came from and what you got. Skinning shows on its own, named for the mob.

Values are estimates, built from vendor prices and the auction prices your price addon has recorded. The only thing Milk Money ever sells is what you tell it to: pressing **Sell** at a vendor. It never buys, posts or deletes anything.

***

![Watch what you own grow](OVERVIEW_URL)

### Your net worth, on one panel

**Net worth = gold + bag items to vendor + bag items to auction + pending auctions + mail**, for every character.

*   **Gold, Auction pending and In mail** are added up across every character that can trade with the one you're on (same server and faction), so a bank alt counts.
*   **To vendor** and **To auction** are the character you're playing: what to sell here, and what is worth posting.
*   **Total** is everything, including items waiting in other characters' bags.
*   **Shortcuts** along its foot open each page of the menu, and a button folds the panel down to your total.
*   **Today** and **This session** show how your net worth has changed, in real time: loot counts the moment it lands in your bags, not only once it's sold. Green, red or white.
*   **Hover the panel** to see every character and where its value sits.

### Vendor or auction, decided for you

Each stack counts at its auction price or its vendor price, whichever pays more. An auction has to be worth the trouble: set the minimum a stack must earn over the vendor price, from 1 silver to 10 gold. Auction prices are reduced by the auction house cut.

Keep what you use, such as leather for leatherworking. The **Items** page lists every stack in your bags with a **Keep** or **Sell** button on each row.

***

![Sell smart. Keep what matters.](ITEMS_URL)

***

![Sell your loot in one click](SELL_URL)

### Sell it all in one click

Open a vendor and Milk Money's **Sell** button is there, showing how many stacks it will sell and what they're worth. **One click** sells everything best sold to a vendor, **not just the grey junk**.

*   **Kept items stay**, and so do quest items.
*   **Items worth more at auction stay**, so you don't vendor them by mistake.
*   **Check first:** hover the button to see what's about to be sold.
*   **Put it where you like:** Shift-drag to move it, and Shift-right-click to put it back on the vendor window. A setting turns it off.

Levelling with **RestedXP**? Items the loaded guide's steps still ask for are held back from To vendor, To auction and the Sell button.

***

![Find your gold mine](ZONES_URL)

### Know where your gold comes from

**Zones** shows the coin, loot value and quest gold of each zone, and what you make there for each hour played.

![Know what every kill is worth](MOBS_URL)

**Mobs** shows what each mob, herb or vein is worth, and where you looted it.

***

![Find where your gold leaks](SPENDING_URL)

### Know where the gold goes

Every change in gold is sorted by its cause: quests, loot, vendor sales, the auction house, repairs, flights, training, postage and more. Choose a day, a week, 30 days or all time, for one character or all of them, with gold and experience per hour played. Gold moved between your own characters is neither earned nor spent.

![Farm what actually pays](SELLERS_URL)

### Also in the menu

*   **Overview:** your net worth over time, today's gain or loss, gold per hour and your records.
*   **Best sellers:** what you sold, where, what it earned, and how much more the auction house paid than a vendor would have.
*   **Characters:** choose which characters count.
*   **Find anything fast:** search, sort and filter the menu's tables.

***

![Your gold, your way](LAYOUTS_URL)

### Your gold, your way

The panel can be shown as a **list** or as a **single line**, such as along the top or bottom of your screen. Switch in the settings under **Display**, with **Layout**.

***

### Requirements

Milk Money works on its own using vendor prices. For auction values, install one of these and scan the auction house now and then:

*   [Auctionator](https://www.curseforge.com/wow/addons/auctionator)
*   [TradeSkillMaster](https://www.curseforge.com/wow/addons/tradeskill-master)
*   Auctioneer
*   Daylight UI, with its Auction House module on

### Commands

| Command | Action |
| --- | --- |
| `/milk` | Settings |
| `/milk menu` | Open the menu |
| `/milk show`, `hide`, `lock`, `unlock` | The panel |
| `/milk total` | Print the amounts in chat |
| `/milk keep [item]`, `/milk count [item]` | Leave an item out of the totals, or count it again |

`/milkmoney` works too.

### For addon authors

Other addons can ask where a stack sells best with `MilkMoney.Where(link, itemID, count, bound)`, which returns `"auction"`, `"vendor"` or `nil`, plus the value and item type. `MilkMoney.OnChange(func)` calls `func` after every recount.
