# The Reading Room

A black-on-white KOReader sleep screen with a large serif clock, date, Wi-Fi and battery status, and the current book’s cover beside a passage. It looks for a highlight in the current book first, then in reading history, and uses a quote from *Jane Eyre* when neither has a highlight.

The footer shows estimated time left in the current book, minutes read today, hours read this month, and books finished toward your annual goal. The daily, monthly, and annual figures come from Reading Insights, including its manual finished-book adjustments.

## Font

The patch uses Baskerville Regular and Italic when KOReader can see them. You can also use the free Baskerville revival Baskervville. Download its [Regular](https://github.com/google/fonts/blob/main/ofl/baskervville/Baskervville%5Bwght%5D.ttf) and [Italic](https://github.com/google/fonts/blob/main/ofl/baskervville/Baskervville-Italic%5Bwght%5D.ttf) font files, copy them into the `fonts` folder on the Kindle’s USB drive, and restart KOReader. The patch uses Noto Serif for any missing styles.

## Typography

When Customisable Sleep Screen is enabled, open **Settings → Screen → Customisable sleep screen → Reading Room typography**. Tap the slider or use the arrows, then select **OK**. The size takes effect the next time the sleep screen is drawn.

- **Quote size** also sets the author attribution, at 60% of the quote size.
- **Footer size** applies to the text in all three columns.
- **Clock size** also sets the date, at 14% of the clock size.
- **System status size** scales the Wi-Fi icon, battery icon, and battery percentage.

The values are saved in KOReader’s settings and persist across patch updates.

## Install

1. Enable [Customisable Sleep Screen](https://github.com/pxlflux/customisablesleepscreen.koplugin) and [Reading Insights](https://github.com/peterboda236/readinginsights.koplugin). The patch targets versions 2.5.0 and 9.3.1, respectively.
2. In the [KOReader App Store](https://github.com/omer-faruq/appstore.koplugin), open **Patches** and search for `koreader-patches`. Choose `2-reading-room.lua` from `joshuanazareth97/koreader-patches`. You can also copy [the Lua file](2-reading-room.lua) to `koreader/patches/` manually.
3. Restart KOReader and select **Customisable Sleep Screen** as your active sleep screen. Set your annual goal in **Reading Insights**.

Remove the Lua file and restart KOReader to restore the stock layout.
