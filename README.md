![Milk Money](listing/out/banner.png)

**Milk Money** shows what your account is worth and tells you where each item sells best. Your net-worth adds up in real time each time you pick up gold or items.

Values are estimates, built from vendor prices and the auction prices your price addon has recorded.

***

![Know what you're worth. Always.](listing/out/networth.png)

### Your net worth, on one panel

*   **Gold, Auction pending and In mail** are added up across every character that can trade with the one you're on (same server and faction).
*   **To vendor** and **To auction**: using your auction addons, Milk Money tell you what to vendor and what to auction.
*   **Total** is everything, including items waiting in other characters' bags.
*   **Today** and **This session** show how your net worth has changed, including loot you haven't sold yet.

### Vendor or auction, decided for you

Each stack counts at its auction price or its vendor price, whichever pays more. At a vendor, one click on **Sell** sells everything best sold there unless you mark it **Keep** or is best auctioned.

Keep what you use, such as leather for leatherworking. The **Items** page lists every stack in your bags with a **Keep** or **Sell** button on each row.

***

![Sell smart. Keep what matters.](listing/out/items.png)

***

![Sell your loot in one click](listing/out/sell.png)

### Sell it all in one click

Open a vendor and Milk Money's **Sell** button is there, showing how many stacks it will sell and what they're worth. **One click** sells everything best sold to a vendor, **not just the grey junk**.

*   **Kept items stay**, and so do quest items.
*   **Items worth more at auction stay**, so you don't vendor them by mistake.
*   **Check first:** hover the button to see what's about to be sold.

Levelling with **RestedXP**? Items the loaded guide's steps still ask for are held back.

***

![Find your gold mine](listing/out/zones.png)

### Know where your gold comes from

**Zones** shows the coin, loot value and quest gold of each zone, and what you make there for each hour played.

![Know what every kill is worth](listing/out/mobs.png)

**Mobs** shows what each mob, herb or vein is worth, and where you looted it.

***

![Find where your gold leaks](listing/out/spending.png)

### Know where the gold goes

Every change in gold is sorted by its cause: quests, loot, vendor sales, the auction house, repairs, flights, training, postage and more. Choose a day, a week, 30 days or all time, for one character or all of them, with gold and experience per hour played.

![Farm what actually pays](listing/out/sellers.png)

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
| <code>/milk show</code>, <code>hide</code>, <code>lock</code>, <code>unlock</code> | The panel                                          |
| <code>/milk total</code>                                                           | Print the amounts in chat                          |
| <code>/milk keep [item]</code>, <code>/milk count [item]</code>                    | Leave an item out of the totals, or count it again |

### For addon authors

Other addons can ask where a stack sells best with `MilkMoney.Where(link, itemID, count, bound)`, which returns `"auction"`, `"vendor"` or `nil`, plus the value and item type. `MilkMoney.OnChange(func)` calls `func` after every recount.
