# Uploads to CurseForge

What was published, newest first, with the changelog that went with it. `tools/upload.py` adds an entry after
each upload it makes. An upload made any other way has to be added by hand.

## 0.13.2

- Uploaded: 2026-12-06, release, file ID 10103501

### Changelog

- **Mount training** is listed on its own on the **Spending** page, apart from **Training**.

## 0.13.1

- Uploaded: 2026-12-05, release, file ID 10072902

### Changelog

- With Auctioneer, the lowest buyout from its latest scan counts, not its market value, and its age is shown.
- Auction prices now count however old they are. The setting that ignored old prices is gone.
- With Daylight UI, the last price seen counts, not its usual price.

## 0.13.0

- Uploaded: 2026-11-30, release, file ID 9943877

### Changelog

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

- Uploaded: 2026-11-28, release, file ID 9884568
- Source: copied from the file's page on CurseForge on 2026-11-30. It was not uploaded with the script.
- 0.12.3 was never uploaded. The one before this on CurseForge is 0.12.2.

### Changelog

- A **Discord** button at the top of the window, with the invite link ready to copy.
- A **Support** page, at the bottom left of the window: where to report bugs and send requests and ideas.
- **This character** and **All** are now at the top of the menu.
- Fixed an error saying Milk Money had been blocked from an action when using an item from your bags, such as a recipe to learn it.
- Sell all under To vendor auto selects 12 items to sell quicker.
